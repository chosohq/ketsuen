# Measuring checkout

## Design and measurement

Measure on-demand creation and the first tracked status, not standby
handoff. The [workflow](../.github/workflows/benchmark.yml) runs Pulumi
on macOS ARM64 and Windows x64/ARM64. Windows uses Git for Windows, the
Blood executable and a native build of the upstream 0.1.1 source. Its
[Windows implementation](https://github.com/dwisiswant0/git-coworktree/blob/4f5e181061b3fc560f4df61ce510dbbea0a1c417/main_windows.go)
delegates to Git. Sap 0.3.0 only runs on macOS. The driver prints the
volume probe and `workers` so an NTFS run isn't confused with ReFS.
Set `KETSUEN_PROFILE=1` on the CLI to print phase times for managed adds
or forks. For `fork` this also reports the verified and tracked file counts.

Three constraints informed the implementation:

- [Bernardino and Goldman, SBAC-PAD 2022](https://ieeexplore.ieee.org/document/9980915/)
  measured checkout parallelism across storage types. Git's
  [parallel checkout design](https://git-scm.com/docs/parallel-checkout)
  separates collision handling from independent file operations.
  Ketsuen overlaps independent Git queries and bounds worker count.
  On Windows without cloning, use Git's checkout workers, not parallel
  independent Git processes mutating a single index. Respect existing
  settings and Git's threshold for small trees.
- [APFS supports directory clones](https://developer.apple.com/library/archive/documentation/FileManagement/Conceptual/APFS_Guide/Features/Features.html).
  On the SHA-1 path, queue large directories first. After checking a
  directory clone, distribute short runs across that directory instead of
  waiting for all other directories. This combines
  [Git's directory locality](https://git-scm.com/docs/parallel-checkout)
  with [Sap's observations about adjacent claims](https://github.com/rtzll/sap/blob/3e2caaa6bcfe19b073f14c4839f543693f7c35f7/docs/benchmark.md).
  For a different SHA-1 revision, the Apple release splits branching
  groups over 512 files and considers pairs instead of requiring four.
  This limits repeated directory scans when the two trees differ. A
  changed same-mode sibling can join a batch only for immediate discard;
  the clone never supplies that file to Git's index.
  The Apple Silicon release schedules up to six tasks per available CPU
  with one 256 KiB buffer each. It verifies consecutive blocks from the
  same file, so it need not keep eight descriptors and buffers active
  per task. The portable APFS build uses up to ten tasks per CPU with
  eight 128 KiB buffers per task. Both cap at 32 tasks. Linux uses two tasks per CPU,
  at most 12, with eight 256 KiB buffers. All cap the count by complete
  groups of eight files and reserve 12 descriptor slots per task, with a
  one-task minimum. A blocked read can lend its CPU slot to another task;
  Linux reads below 16 KiB avoid the scheduler handoff.
  Linux skips repeated
  parent checks only for directory components shared with the previous
  validated parent. After checking a private clone,
  keep the worker's final no-follow stat for
  descendants. Renaming a parent does not rename its individual files.
  Refresh directly renamed root files, and let Git handle racy entries
  and write the final index. Do not change `core.trustctime`.
- [Microsoft's block cloning documentation](https://learn.microsoft.com/en-us/windows/win32/fileio/block-cloning)
  describes volume and alignment restrictions. The Windows benchmark
  records the actual filesystem, not just the OS label. No test changes
  security settings or formats the runner's disk.

## Next.js on APFS

To reproduce [the upstream small-file workload](https://github.com/dwisiswant0/git-coworktree/issues/2)
on Apple Silicon, start with a new input directory on APFS:

```sh
make
export PATH="$PWD:$PATH"
export KETSUEN_NEXT="$(mktemp -d)"
git -C "$KETSUEN_NEXT" init -q
git -C "$KETSUEN_NEXT" fetch --depth=201 https://github.com/vercel/next.js.git 91488f9db32a19b02e6756a4bcdb34fa487ef52f
git -C "$KETSUEN_NEXT" update-ref --no-deref HEAD FETCH_HEAD
cd tools
KETSUEN_PROFILE=1 blood --frozen run -- --next
```

The [Blood driver](../tools/next.blood) makes a private local clone,
checks the exact history, and alternates Git and Ketsuen for ten rounds
after a warm-up at each revision. Rows contain target, round (0 is warm-up),
position, program, add microseconds and microseconds through tracked
status. The runner rejects a fallback, dirty tracked status, wrong HEAD
or wrong tree. Cleanup is outside the timer. The upstream discussion uses
0.80× native time as a target, not a platform-independent guarantee.

## Windows ARM64 checkout tuning

The [worker sweep at 2928e0f](https://github.com/chosohq/ketsuen/actions/runs/53069937277/job/164335572235)
ran six rotating trials after a warm-up on one four-CPU Cobalt 100,
Windows 11 ARM64, native Git 2.56.1.windows.2 and NTFS (4 KiB clusters).
See the job log for timings in microseconds and the [method](#windows-arm64-worker-sweep).

| Git checkout workers | Median add (s) | Through first tracked status (s) |
| ---: | ---: | ---: |
| 2 | 18.870 | 19.177 |
| 4 | 16.973 | 17.313 |
| 6 | 14.613 | 14.998 |
| 8 | 16.645 | 16.943 |
| 12 | 13.793 | 14.076 |
| 16 | 11.912 | 12.166 |

16 workers beat 4 in five of six rounds, cutting median time through status
by 29.7% on this runner. The four workers in the traced warm-up lasted
5.71, 6.84, 16.34 and 18.06 seconds. The slowest held up the checkout.
The 4,096-entry cutoff is a conservative heuristic, not a measured crossover.
The count comes from the first 12 bytes of the source index, never from a
scan of every file. Unreadable, split or sparse indexes can underestimate
the work. Git still handles the target revision and owns the index.

## Historical: before native SHA-1 collision detection and ARM64 tuning

[fef8427](https://github.com/chosohq/ketsuen/commit/fef8427d24f4f0b5db9f995c7554823f4b840f63ed6aae9d50ed61357b35487b)
includes the APFS scheduler and lock ownership checks. Compare the
**median add / through first tracked status** in seconds within each row.
The harness checks every tracked file outside the timer. Six timed
rotations per program, after one warm-up each. No standby.

| Host and volume | Git | git-coworktree 0.1.1 | Ketsuen |
| --- | ---: | ---: | ---: |
| Linux x64, loop XFS | 4.515 / 5.034 | 2.489 / 2.526 | **1.858 / 1.908** |
| [Windows x64, NTFS](https://github.com/chosohq/ketsuen/actions/runs/53000141462/job/164104841213) | 10.216 / 10.380 | 10.570 / 10.758 | **6.484 / 6.783** |
| [Windows ARM64, NTFS](https://github.com/chosohq/ketsuen/actions/runs/53000141462/job/164104840835) | 14.845 / 15.126 | 15.628 / 15.842 | **12.588 / 12.789** |

Linux: two EPYC vCPUs, Git 2.56.1, Blood 0.0.28 release, generic CPU.
The warm-up verified 14,782 clones. Windows: Git 2.56.1.windows.2,
four logical processors (EPYC 9V45 and Cobalt 200), four Git checkout
workers, 4 KiB NTFS clusters and no block cloning. Ketsuen beat upstream
in all six Linux and x64 Windows rounds and four of six Windows ARM64
rounds. Runner CPU and load changed since the baseline below. Do not
attribute differences between runs to a macOS scheduling change.

The [native fixtures on macOS 26](https://github.com/chosohq/ketsuen/actions/runs/53000141443/job/164103990363)
passed, but GitHub did not allocate a macOS 26 benchmark runner. The
[APFS comparison](https://github.com/chosohq/ketsuen/actions/workflows/benchmark.yml)
now runs on macOS 15, the shared minimum for Ketsuen and Sap. Use the
four results from the same job, including Sap's actual 0.3.0 release.

<details>
<summary>Linux Pulumi samples (μs), sorted independently: add / through status</summary>

```text
worktree      4252079 4400869 4450245 4579577 4658277 5015070 / 4512261 4819729 4872949 5194594 5377554 5704941
coworktree    2299167 2449451 2473460 2503899 2738952 3207854 / 2329344 2486354 2508218 2544162 2773263 3250825
ketsuen       1691885 1755073 1831883 1883560 1924943 1936796 / 1733512 1799919 1885229 1930060 1957654 1980293
2b07efb       1933540 1962966 1964121 2082858 2121835 2203804 / 1973867 2000858 2001669 2121152 2163762 2254581
```

</details>

## Before the APFS scheduler

Before the APFS run scheduler, [9b96e3a](https://github.com/chosohq/ketsuen/commit/9b96e3a58380ab19276f6dae20acba17384c460897741270da4b9d554dd3438d)
used Blood 0.0.28 release builds. Seconds, **median add / through first
tracked status**, six measured rotations after a warm-up per program. Each
row uses one machine. Compare across a row, not across runners.

| Host and volume | Git | git-coworktree 0.1.1 | Sap 0.3.0 | Ketsuen |
| --- | ---: | ---: | ---: | ---: |
| Linux x64, loop XFS | 6.089 / 6.666 | 3.751 / 3.791 | — | **2.381 / 2.435** |
| [macOS ARM64, APFS](https://github.com/chosohq/ketsuen/actions/runs/52996405652/job/164091484682) | 7.496 / 7.751 | 4.826 / 4.882 | **2.438 / 2.495** | 2.545 / 2.604 |
| [Windows x64, NTFS](https://github.com/chosohq/ketsuen/actions/runs/52996405652/job/164092304162) | 19.330 / 19.591 | 21.234 / 21.524 | — | **13.108 / 13.477** |
| [Windows ARM64, NTFS](https://github.com/chosohq/ketsuen/actions/runs/52996405652/job/164092304231) | 21.158 / 21.459 | 21.180 / 21.483 | — | **18.370 / 18.809** |

The linked jobs contain every sample. Windows used four logical processors
(EPYC 7763 and Cobalt 100), Git 2.56.1.windows.2 and four Git checkout
workers. Neither NTFS volume could clone. No conclusion about ReFS follows
from these runs. The virtual M1 used macOS 26.7.3, Git 2.56.1 and
`BLOOD_CPU=apple-m1`. Each tool won three head-to-head rounds between
Ketsuen and Sap. The slower Ketsuen median motivated the APFS schedule above.

Linux used two AMD EPYC vCPUs, Git 2.56.1 and `BLOOD_CPU=generic`.
The warm-up verified 14,782 cloned files. The previous build
[2b07efb](https://github.com/chosohq/ketsuen/commit/2b07efbfe8de88e8408f3a7f744f66969b58cbd7ec7d2ba60358ceda83ea72d9) ran as
`git-ketsuen-start` in this comparison (2.911 / 2.969 s).

<details>
<summary>Linux Pulumi samples (μs), sorted independently: add / through status</summary>

```text
worktree      5531315 5548464 6045279 6132844 6144188 6413997 / 6132419 6260355 6575226 6757370 6779320 6819475
coworktree    3241333 3727907 3734452 3768226 3896067 4264016 / 3281388 3767963 3770947 3811016 3939352 4314454
ketsuen       2119659 2240338 2365817 2396871 2432615 2538382 / 2168063 2278930 2422290 2447725 2488276 2591648
ketsuen-start 2605229 2628977 2802818 3019672 3090609 3185031 / 2645504 2674338 2862616 3074395 3146573 3240866
```

</details>

## Historical: ordinary add on Linux x86-64 before the Blood-only verifier

Medians in milliseconds, **add / through first clean tracked status**.
No standby, background work or prebuilt checkout. These runs compare
[5cc1d24](https://github.com/chosohq/ketsuen/commit/5cc1d249c37b1b874e2a34ed86627c95f4b34aee89cdde002309f3957c8b082b)
with [git-coworktree 0.1.1](https://github.com/dwisiswant0/git-coworktree/commit/4f5e181061b3fc560f4df61ce510dbbea0a1c417)
on two AMD EPYC vCPUs, loop-mounted XFS with reflinks, Git 2.56.1
(native Git binaries first on PATH), Blood 0.0.28 release with
`BLOOD_CPU=generic` and the former external digest library. This is a
baseline, not a measurement of the current Blood-only executable.

| Workload | Git | git-coworktree | Ketsuen |
| --- | ---: | ---: | ---: |
| Pulumi, 14,811 paths | 5,635 / 5,928 | 3,126 / 3,168 | **2,827 / 2,891** |
| 128 MiB repeated | 167 / 539 | 213 / 595 | **66 / 72** |
| 128 MiB distinct | 166 / 504 | 211 / 631 | **138 / 143** |
| 4,096 small files | **239 / 285** | 405 / 462 | 319 / 367 |
| 2 GiB repeated | 3,224 / 4,874 | 3,200 / 4,538 | **171 / 179** |

On Pulumi, Ketsuen beat upstream in five of six rounds; the previous Ketsuen
release build took 13,203 / 13,392 ms on the same run. The new code
verified and placed 14,782 clones in the warm-up. Git wrote the nine empty
files and twenty small root files. Avoiding per-file publication helps on
small files, but native Git is still faster on the flat tiny-file fixture.
The 2 GiB case favors reuse of one verified 4 MiB blob. Its **18.7×**
command speedup over upstream is not representative of distinct files.

<details>
<summary>Linux samples (μs), sorted independently: add / through status</summary>

```text
Pulumi
worktree      5362280 5501414 5590355 5678861 5726495 5733464 / 5424958 5793481 5822810 6033830 6156893 6315663
coworktree    2955585 3040571 3048368 3204325 3359484 3457124 / 3000326 3083566 3084814 3251621 3404933 3497835
ketsuen       2555988 2565683 2796076 2858000 2961001 3057053 / 2603541 2617423 2872741 2909509 3016681 3103085
ketsuen-start 12726458 12791489 13015209 13391741 14385091 16132344 / 12891741 12914458 13196709 13587792 14573517 16333079

128 MiB repeated
git           138165 157495 166901 167378 169587 174119 192327 / 188088 423128 514648 538579 539240 637077 676197
ketsuen       60825 63220 65019 65923 66441 71480 75537 / 66744 68012 71705 71912 72313 79120 82238
coworktree    206862 210342 211467 212506 215262 218712 248220 / 524819 533423 584768 595059 601972 660253 711814

--unique
git           151261 164261 164586 166463 169733 170466 175553 / 447887 472196 500646 503796 595853 603917 613956
ketsuen       116390 126493 130087 137821 141638 141712 165460 / 121804 131523 135189 142906 147944 149117 171949
coworktree    191726 197025 200948 211345 211880 233696 256648 / 524292 531319 547777 630816 656438 658061 734050

--small
git           200584 204890 231313 238588 240224 244532 250775 / 257225 257343 271192 284990 295918 301121 311373
ketsuen       290214 303010 303403 319057 356883 358319 373619 / 323940 343676 351519 367289 377035 412606 428923
coworktree    373656 381991 389327 404590 416943 417637 475786 / 420125 446036 449778 461667 465716 477315 536828

--large
git           3082004 3155917 3221859 3224395 3226083 3266403 3309011 / 4120693 4193446 4339672 4873844 5077885 5109604 5556213
ketsuen       140911 150194 160502 170849 179275 332934 438993 / 149284 159675 169044 179098 188327 340899 447096
coworktree    2938923 2978488 3029276 3200179 3226162 3337135 3351554 / 2996632 3572079 3811416 4537605 4807752 5111951 5340095
```

</details>

## Standard add on Pulumi

The [APFS comparison](https://github.com/chosohq/ketsuen/actions/workflows/benchmark.yml)
runs the same checkout protocol on macOS ARM64 using checksum-pinned
Sap 0.3.0 and git-coworktree 0.1.1 releases. Read the four `add` and
`with status` lines in the final step for that run's medians and samples.
Sap's published 1.38 s used a different build on an M1 Pro. Use the
same-host results rather than treating that number as a baseline for
GitHub's virtualized M1 or Linux.

This is the [14,811-file tree from Sap's demo](https://github.com/rtzll/sap/blob/3e2caaa6bcfe19b073f14c4839f543693f7c35f7/twig-results/README.md).
The [Blood runner](../tools/pulumi.blood) creates an isolated local clone of
the pinned commit. On Windows it enables `core.longpaths` only in that
disposable clone: the full temporary path can reach 260 characters when
Git expands `RUNNER~1` during worktree removal. No setting in the input
repository or the user's configuration changes.
Each tool gets one warm-up and six timed checkouts,
rotating order with warm filesystem caches. No standby, daemon or pool.
Each command creates a fresh detached checkout. The second timer starts
at the same instant and ends after the first clean tracked-file status.
Each column is the median of its own samples.

```sh
export PATH="$PWD:$PATH" # git-ketsuen and git-coworktree must be on PATH
export KETSUEN_TEST_DIR=/absolute/path/on/volume
export KETSUEN_PULUMI="$KETSUEN_TEST_DIR/input"
git init -q "$KETSUEN_PULUMI"
git -C "$KETSUEN_PULUMI" fetch --depth=1 https://github.com/pulumi/docs.git 430261138aa08539cd598b9269bfe8f82fd49b78
git -C "$KETSUEN_PULUMI" update-ref --no-deref HEAD FETCH_HEAD
cd tools
blood --frozen run -- --benchmark --pulumi
```

Use a new `input` directory. The harness invokes `git worktree add`,
`git coworktree add` and `git ketsuen add` with `--detach ../review HEAD`.
If present, `git-sap` runs via `git sap new` with `SAP_NO_POOL=1` and
`git-ketsuen-start` runs via `git ketsuen-start add`. This optional
baseline was [2ea9fb6](https://github.com/chosohq/ketsuen/commit/2ea9fb6ef3251d51cb7184ea5732cccc31a6fabf7f4aec590de7093e461b99a6)
in the historical Linux run. Record the exact revision used in each run.
All run `git status --porcelain --untracked-files=no` immediately after
creation. Then the harness checks the index tree, commit, file modes,
bytes and distinct source/destination file identities before removal.
This is a latency comparison, not a disk-space benchmark.

### Windows ARM64 worker sweep

Use `--benchmark --pulumi --workers` on a volume where `doctor` reports
no cloning. The same runner times `git -c checkout.workers=N ketsuen add`
for 2, 4, 6, 8, 12 and 16 workers. It rotates each count through all six
positions. Only the excluded warm-up enables `GIT_TRACE_PERFORMANCE` to
check that Git actually started the requested number of workers. No setting
is persisted. Keep this separate from the default-vs-competitor comparison.

Git [splits by file count](https://github.com/git-for-windows/git/blob/v2.56.1.windows.2/parallel-checkout.c#L467-L505),
not bytes. For this tree, four contiguous groups of equal file counts
contain about 764, 129, 79 and 222 MiB. More workers can reduce the longest
queue, but each one also costs another process and may contend for IO.
Compare worker counts within a single run, not across runner generations.

## Fork on Pulumi

Build the release with `bash scripts/build`. Use the same `PATH`,
`KETSUEN_TEST_DIR`, pinned input and `tools` directory as
[standard add](#standard-add-on-pulumi). No git-coworktree installation
is required: ordinary worktree creation doesn't reproduce a dirty index.

```sh
blood --frozen run -- --benchmark --fork
blood --frozen run -- --benchmark --fork --extras
blood --frozen run -- --benchmark --fork --series
```

The [Blood runner](../tools/fork_benchmark.blood) stages `README.md` and a
new binary, edits both again, changes `.editorconfig` and deletes
`CODE-OF-CONDUCT.md`. The result is 14,811 tracked working files and
1,255,506,883 bytes. It times `git ketsuen fork -b try/one`, Sap on macOS
if installed, and an optional prior build named `git-ketsuen-start`.
The Git control writes separate staged and unstaged binary patches, runs
`worktree add -b`, then applies the first patch with `--index` and the
second without it. The control is specific to this fixture, not a
general replacement for `fork`.

`--extras` adds 64 untracked notes and 512 ignored files (128 MiB)
under `node_modules`. It passes `--untracked --include node_modules`
and omits the Git control, which doesn't copy those files. No pool or
standby is used. Run each selection independently.

For `--series`, run all six rounds, alternating Ketsuen and Sap when Sap
is installed. Clear only the disposable fixture's Ketsuen verification
cache before each series. Time `fork -b try/one`, `try/two` and
`try/three` from the original worktree without intervening status,
verification or cleanup. Report each return time and the whole interval.
Verify the three worktrees after the last command. This measures an empty
verification cache, not cold operating-system caches.

For the single-command comparisons, report round zero separately and
rotate the order for six measured rounds. Both timers
start immediately before creation. The second ends after
`git status --porcelain --untracked-files=no`. For the cost of status
alone subtract within each row, **then** take the median. Outside both
timers check the commit, branch, tracked status, both binary diffs, donor
index bytes, tracked file modes, independent identities, file contents
and deletion, then remove the worktree and branch. The benchmark reports
microseconds, not space saved.

### Tracked forks at 2cc6fda

[Release build](https://github.com/chosohq/ketsuen/commit/2cc6fda151f3042295a6d7d47a93bdd4378fc48f6a27012f6e0a5521d6e24c97)
against [the previous release build](https://github.com/chosohq/ketsuen/commit/18146f5cfbf1ca2005056a54ca3fb879bed1c151ed3ec4fe96b102aee539cc66),
Blood 0.0.28. Median **creation / through first tracked status**, seconds.
Compare within each row. The M2 Pro had 12 cores, macOS 26.7.3, Git
2.51.0 and the Apple SHA-1 backend. Linux had two AMD EPYC vCPUs, Git
2.56.1 and the x86-64-v3 backend. XFS was a loop volume with reflinks;
ext4 used ordinary copies.

| Host | Ketsuen | Previous | Sap 0.3.0 | Git patch replay |
| --- | ---: | ---: | ---: | ---: |
| M2 Pro, APFS | 1.296 / 1.344 | 16.072 / 22.220 | 0.747 / 7.679 | 7.240 / 7.277 |
| Linux x64, XFS | 2.418 / 2.478 | 9.249 / 12.318 | — | 5.150 / 5.312 |
| Linux x64, ext4 | 2.538 / 2.646 | 9.258 / 12.408 | — | 5.470 / 5.574 |

Ketsuen beat the previous build and Git on both timers in all six rounds
per volume. Sap returned sooner in all six rounds on APFS; Ketsuen was
faster through status in all six. Status alone took a median 49 ms for
Ketsuen versus 6.90 s for Sap and 40 ms for Git. This is **not** a 100×
end-to-end improvement or a prediction for small trees.

<details><summary>Measured pairs in round order (μs, excluding warm-ups)</summary>

```text
APFS
Ketsuen  1285773/1333087 1262444/1312018 1142027/1191087 1305416/1354565 1616402/1664645 1492220/1541646
Previous 13752964/17341756 12887849/16789154 15790012/21893676 16560651/23169384 16353855/22546708 20478484/27724451
Sap      733856/7443522 733509/7220642 719575/8240772 759865/7622068 796932/7735222 760086/8161050
Git      6702543/6911475 6994409/7028249 6427089/6462650 7486031/7526209 9209187/9249146 8887299/9062425
XFS
Ketsuen  2777801/2844753 2496437/2553118 2280241/2347913 2339655/2402985 2509768/2574619 2109565/2167370
Previous 9127972/12257494 9071055/12278481 9157686/12192701 10122263/13529316 9840190/12920689 9339964/12356533
Git      5061918/5113646 5239456/5501902 4801700/5152059 5237147/5471197 5525362/5577133 4943972/4988422
ext4
Ketsuen  2410676/2472152 2653941/2740912 2491940/2553219 2614966/2684112 2532735/2695821 2543120/2608536
Previous 9708468/12783264 8909058/11848288 9174891/12407173 9971768/13261712 9103351/12297388 9341194/12409344
Git      5386451/5725778 5477201/5517680 5591260/5629531 5150131/5280044 5491269/5881744 5463209/5504119
```
</details>

## Synthetic fixtures

Build the release executable with `bash scripts/check`. For an optional
third baseline, install `git-coworktree` on PATH. Use a writable test volume
with at least 512 MiB free. From the repository:

```sh
cd tools
export KETSUEN_TEST_DIR=/absolute/path/on/volume
blood run -- --benchmark
blood run -- --benchmark --unique
blood run -- --benchmark --small
blood run -- --benchmark --large
```

The Blood runner creates a disposable SHA-1 repository with 32 identical
4 MiB files and 256 small files. `--unique` changes the prefix of each large
file to give each a distinct blob. `--small` uses only 4,096 small files.
`--large` uses 512 identical 4 MiB files plus 256 small files and needs at
least 5 GiB free. The runner rotates the programs' order, warms each once,
times seven detached checkouts at HEAD and reports the median. It measures
both the command and the interval from command start through the first
clean `git status --porcelain --untracked-files=no`. Removal is outside the timed interval.
There are no includes, so all programs produce the same checkout.

## Historical: before optimizing add

The measurements below predate the parallel verifier and private stat
cache. They used `git status --porcelain` including untracked files.
The optional standby comparison now requires `--standby`.

`take` moved a clean, detached worktree in 14.96 ms versus 2,873.48 ms for
an upstream `add` (192×). Through first status it was 20.16 ms versus
3,640.10 ms (181×). This compares wait time when a standby already exists,
not equivalent work. Creating that standby separately cost 7.18 seconds.
If you don't have idle time to prepare, upstream was faster on these runs.

Medians in milliseconds. Each pair is **command / through first status**.
Preparation is a separate, one-time cost for each handoff.

| Fixture | Git | git-coworktree | Ketsuen add | Ketsuen prepare | Ketsuen take |
| --- | ---: | ---: | ---: | ---: | ---: |
| 128 MiB repeated | 192 / 694 | 248 / 683 | 849 / 853 | 860 | 19 / 25 |
| 128 MiB distinct | 179 / 652 | 239 / 672 | 1,093 / 1,099 | 1,155 | 19 / 25 |
| 4,096 small files | 262 / 312 | 456 / 512 | 794 / 841 | 814 | 27 / 42 |
| 2 GiB repeated | 3,077 / 4,294 | 2,873 / 3,640 | 7,693 / 7,700 | 7,181 | 15 / 20 |

Same Linux environment and upstream revision as below, using Git's native
executable directory first on `PATH` for every participant, not the host
launcher. The earlier timings below are not directly comparable. On the
2 GiB workload, before reusing verified samples, the same benchmark measured
15.40 s for Ketsuen add and 12.96 s for prepare. The optimization avoids
rehashing identical staged content, but Git still refreshes every entry.
The workload is synthetic, the files are highly compressible, and the
results are sensitive to the filesystem, machine load and Git's stat cache.
Handoff is an alternative to waiting, not a reduction in total CPU or I/O.

<details>
<summary>Sorted observations (μs), including setup and first status</summary>

Each row lists command samples, then command through status. Preparation
has no second series. Series are sorted separately, not paired by position.

```text
128 MiB repeated
git     170939 175659 180460 191659 194530 199671 202161 / 584470 599549 602592 693673 711684 713134 749936
upstream 212311 239432 242219 247629 255793 268139 277640 / 356976 641228 669122 682984 727903 735489 778572
add     673571 700438 752025 848847 1457025 1665419 1875267 / 678016 707249 757019 852989 1461796 1670121 1881339
prepare 661984 710066 773517 859626 1499143 1616747 1671760
take    14477 15909 17662 19256 19781 19954 22981 / 19223 21790 22009 25159 25841 25889 28196

128 MiB distinct
git     152602 177541 179008 179042 194382 195510 196453 / 200794 590619 615709 652105 666703 666953 752801
upstream 220474 237826 238638 238960 242930 245506 246455 / 608289 621446 659280 671718 720185 722867 744033
add     928502 1045130 1051153 1093348 1130676 1228214 1798014 / 933428 1049874 1087390 1098601 1134841 1232578 1802335
prepare 989463 989560 1134063 1154828 1189275 1222509 1297778
take    13844 17763 18044 18690 43988 44967 50532 / 18347 22487 24735 24781 75374 85718 90231

4,096 small files
git     236018 245038 249131 262267 265372 273156 281205 / 299363 310953 311386 311508 325724 330009 338621
upstream 434451 441980 447393 456378 458646 471077 494123 / 476056 488749 489852 512042 525714 528600 558844
add     756204 778944 780138 794492 808199 814939 886618 / 797908 801864 807263 841326 862978 866088 930483
prepare 770789 793754 813657 813979 824754 831628 903428
take    21396 22823 23112 26820 27095 66712 72690 / 32829 35163 39624 42244 42853 122370 129697

2 GiB repeated
git     2668182 2902531 3019534 3076505 3166014 3535027 3854996 / 3355107 3481871 3874524 4293880 4606880 4740656 5286072
upstream 2733818 2734238 2767164 2873482 2891127 3031275 3169784 / 2988840 3564880 3567741 3640103 4176223 4579610 4612791
add     6349963 6557812 6862645 7692782 7777083 8073008 9060423 / 6355481 6562920 6869010 7699818 7783552 8079336 9066153
prepare 6510010 6543656 7031551 7180587 7187683 7344569 7944681
take    12603 14052 14124 14960 15235 18395 18477 / 16930 18596 19290 20156 20378 23572 24535

2 GiB repeated before sample reuse
add     13474067 14459616 15004172 15399597 16173705 16671764 17160803 / 13480230 14465205 15010065 15405797 16179995 16678384 17167351
prepare 12067107 12258345 12748751 12958519 13666654 14057596 16692063
```

</details>

### Initial Linux measurement

Linux x86-64, two CPUs, XFS `reflink=1` on a loop image, Git 2.56.1,
Blood 0.0.28 release with `BLOOD_CPU=generic`, upstream
[4f5e181](https://github.com/dwisiswant0/git-coworktree/commit/4f5e181061b3fc560f4df61ce510dbbea0a1c417).
The host's Git launcher adds overhead to each invocation. Sorted samples in
microseconds:

| Program | Median | Samples |
| --- | ---: | --- |
| `git worktree` | 171,711 | 161232, 163155, 165602, 171711, 190432, 192359, 195421 |
| `git coworktree` | 445,125 | 377105, 387347, 431042, 445125, 468362, 478359, 479201 |
| `git ketsuen` | 1,027,158 | 886533, 922701, 974779, 1027158, 1091483, 1136064, 1147174 |

Ketsuen took **2.31× as long as upstream** on this fixture. Git tracing on
a separate 128 MiB checkout showed two expensive reads: `hash-object` checks
private clones before publication, then `update-index --really-refresh`
verifies them for Git. This is a deliberate tradeoff against exposing dirty
source bytes or maintaining a custom index writer. These results are not
predictions for other machines or repositories.

To check space sharing on Linux use `filefrag -v` on both copies of a large
file on XFS: compare physical extents and look for `shared`. Change one
copy in place and verify the other is unchanged. Neither the apparent file
size nor the sum of `du` for two worktrees measures exclusive blocks.

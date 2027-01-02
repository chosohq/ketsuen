# Ketsuen

Create independent Git worktrees without writing a second copy of every
unchanged file. Ketsuen is a native [Blood](https://github.com/anomalyco/blood)
rewrite of [git-coworktree](https://github.com/dwisiswant0/git-coworktree),
licensed under [Apache 2.0](LICENSE).

```sh
git ketsuen doctor
git ketsuen add -b feature ../feature
git ketsuen list
git ketsuen remove ../feature
```

Use it from a working tree like `git worktree`. Git still decides what
belongs in the checkout. Ketsuen adds an on-disk clone probe, optional JSON
statistics and a previewable, resumable way to bring along ignored files,
including on Windows. It never installs a hook or changes Git configuration.

## On-demand checkout

`git ketsuen add` needs no standby, daemon or background preparation. It
verifies files during creation, not on the next `git status`. See the
[release measurements](docs/benchmark.md) for both command time and time
through the first clean status.

### Fork unfinished work

Use `add` for a clean checkout. Use `fork` to try multiple approaches to
an unfinished change. **Pause edits, staging and builds** until all the
commands finish. Run each one from your original worktree:

```sh
git ketsuen fork -b try/one
git ketsuen fork -b try/two
git ketsuen fork -b try/three
```

Each new branch starts at the same `HEAD`. Even if you staged part of a
file and kept editing, the copies start with the same `git diff --cached`
and `git diff`. You can edit, stage and commit independently. Ketsuen
doesn't change the original files or index, stash changes or create a
commit. Git history and refs are shared; a merge or rebase in progress
stays in the original.

From a worktree named `project`, `try/one` creates `../project-try-one`,
even when invoked in a subdirectory. Slashes in branch names become
hyphens in the folder name. Pass a path to choose another location, or
use `--detach` (`-d`) with a path for a copy without a branch:

```sh
git ketsuen fork -b try/four ../four --include target
git ketsuen fork --detach ../scratch --untracked --print-path
```

- By default only tracked work comes along. `fork` never applies
  `.worktreeinclude` automatically. **Check for secrets** before opting in.
- `--untracked` also copies the files listed by
  `git ls-files --others --exclude-standard`. They stay untracked.
  This includes files left on disk by `git rm --cached`.
- Each `--include` selects a literal ignored directory relative to the
  worktree root, not a glob. Both worktrees must ignore the directory
  itself (`target/`, not just `target/*`). Selections must not overlap or
  contain tracked files. Git may discard ignored files on worktree removal.
- Choose a **new** path with an existing parent outside the source and
  Git directories. Use the same clone-capable volume for shared blocks.
  Where cloning isn't available, `fork` copies bytes, never hard links.
  `--print-path` prints only the resulting absolute path on success.

On large compatible Linux and macOS worktrees, `fork` verifies private
copies against their staged blobs so Git can skip rereading clean files
on the first status. [Measure both creation and first status](docs/benchmark.md#fork-on-pulumi).

On Apple Silicon, a SHA-1 fork can start verifying large files while APFS
clones directories and save confirmed results for later forks.
Each fork still checks the new copy
and the original against the [same verified data stream](docs/production.md#checkout-design-and-failure-boundaries).
The cache holds no file contents or names. Remove `fork-*` under
`~/Library/Caches/ketsuen` (or `$XDG_CACHE_HOME/ketsuen` when configured)
to clear it. `KETSUEN_VERIFY_GIT=1` disables this reuse for `fork`.

`fork` needs Git 2.45+ with `--no-lazy-fetch`, a committed `HEAD` and
an unlocked index. It stops on conflicts, intent-to-add, skip-worktree or
assume-unchanged flags, sparse checkouts, submodules, checkout filters,
`post-checkout` hooks, unsafe or non-UTF-8 paths, nested repositories
in selected directories and special files. Unix links must point directly
within the worktree; a target left out of the copy can leave a dangling
link. Inside an ignored directory, links must resolve within that selection.
Windows symlinks and junctions aren't copied.

Each command takes a separate snapshot. Wait for a successful exit before
using the result. A failed fork never falls back to a clean checkout. If
Git registration already started, inspect `git worktree list --porcelain`,
the branch and the destination [before retrying](docs/production.md#checkout-design-and-failure-boundaries).

### Optional standby

For a large repository or the next agent session, move the expensive part
off the critical path:

```sh
git ketsuen prepare ../standby         # do this ahead of time
git ketsuen take ../standby ../review  # claim it once, when work starts
git -C ../review switch -c feature     # optional: start a branch
```

`prepare` creates a real, detached worktree at the source's current commit.
It consumes time and storage up front. `take` checks that the standby still
belongs to this repository, is clean and detached at that commit, and that
the requested destination does not exist. It then asks Git to **move**, not
copy, the worktree. Only now are the current ignored files included and
`post-checkout` run. The standby is consumed even if that hook fails.

Use a separate standby path for each checkout, on the destination volume.
Leave it untouched, including its index and Git configuration. If HEAD
changes or `take` refuses the move, inspect the standby with `git -C
../standby status --ignored`. To discard an unused, clean standby run
`git worktree remove ../standby`. Git's normal move restrictions apply,
including its restrictions on worktrees with submodules.

This reduces **wait time**, not total work. For a one-off checkout, use
`add`. See [timings including preparation and first status](docs/benchmark.md).

## Install

Download your platform's archive from a successful
[Production build](https://github.com/chosohq/ketsuen/actions/workflows/production.yml).
Verify it against `SHA256SUMS` and the workflow summary before extraction.
See the [build and verification guide](docs/production.md) for checks,
supported environments and limitations. The production Mac executable
requires [Developer ID signing and Apple notarization](docs/production.md#apple-signing-setup).
PR builds are for testing and don't use Apple credentials.
Extract the archive (including the `.tar.gz` on Unix) and put `git-ketsuen`
or `git-ketsuen.exe` on `PATH`. Check `git ketsuen --version` from a terminal.
Git discovers the executable by its `git-` prefix. No Blood runtime is needed.

On Linux x64 there is one `ketsuen-linux-x86_64` archive. Its generic
executable selects the x86-64-v3 verifier only when the CPU **and OS**
enable the required instructions. Other x64 CPUs keep the portable
verifier. Both check for collisions. The Ubuntu 24.04 build targets
glibc, not musl. CPU portability doesn't imply compatibility with older
system libraries.

To build from source, install [Blood 0.0.28](https://github.com/anomalyco/blood/releases/tag/v0.0.28)
and its native build prerequisites. Use Git 2.45+ for `fork` and the test
suite; the managed `add` path supports Git 2.36+.
The executable, libraries, tests and benchmark driver are written in Blood.
Platform bindings handle filesystem operations and the Linux x64 CPU probe.
Git is a runtime dependency.

```sh
git clone https://github.com/chosohq/ketsuen
cd ketsuen
make
mkdir -p "$HOME/.local/bin"
install -m 755 git-ketsuen "$HOME/.local/bin/git-ketsuen"
```

`make` runs `blood pkg fetch` and `bash scripts/build`. Acceleration is
automatic in the default build and production archives. Run `git ketsuen
doctor --json` to see `sha1_verifier`: `apple-sha1`, `x86-64-v3`, or
`portable`. This reports the selected backend, not whether a particular
checkout qualifies for cloning. All three check for collisions.

The script builds both verifier targets on x64 Linux with glibc 2.33+
and links them into one binary. It requests a generic build on other x64
Linux systems. For a single portable CPU target instead, run
`BLOOD_CPU=generic blood --frozen build --release -o git-ketsuen`.
Blood's default direct x64 build targets v3, **not** automatic dispatch.
With `KETSUEN_PROFILE=1`, an eligible Linux SHA-1 checkout reports whether
the runtime selected v3. Neither the binary nor the CPU probe needs Bash.

On Apple Silicon, the default build requires Blood's ARM SHA-1 instructions
with collision detection. Blood 0.0.28 keeps its block operation private,
so the script builds a temporary standard library from the checksum-pinned
Blood sources with adapters for [SHA-1 blocks](apple/sha1_blocks.blood)
and [bounded I/O workers](apple/tasks_io.blood).
It does not change your installed compiler or libraries. Set
`KETSUEN_BLOOD_SOURCE` to the matching local source archive to avoid the
download. A direct `blood --frozen build --release -o git-ketsuen` uses
the stock library and the portable checked verifier instead.

Two library packages can also be used without the CLI:
[cpudispatch](pkg/cpudispatch) selects the CPU target and
[sha1dc](pkg/sha1dc) verifies streams. Both are pure Blood and request
no host capabilities. The [Linux adapter](linux/host/clone.blood) keeps
the platform binding and static-library calls in the application.

On Windows, use [Blood's Windows setup](https://github.com/anomalyco/blood/blob/v0.0.28/docs/windows-bootstrap.md)
and Git for Windows. From PowerShell in the cloned repository:

```powershell
blood pkg fetch
$env:BLOOD_CPU = "generic"
blood --frozen build --release -o git-ketsuen.exe
$env:Path = "$PWD;$env:Path"
git ketsuen doctor --json
```

That PATH change lasts for the current PowerShell session. For permanent
installation, copy the executable into a directory already on your user PATH.

| Native target | Copy-on-write path | If unavailable |
| --- | --- | --- |
| Linux x86-64 and ARM64 | `FICLONE` on capable volumes such as XFS or Btrfs | Git checkout + independent includes |
| macOS 15+ Apple Silicon | `fclonefileat` on APFS | Same fallback |
| Windows 10/11 x64 and Windows 11 ARM64 | Best-effort `FSCTL_DUPLICATE_EXTENTS_TO_FILE` on compatible volumes such as ReFS | Same fallback, including ordinary NTFS |

Blood's Windows toolchain is experimental. On Windows without cloning or
includes, Ketsuen asks Git for one checkout worker per available CPU, up
to eight, for this command only. On ARM64 with at least four available
CPUs and 4,096 source index entries it requests 16 instead. More workers
can overlap disk waits. Git still applies its parallelism threshold. An existing
`checkout.workers` setting wins, including `1`. `KETSUEN_NATIVE=1` bypasses
this tuning. Cloning is volume- and file-dependent: try
`git ketsuen doctor --json /path/to/existing/directory` on the intended
volume. This writes and removes a small temporary probe, then reports
whether editing the clone left its source unchanged. Cross-volume worktrees
do not share blocks.

On ReFS, Ketsuen tries a whole-cluster prefix and copies a short remainder.
Files smaller than one cluster, files of 4 GiB or more and unsupported
files use Git or the regular include copy path.

For ARM64 use the `ketsuen-linux-arm64` or `ketsuen-windows-arm64` artifact,
not the intermediate test bundle. Linux ARM64 has its own Blood compiler.
Blood 0.0.28 ships only an x64 compiler for Windows, so CI cross-compiles the
ARM64 executables on Windows x64, then checks the machine type and runs them
on Windows 11 ARM64. To cross-build on Windows x64, install the Visual Studio
ARM64 C++ tools and run:

```powershell
blood --frozen build --release --target windows-arm64 -o git-ketsuen.exe
```

32-bit ARM is not a supported Blood target.

## Bring ignored files along

At the root of the **source** worktree, create `.worktreeinclude` using Git
ignore patterns:

```gitignore
.env.local
cache/
config/dev.json
```

Only regular files that are **both** ignored by Git and selected here
qualify. Review the patterns and checkout hooks before using this in a
repository: ignored files may contain secrets. Omit sensitive paths if the
destination should not receive them. Use `KETSUEN_NATIVE=1` for a plain
`git worktree add` instead.

On a managed `add`, these files arrive before `post-checkout`. For an
existing worktree of the same repository:

```sh
git ketsuen include --dry-run ../feature   # JSON array, no writes
git ketsuen include ../feature             # only missing files
```

Existing files are never replaced. A second run can fill gaps in an existing
directory. Symlinks, special files, nested repositories, unsafe names and
missing tracked parents (including sparse paths) are skipped. The file
contents are published individually, not as one directory transaction.
Extended attributes and empty directories are not guaranteed. On volumes
without cloning, allow space for full copies.

```sh
KETSUEN_STATS=1 git ketsuen add --detach ../review HEAD~1
```

Statistics go to stderr. `tracked` and `tracked_bytes` count verified clones
placed **before** Git's final checkout. `stat_cache` reports whether Git
accepted the verified clone metadata. `batched` counts verified files
from APFS directory clones. `workers` is the requested Git worker count
on Windows, or zero when Ketsuen leaves it alone. `included` counts ignored files
placed, `copied` and `copied_bytes` count the copy fallback, and `skipped`
and `failed` cover include conflicts and errors. These are logical bytes,
not disk savings. A managed add warns on include failures and keeps the
checkout. Standalone `include` returns a failure status on errors.

## How it works

1. Ask Git to register a locked worktree without checkout. Preserve a
   requested `--lock` and `--reason`.
2. Let Git read the target tree. Walk two sorted listings together,
   matching ordinary entries by path, mode, stage and object ID. Skip
   sparse checkouts, incompatible settings and transformed paths. On Unix,
   `eol=lf` paths without other transformations also qualify if no chunk
   contains a carriage return. For large same-commit SHA-1 checkouts on
   Linux and macOS,
   Ketsuen can start staging from the source listing while Git reads
   the target. If the entries or LF paths differ, it discards that stage.
3. Clone candidates into a private tree. On APFS, try a directory at a
   time when its entire inventory matches. Check the clone again for
   extra entries, special files and links. Across revisions, the Apple
   SHA-1 pipeline can keep a directory batch when only a sibling's blob
   ID changed. The worker discards that private file before publication
   and Git writes the target version. Bounded Blood workers hash the
   **cloned bytes** as Git blobs and check metadata before and after reading.
   Ketsuen uses a Blood SHA-1 collision detector and Blood's standard SHA-256.
   Linux can check eight SHA-1 streams together. The Apple Silicon release
   screens eight consecutive blocks of one file together, then uses the
   CPU's SHA instructions in file order. macOS workers can start on
   completed directories without waiting for the last directory clone.
   Repeated plain blobs of the same mode can reuse one verified sample
   by reflinking it to distinct inodes. Git writes rejected files. Linux
   leaves root files smaller than 4 KiB to Git: individually reflinking
   and renaming them can cost more than writing their contents.
4. Publish verified top-level entries with no-replace renames on Unix.
   Supply a private v2 stat cache as input to `git reset --hard` **in the
   newly created worktree only**. Git fills missing entries and writes the
   complete index. On APFS, when every entry is verified and matches
   Git's full v2 index, `git reset --mixed --no-refresh` can instead reuse
   Git's tree cache without a second walk of the files. Check the staged
   tree against `HEAD` and install only
   the Git-written result under `index.lock` if the original destination
   index hasn't changed. Windows and cache misses use Git's ordinary
   refresh and reset instead.
5. Release the temporary lock, apply includes and
   run the source repository's `post-checkout` hook once.

Other Git worktree commands run as-is. Unrecognized or abbreviated `add`
options, `--orphan`, `--no-checkout`, redirected Git directories or indexes,
unborn HEAD and older Git versions go to Git without automatic includes.
The managed path expects UTF-8 names and never patches the source index.
The extra index operations may trigger `post-index-change` more often than
native Git. A failing `post-checkout` keeps the worktree and returns failure.

### SHA-1 and SHA-256

Ketsuen follows the repository's object format automatically. Check it
with `git rev-parse --show-object-format`. A SHA-256 repository uses
64-character IDs, including in linked worktrees. For a new repository use
`git init --object-format=sha256`. [GitHub's SHA-256 support](https://docs.github.com/en/repositories/creating-and-managing-repositories/about-repositories#about-sha-256-repositories)
is in public preview; use Git 2.41+ to clone an empty SHA-256 repository.

For SHA-1, workers check the Git blob stream for known collision patterns
while computing its ID. Ketsuen discards suspicious clones and lets Git
write the committed version. This [Blood port](docs/verification.md#blob-verification)
is not an audit or a guarantee against future attacks. It does **not**
make SHA-1 as strong as SHA-256. Set `KETSUEN_VERIFY_GIT=1` for an additional
read with the installed Git before publication, or `KETSUEN_NATIVE=1`
for Git alone.

Use trusted local worktrees. Do not concurrently replace directories or
change checkouts during a run. If checkout is interrupted, inspect
`git worktree list --porcelain` and the new directory before unlocking or
removing it. Ketsuen does not recursively delete an incomplete worktree
that may now contain your files.

## Evidence and contributing

Run `bash scripts/check` (Git Bash on Windows). See the
[engineering rules](AGENTS.md), [proof inventory and native tests](docs/verification.md)
and [reproducible benchmark](docs/benchmark.md). The goal is space-efficient
isolation, not a guaranteed speedup.

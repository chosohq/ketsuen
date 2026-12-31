# Measuring checkout

Build the release executable with `bash scripts/check`. For an optional
third baseline, install `git-coworktree` on PATH. Use a writable test volume
with at least 512 MiB free. From the repository:

```sh
cd tools
KETSUEN_TEST_DIR=/absolute/path/on/volume blood run -- --benchmark
```

The Blood runner creates a disposable SHA-1 repository with 32 identical
4 MiB files and 256 small files. It rotates the programs' order, warms each
once, times seven detached adds at HEAD and reports the median. It verifies
the resulting worktree is clean and removes it outside the measured interval.
There are no includes, so all programs produce the same checkout.

## Initial Linux measurement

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

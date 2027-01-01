# Production builds and operating limits

## Build

Use **Actions → Production build → Run workflow** on an approved branch
or tag. GitHub lists a manual workflow after its file reaches the default
branch. The selected ref must also contain the workflow. The job has
read-only repository permissions. It does not create tags, publish a
GitHub Release, sign executables or change an installation.

The [manual workflow](../.github/workflows/production.yml) calls the
[same native matrix](../.github/workflows/check.yml) as pull requests at
the selected revision. It verifies toolchain hashes, checks and lints
Blood, proves the [policy models](verification.md), builds and exercises
the release executables. Windows ARM64 is built on Windows x64 and
tested on a native ARM64 runner. The [packager](../scripts/package)
consumes those binaries without compiling again. It checks machine types
and bundled documents. A missing platform, failed fixture or unexpected
architecture prevents the combined upload.

Download **ketsuen-production-VERSION-COMMIT** from the successful run,
not the intermediate Windows test bundle. The combined artifact contains
three Unix `.tar.gz` files, two Windows `.zip` files, `BUILD.txt` and
`SHA256SUMS`. Retention is 30 days or the repository maximum if shorter.
Before installing:

1. Confirm the source commit, run and compiler in `BUILD.txt`. Compare
   the checksums to the **Validate distribution** job summary. A checksum
   packaged alongside a binary by itself does not establish authenticity.
2. From the unpacked distribution, run `sha256sum -c SHA256SUMS` on
   Linux or `shasum -a 256 -c SHA256SUMS` on macOS. On Windows compare
   `Get-FileHash -Algorithm SHA256 .\ketsuen-*.zip` to the summary.
3. Extract only the matching platform archive. Keep the previous binary
   for rollback. Put `git-ketsuen` or `git-ketsuen.exe` on PATH and check
   `git ketsuen --version` and `git ketsuen doctor --json` on the target
   volume. Test an ordinary detached checkout and removal in a disposable
   repository before rolling out.

`make` is the default Unix source build. Apple Silicon must report
`apple-sha1`; missing pinned sources or a stock verifier stop that build.
The vendor SDK stays untouched. Linux glibc x64 automatically selects
`x86-64-v3` when the OS and CPU allow it. Other targets can report
`portable`. No environment opt-in or post-install setup is required.
The portable backend is collision-checked too. A raw `blood build` is
not the distribution build: it cannot build the temporary Apple standard
library or link both Linux CPU targets.

## Checkout design and failure boundaries

| Stage | Owner | If a prerequisite fails |
| --- | --- | --- |
| Argument routing, registration and worktree locks | Git, via [add](../add.blood) | Unsupported invocations pass through. A managed add validates the new root and common repository before checkout. |
| Clone eligibility and staging | [Inventory](../seed.blood), [APFS groups](../directories.blood), [OS bindings](../clone.blood) | No clone support means Git checkout. An unsuitable directory is split; an invalid private copy is discarded, not published. |
| Content and metadata | [Blob verifier](../blob.blood), [stream workers](../streams.blood) | Check actual staged bytes, modes, identity and stability. A mismatch leaves Git to write the committed file. Never waive a collision rejection. |
| Index and publication | [Private hints](../stat_cache.blood) and Git | Git serializes the index. Check the Git-written tree, original index and lock identity; stop on a conflict rather than replacing another writer's index. |
| Local-only files and hooks | [Includes](../include.blood) and Git | Copy only explicit ignored regular files without replacement. Hook failure returns nonzero and preserves the checkout. |

Use trusted local repositories and a single writer per worktree. Git
hooks, filters and include patterns are part of that trust boundary.
Do not share a writable checkout with untrusted processes. The private
staging checks are not a sandbox. A crash can interrupt publication:
inspect `git worktree list --porcelain`, the destination and its lock
before retrying. Never remove an unknown lock or recursively delete an
incomplete checkout without checking for user files. `KETSUEN_NATIVE=1`
routes a new `add` to Git without includes. To roll back, restore the
prior executable; there is no daemon, database or global Git setting.

## Upstream issue coverage

The [upstream tracker](https://github.com/dwisiswant0/git-coworktree/issues)
is a regression checklist, not a claim of identical implementation.

| Report | Ketsuen behavior and check |
| --- | --- |
| [Windows ReFS](https://github.com/dwisiswant0/git-coworktree/issues/1) | [Duplicate whole clusters](https://learn.microsoft.com/windows-server/storage/refs/block-cloning), copy any tail exactly and publish without requiring hard links. Native Windows x64 fixtures use new disposable 4 KiB and 64 KiB ReFS disks. Windows ARM64 CI covers NTFS, not ReFS. |
| [Next.js performance](https://github.com/dwisiswant0/git-coworktree/issues/2) | [Paired benchmark](benchmark.md#nextjs-on-apfs) at the reported HEAD and HEAD~200. Different targets and small files reduce the advantage. No guaranteed speedup. |
| [Source file opens](https://github.com/dwisiswant0/git-coworktree/issues/3) | Batch scans use descriptor-relative `fstatat` for source files. Verify file flags and xattrs on the open clone, including individually cloned files. |
| [Private umask](https://github.com/dwisiswant0/git-coworktree/issues/5) | `077` tests on Linux and macOS; compare Mac permissions to a Git checkout in the same process environment. |
| [Immutable file](https://github.com/dwisiswant0/git-coworktree/issues/6) | Reject flagged tracked clones. On failed private cleanup, clear only user immutable/append flags on eligible staged descriptors, never on the donor. The include fallback copies bytes rather than cloning the flags again. |
| [Directory xattr](https://github.com/dwisiswant0/git-coworktree/issues/7) | Recheck every cloned directory before admission. Only the system provenance attribute is allowed. Discard mismatched groups and descend using fresh directories. |
| [Read-only directory](https://github.com/dwisiswant0/git-coworktree/issues/8) | Match effective directory permissions after cloning. Retry rejected staging cleanup with owner access, never following symlinks. Exercise actual Git removal. |

These checks cannot guarantee behavior on every filesystem, under
arbitrary concurrent mutations, or after a power loss. Blood 0.0.28 is
pre-1.0 and its Windows toolchain is experimental. Neither the digest
implementation nor the native boundaries have an independent security
audit. These builds are not notarized or Authenticode-signed.

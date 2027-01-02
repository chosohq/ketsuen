# Verification

Run `bash scripts/check`. For the finite models alone:

```sh
blood pkg fetch
BLOOD_NO_VERDICT_CACHE=1 blood --frozen test --engine native -k 'proof:' --show-output
```

## Rule inventory

Each row maps to one variant in [rules_tests.blood](../rules_tests.blood).
`verify.spec` explores a separate graph per rule. The root offers every input
case as an action. A terminal state records the case ID and actual decision;
the invariant compares it with an independent table of accepted case IDs.
An exact `Proved` verdict, exhausted graph, expected state and edge counts,
positive and negative witnesses, and rejection of an inverted decision are
required for **each** rule. Test counts do not contribute to the numerator.

| ID | Production decision | Input space | States | Edges |
| --- | --- | --- | ---: | ---: |
| K01 | [Managed checkout](../add.blood) | All combinations of clone availability, include file, supported Git and redirected environment | 17 | 16 |
| K02 | [Staging plan](../seed.blood) | All combinations of ordinary file, eligible index pair and safe path | 9 | 8 |
| K03 | [Blob verification](../seed.blood) | Equal and different strings at 0, 39, 40, 64 and 65 bytes; only complete matching Git IDs qualify | 11 | 10 |
| K04 | [Include publication](../include.blood) | All combinations of ignored, selected, tracked, occupied and preview | 33 | 32 |
| K05 | [Relative names](../paths.blood) | 16 representative names including traversal, Git metadata, Windows separators and UTF-8 | 17 | 16 |
| K06 | [Argument routing](../options.blood) | 12 representative option vectors, including explicit checkout exclusions and unknown flags | 13 | 12 |
| K07 | [Standby handoff](../ready.blood) | All 16 combinations of matching commit, detached state, clean state and absent destination | 17 | 16 |
| K08 | [Stat hint](../stat_cache.blood) | All combinations of regular single-link file, matching identity, stable metadata and matching executable bit | 17 | 16 |
| K09 | [LF conversion](../blob.blood) | Plain and LF-attributed chunks, each empty, LF-only, CRLF or ending at a CR boundary | 9 | 8 |
| K10 | [Linux clone cost](../blob.blood) | Root and nested files at 0, 1, 4,095, 4,096 and 4,097 bytes | 11 | 10 |
| K11 | [APFS batching](../directories.blood) | Leaf and branching groups with 0, 3, 4, 128 and 129 files at a split limit of 128 | 11 | 10 |
| K12 | [Windows checkout parallelism](../add.blood) | Widths 0, 1, 2, 4, 8 and 64 with and without explicit configuration | 13 | 12 |
| K13 | [Verification runs](../blob.blood) | Each of 16 tickets for 123 files across three lanes, plus two exhausted tickets | 19 | 18 |
| K14 | [ARM64 checkout width](../add.blood) | Base widths 0, 2, 3, 4 and 8 with 0, 4,095, 4,096 and 14,811 index entries | 21 | 20 |
| K15 | [Checked SHA-1 admission](../blob.blood) | A rejected or available digest crossed with a matching or differing final byte | 5 | 4 |
| K16 | [Parallel block admission](../pkg/sha1dc/sha1dc_wide.blood) | All combinations of message length headroom, aligned chunk and state, equal lane size and prior rejection | 33 | 32 |
| K17 | [Provisional Unix plan](../seed.blood) | Equal and different Git entry lists crossed with equal and different LF lists | 5 | 4 |
| K18 | [Complete index](../stat_cache.blood) | Two object formats × a matching v2 entry or a changed version, count, mode, ID, flags, path, extension ID, length or checksum | 21 | 20 |
| K19 | [CPU target](../pkg/cpudispatch/x86.blood) | All bits enabled, then each of the 17 required x86 features missing individually | 19 | 18 |
| K20 | [Native return](../streams.blood) | Return codes 0, 1 and 2 crossed with trap codes 0, 1 and −1 | 10 | 9 |
| K21 | [Multiple stream workers](../streams.blood) | Linux or APFS, one or three CPUs, 15 or 16 files, descriptor limit 23 or 24 | 17 | 16 |
| K22 | [APFS worker cap](../pipeline.blood) | More than 18 tasks with one or three CPUs, 151 or 152 files, 227 or 228 descriptors, stock or consecutive backend | 17 | 16 |
| K23 | [Staging repair](../clone.blood) | File, directory, symlink or other crossed with 0, 1 or 2 links | 13 | 12 |
| K24 | [ReFS extent prefix](../clone.blood) | 4 and 64 KiB alignment at nine sizes including empty, partial, exact and 4 GiB boundaries | 19 | 18 |
| K25 | [APFS discard-only sibling](../seed.blood) | Same or different mode, stage, path and object ID for two regular SHA-1 entries | 17 | 16 |
| K26 | [Fork arguments](../fork.blood) | 18 vectors including branch, detached, `--`, missing and conflicting flags, unsafe and overlapping includes | 19 | 18 |
| K27 | [Fork index admission](../fork_index.blood) | Two object widths × ten entries covering regular and executable files, links, gitlinks, flags, stages and traversal | 21 | 20 |
| K28 | [Relative fork links](../fork_files.blood) | 12 lexical targets including sibling traversal within a selection, escape, absolute paths and Git metadata | 13 | 12 |
| K29 | [Fork verification candidates](../fork_stage.blood) | All combinations of regular file, regular index mode, single link and matching executable bit | 17 | 16 |
| K30 | [Repeated fork streams](../fork_cache.blood) | All combinations of zero saved ID or generation, changed donor generation or stream, zero copy generation and different copy stream | 65 | 64 |
| K31 | [Darwin stream records](../clone.blood) | One complete record and 14 perturbations of size, masks, device, inode, generation, clone ID, sharing flags and references | 16 | 15 |
| K32 | [Read-ahead descriptor](../fork_cache.blood) | All combinations of regular file, single link, matching device/inode and matching size | 17 | 16 |
| K33 | [Pre-clone stream records](../clone.blood) | Same records as K31; sharing and reference count may be absent before cloning, but not when admitting the copy | 16 | 15 |

The 33 graphs cover **578 states and 545 edges**. They prove the stated
decisions over these finite domains, not all possible strings, filesystems,
Git versions, interruptions or interactions with other processes. K03 assumes
Git supplies hexadecimal object IDs. The policy does not prove the digest
libraries, FFI boundary, or Git index format. K08 models admission after
content verification, never stat-only trust. K09 excludes CR even at the
end of a buffer; Git handles any such LF-attributed file. K11 models the
threshold for attempting a batch, not the recursive filesystem inspection.
K12 models whether Ketsuen supplies a worker count. Unit tests check the
cap and real Windows fixtures preserve a user-configured single worker.
K13 checks the expected start and exclusive end of each run. A separate
test checks that every file is covered exactly once for all 0–257 files
and 1–12 lanes. This tests the mapping, not thread interleavings.
K14 uses the source index entry count only as a scheduling hint; an explicit
worker setting or a failed config lookup leaves the override disabled.
K15 proves the acceptance decision, not the cryptography.
K16 applies separately to each lane. K17 gates publication, not the
start of speculative cloning. K18 exercises the comparison with a small
index, varying only the named fields. Stat differences are expected.
The only extension retained is Git's own `TREE` from `read-tree`.
Long names using the extended length sentinel, other versions, extra
extensions or an omitted checksum fall back to a hard reset.

## Runtime dispatch

The [build](../scripts/build) compiles the same verifier sources as
generic Blood and an x86-64-v3 static library. Only the generic executable
reads glibc's enabled feature words. A missing leaf or required feature
keeps the generic path. The optimized call receives eight borrowed byte
slices and temporary chaining words, never the live states. Only code 1
and a zero trap code commit the group. A refusal leaves all lengths and
states unchanged for individual rechecking.

K19 models single omissions. The package tests also clear every bit of
each register independently, use the minimum accepted mask, and omit each
leaf. K20 checks the return contract, not the implementation of the ABI.
K21 checks when a second worker is possible. K22 checks the additional
concurrency ceiling for consecutive streams. Tests check the exact caps.
K23 limits private staging repair to directories and single-link regular
files; it does not model path races. K24 checks the largest whole-cluster
prefix below 4 GiB for eligible sizes; native tests cover the tail bytes.
K25 is for the Apple consecutive backend only. A differing object ID can
preserve the shape of an otherwise eligible directory but never becomes
a verified sample, an index hint or a published file. The worker removes
that entry from private staging before returning. Git writes the target
content. The two-file fixture changes a sibling in the source commit and
again in the working tree, checks that only the unchanged file qualifies,
and compares the destination tree, source bytes and source index.
On glibc x64, `bash scripts/check` includes the [linked tests](../linux/host/dispatch_tests.blood)
with normal selection and with AVX2 disabled. The v3 library is built
even on older CPUs but must not execute there. The compiler's target
restriction and the [upstream request](https://github.com/anomalyco/blood/issues/8395)
are why this is a separate build rather than a per-function annotation.

## Blob verification

Like [git-coworktree 0.1.1](https://github.com/dwisiswant0/git-coworktree/blob/v0.1.1/verify.go#L54-L96),
Ketsuen rejects a clone when SHA-1 collision detection fires. The
[streaming implementation](../pkg/sha1dc/sha1dc.blood) and [check tables](../pkg/sha1dc/sha1dc_checks.blood)
are a Blood adaptation of the MIT-licensed
[Stevens–Shumow SHA1DC code shipped with Git](https://github.com/git-for-windows/git/tree/730154c22e58a84361cf27e1c3a7fdfaee756f69/sha1dc).
See [NOTICE](../NOTICE). No separately linked digest library or generator
is required. The check tables correspond to `ubc_check.c` (SHA-256
`7b0db83569ba82965dc0d16e51e9ad85167cdfdab343f9a02c2c475bfdd93956`).
The detector returns no digest on a collision. It never writes a substitute
object ID. Ordinary SHA-1 blobs retain Git's 20-byte IDs. SHA-256 uses
`std.crypto.Sha256` directly, with 32-byte IDs. Both include Git's
`blob <size>` and NUL header. Index trailers are checksums of local
metadata, not blob admission decisions.

The [eight-stream path](../streams.blood) uses a separate state, length and
buffer per descriptor. [Parallel checks](../pkg/sha1dc/sha1dc_masks.blood) use the same
published conditions, followed by the scalar confirmation for each flagged
lane. A failed group advances no state: each stream is checked individually
instead. Unequal tails, final padding and incomplete groups use the scalar
detector. Native tests put both Git fixtures in each lane, vary lengths and
compare independent streams with standard SHA-1. The block operation has
a zero-allocation and zero-buffer-copy budget.

### Apple Silicon

The [Apple build](../scripts/build-apple) stages Blood 0.0.28's standard
library and two small Blood adapters in a temporary
directory. It verifies the source archive before extraction, then uses
[Blood's documented `--std-store` build](https://github.com/anomalyco/blood/blob/v0.0.28/docs/compiler-workflow.md#measure).
The [block adapter](../apple/sha1_blocks.blood) calls the same `sha1_compress_hw` as `std.crypto.Sha1` with
five state words and a whole number of blocks. No application intrinsics,
external digest library, compiler change or installed SDK edits are needed.
The stock library and the independently fetched package remain usable.
The [I/O adapter](../apple/tasks_io.blood) runs the bounded directory
and file queue on Blood's blocking pool while the ordinary pool checks
large streams. Both finish before the private index receives stat hints.

The [consecutive verifier](../apple/sha1dc_backend.blood) screens a
512-byte group in parallel using the existing detector, not eight separate
digests. It advances the hardware digest in file order. For each block
requiring confirmation it saves the state immediately before the block
and passes the actual before/after pair to the existing scalar confirmation.
The second screen reads only schedule words 35–64; the full 80 words are
available for confirmation. If the hardware operation declines without
advancing, the checked scalar path resumes at the first unprocessed block.
Short groups, partial blocks and final padding use the checked scalar path.
Rejection is final; a plain digest can never override it.

`bash scripts/check` on Apple Silicon tests the stock workspace first, then
the release backend, requiring the hardware operation to succeed and to
match the portable state. [Apple tests](../apple/apple_tests.blood) place
both published fixtures into longer messages to exercise full groups.
The Mac job also checks the executable for ARM SHA instructions. The
clone-required fixture requires consecutive verification for SHA-1 but
not SHA-256.

[Detector tests](../pkg/sha1dc/sha1dc_tests.blood) cover every two-part split for
messages 0–260 bytes long, a million-byte stream and both
[Git regression fixtures](https://github.com/git-for-windows/git/blob/730154c22e58a84361cf27e1c3a7fdfaee756f69/t/t0013-sha1dc.sh):
`t/t0013/sha-mbles-1.bin` and the first 320 bytes of `t/t0013/shattered-1.pdf`.
The fixtures exercise the raw detector, not Git blobs with a different
header. These checks do not constitute an independent cryptographic audit.

## Native behavior

[The integration runner](../tools/main.blood) creates temporary SHA-1 and
SHA-256 repositories with isolated Git configuration. It runs the built CLI
as a child process, compares porcelain output and errors with Git, writes
through open descriptors to test isolation, and checks includes before a
relative `post-checkout` hook. It also exercises old revisions, CRLF
conversion, dirty files, Unicode paths, locks, dry-run, retry and refusal to
follow a symlink on Unix. A failing hook must leave the checkout intact.
The runner overwrites one of two equal blobs in place and verifies that
neither the other path nor the source changes. It checks the destination's index
tree against `HEAD`, runs `git fsck`, compares the source index byte for
byte, and requires the next status to see the same-size edit. It exercises
LF, CRLF and `ident` conversions, empty files and, on Unix, executable bits,
symlinks and newlines in names. The clone-required Unix runs must actually
install Git's stat cache in both object formats. A separate checkout also
checks the `KETSUEN_VERIFY_GIT=1` path. It checks that preparation
does not run `post-checkout` or include local files, `take` refuses a stale or dirty
standby or an occupied destination, and a successful move uses fresh
includes, runs the hook and consumes the standby once. K07 models the
admission decision, not Git's status reporting or atomicity of the move.

The [fork fixture](../tools/fork.blood) creates two branch worktrees and
one detached worktree from the same unfinished change. It compares both
binary diffs against Git, including staged then edited files, a rename,
staged and unstaged deletion and `git rm --cached`. It checks the original
index byte for byte, tests untracked and ignored selections separately
from `.worktreeinclude`, commits in one copy and rechecks the others.
Among 128 binary siblings it checks a same-size donor edit, a populated
stat entry for a clean copy and an immediate same-size edit in the fork.
CRLF worktree bytes must survive an LF index. An ignored `.env` beside
otherwise eligible files must stay out of an unselected directory batch.
With `core.checkStat=minimal`, set an edited file and its index to the
same fixed timestamp. Git must still see both the staged and unstaged
versions, even when the CRLF path requires a private diff comparison.
Clone-required Linux runs also check shared extents. Negative cases
include index locks, checkout filters, occupied branches and paths, nested repositories, tracked files
inside ignored directories, escaping links on Unix, intent-to-add,
skip-worktree and unmerged entries. The Apple SHA-1 fixture separately
requires actual stream reuse on the second fork, invalidation after a
same-size edit with restored mtime and after staging it, and safe fallback
on corrupt content or a dangling cache symlink. The runner confines the
cache to each temporary fixture. A second group stages eight large files
and changes one without changing its size or mtime. Only seven can use
the early read. The next fork must reuse those seven and the 135 clean
siblings, and Git must see a same-size edit in the copy. K26–K33 model argument, entry, link,
candidate and stream decisions, not APFS semantics or atomic publication.

The [Pulumi runner](../tools/pulumi.blood) separately checks every measured
checkout against an isolated reference: commit, index tree, clean tracked
status, 14,811 file paths, modes, individual file IDs, and all 1,255,510,318
bytes. Content comparisons, cleanup and the final source status run outside
the timed creation and first status. See [the protocol](benchmark.md).

On macOS the gate requires clone success and checks the exact number of
verified directory-clone members. The fixture has nested `deep` and `deep-a`
siblings (Git's slash sorts after the hyphen), a same-size dirty member,
a CRLF donor, and a mixed directory with private content and a symlink.
The directory check requires APFS's child count as well as the names and
kinds returned by the open directory descriptor. A second APFS fixture
checks 135 Unicode paths with repeated basenames across adjacent and
nested directories. Exactly 132 must be verified in directory clones,
and Git must restore the three same-size dirty entries.
The [metadata fixture](../tools/filesystems.blood) compares checkout modes
with Git and checks removal with immutable files, directory and file xattrs
and a read-only directory. [Staging tests](../clone_tests.blood) put these
conditions directly on private files after creation, without racing a timer.
Unix CI repeats the native tests and Git fixtures under `umask 077`.
Clone-required runs also exercise 274 entries spanning empty files, uneven
streams and buffers across 128 and 256 KiB. The checks compare contents and the index,
verify `ORIG_HEAD`, edit the result in place and retry with dirty LF files.
On macOS and Linux a staged donor change must not leak from a provisional plan.
On both x86-64 and ARM64 Linux, CI runs the clone-required fixtures
on loop-mounted XFS and Btrfs volumes and requires `filefrag` to report
shared extents. Linux x64 repeats both runs on the same executable with
`GLIBC_TUNABLES=glibc.cpu.hwcaps=-AVX2`, requiring generic selection on
SHA-1 and no SHA-1 dispatch on SHA-256. To run locally on an existing volume:

```sh
cd tools
KETSUEN_TEST_DIR=/absolute/path/on/xfs blood run -- --require-clone
```

Windows CI exercises the native executable and ordinary copies on x64 and
ARM64. The x64 job also builds the ARM64 CLI and fixture runner with the
Windows SDK. The Windows 11 ARM64 job checks the host architecture and both
PE machine fields before running the fixtures; the policy proofs run on
the compiler host, not on Windows ARM64. A successful NTFS run is **not**
evidence of block sharing on ReFS. On Windows Server x64 the
[ReFS job step](../scripts/check-refs.ps1) creates disposable, dynamically
allocated virtual disks with 4 KiB and 64 KiB clusters. It checks the new
disk's identity before initialization and detaches it in `finally`.
The `--refs` fixture requires successful block duplication, unaligned tail
data, ordinary Git handling of small files, no-overwrite includes, clean
status and write isolation in both object formats. Use `doctor --json`
on the actual destination and check the `clone` field. A probe confirms a
successful OS call and independent writes on one test file, not that every
file will qualify.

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
| K02 | [Seed eligibility](../seed.blood) | All combinations of ordinary file, matching index entry and safe path | 9 | 8 |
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

The thirteen graphs cover **197 states and 184 edges**. They prove the stated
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
On both x86-64 and ARM64 Linux,
CI runs a second pass on a reflink-enabled loop-mounted XFS volume and requires `filefrag` to report
shared extents. To run that pass locally on an existing volume:

```sh
cd tools
KETSUEN_TEST_DIR=/absolute/path/on/xfs blood run -- --require-clone
```

Windows CI exercises the native executable and ordinary copies on x64 and
ARM64. The x64 job also builds the ARM64 CLI and fixture runner with the
Windows SDK. The Windows 11 ARM64 job checks the host architecture and both
PE machine fields before running the fixtures; the policy proofs run on
the compiler host, not on Windows ARM64. A successful
NTFS run is **not** evidence of block sharing on ReFS. Use `doctor --json`
on the actual destination and check the `clone` field. A probe confirms a
successful OS call and independent writes on one test file, not that every
file will qualify.

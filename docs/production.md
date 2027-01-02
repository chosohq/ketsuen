# Production builds and operating limits

## Build

After [one-time Apple setup](#apple-signing-setup), use **Actions →
Production build → Run workflow** and select the **default branch**.
Other branches and tags are skipped. Review the exact commit before
approving the `production` deployment. Every production build requires
Developer ID signing and notarization of the Mac CLI. There is no
unsigned fallback. The workflow has read-only repository permissions;
it does not create tags, publish a GitHub Release or install anything.

The [manual workflow](../.github/workflows/production.yml) calls the
[same native matrix](../.github/workflows/check.yml) as pull requests.
It verifies toolchain hashes, checks and lints
Blood, proves the [policy models](verification.md), builds and exercises
the release executables. Windows ARM64 is built on Windows x64 and
tested on a native ARM64 runner. Normal **Check** runs validate an
unsigned distribution without using Apple credentials.

After all native checks pass, an isolated Mac job [signs](../scripts/sign-apple)
the tested executable in a temporary keychain with hardened runtime and
a secure timestamp. It submits a ZIP containing only that executable to
Apple, requires `Accepted` from `notarytool` within 30 minutes and runs
an online notarization check. The `.tar.gz` contains the same signed
bytes. The final job verifies its SHA-256 against the signing job, then
the [packager](../scripts/package) checks all five machine types and
bundled documents without recompiling. A missing secret, failed check or
notarization timeout stops the combined upload.

Download **ketsuen-production-VERSION-COMMIT** from the successful run,
not `macos-unsigned-signing-input` or `windows-arm64-test-input`. Those
are one-day job inputs, not releases. The combined artifact contains
three Unix `.tar.gz` files, two Windows `.zip` files, `BUILD.txt` and
`SHA256SUMS`. Retention is 30 days or the repository maximum if shorter.
Before installing:

1. Confirm the source commit, run and compiler in `BUILD.txt`. Compare
   the checksums to the **Validate distribution** job summary. A checksum
   packaged alongside a binary by itself does not establish authenticity.
2. From the unpacked distribution, run `sha256sum -c SHA256SUMS` on
   Linux or `shasum -a 256 -c SHA256SUMS` on macOS. On Windows compare
   `Get-FileHash -Algorithm SHA256 .\ketsuen-*.zip` to the summary.
3. Extract only the matching platform archive. On macOS, check the
   Developer ID Application authority, expected `TeamIdentifier`,
   `runtime` flag and `Timestamp`, then verify the notarization:

   ```sh
   codesign --display --verbose=4 ./git-ketsuen
   codesign --verify --strict --verbose=4 -R="notarized" --check-notarization ./git-ketsuen
   ```

   The ticket cannot be stapled to a bare CLI or `.tar.gz`. The online
   check and first launch on a new Mac may need access to Apple. Use
   [Apple's `codesign` check for other code](https://developer.apple.com/forums/thread/130560);
   `spctl --type execute` can reject bare tools even when notarized.
4. Keep the previous binary for rollback. Put `git-ketsuen` or
   `git-ketsuen.exe` on PATH and check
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

## Apple signing setup

1. In GitHub **Settings → Environments**, create `production`. Under
   **Deployment branches and tags**, select **Selected branches and tags**
   and add only the exact default **branch**, not a tag or wildcard. Update
   this rule if the default branch changes. Protect that branch, require
   review of workflow and script changes, and configure required deployment
   reviewers with self-review and administrator bypass disabled where
   supported. Never approve a deployment from unreviewed code.
2. On a trusted Mac, have the Apple Developer Program Account Holder
   [create a Developer ID Application certificate](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/)
   using a certificate signing request from Keychain Access. Install it
   on that Mac. Under **My Certificates**, export the identity **with
   its private key** as a password-protected `.p12`. Do not use Developer
   ID Installer, Apple Development or a cloud-only signing key.
3. In **App Store Connect → Users and Access → Integrations → App Store
   Connect API → Team Keys**, have an admin [generate a dedicated team
   key](https://developer.apple.com/documentation/appstoreconnectapi/creating-api-keys-for-app-store-connect-api)
   with the Developer role for the same team. Request API access first
   if needed. Record the Key ID and Issuer ID and download the `.p8`
   immediately; it is available only once. The team key is not limited
   to this CLI.
4. In the `production` environment, use **Add environment secret** for
   each value below. Use secrets even for IDs, not variables or repository
   secrets. On macOS, copy each file as single-line Base64 using
   `base64 -i path/to/file | pbcopy`. Base64 is not encryption. Keep both
   originals and the password private; never paste them into logs, issues
   or workflow inputs.

   | GitHub environment secret | Value |
   | --- | --- |
   | `APPLE_TEAM_ID` | Ten-character Team ID from Apple Developer membership details |
   | `APPLE_CERTIFICATE_P12_BASE64` | Base64 of the exported `.p12` containing one Developer ID Application identity |
   | `APPLE_CERTIFICATE_PASSWORD` | Password used to export the `.p12`, not Base64 |
   | `APPLE_NOTARY_KEY_BASE64` | Base64 of the entire `AuthKey_….p8` file |
   | `APPLE_NOTARY_KEY_ID` | App Store Connect team Key ID |
   | `APPLE_NOTARY_ISSUER_ID` | App Store Connect Issuer ID (UUID), not the Team ID |

Only the signing step receives these secrets. No Apple ID password,
provisioning profile or persistent runner keychain is needed. If Apple
rejects the submission, use the submission ID in the signing log with
`xcrun notarytool log` on a trusted Mac to investigate before retrying.

## Checkout design and failure boundaries

| Stage | Owner | If a prerequisite fails |
| --- | --- | --- |
| Argument routing, registration and worktree locks | Git, via [add](../add.blood) | Unsupported invocations pass through. A managed add validates the new root and common repository before checkout. |
| Clone eligibility and staging | [Inventory](../seed.blood), [APFS groups](../directories.blood), [OS bindings](../clone.blood) | No clone support means Git checkout. An unsuitable directory is split; an invalid private copy is discarded, not published. |
| Content and metadata | [Blob verifier](../blob.blood), [stream workers](../streams.blood) | Check actual staged bytes, modes, identity and stability. A mismatch leaves Git to write the committed file. Never waive a collision rejection. |
| Index and publication | [Private hints](../stat_cache.blood) and Git | Git serializes the index. Check the Git-written tree, original index and lock identity; stop on a conflict rather than replacing another writer's index. |
| Local-only files and hooks | [Includes](../include.blood) and Git | Copy only explicit ignored regular files without replacement. Hook failure returns nonzero and preserves the checkout. |
| [Fork unfinished work](../fork.blood) | Git writes the [private index](../fork_index.blood) from stage-0 object IDs and modes. Only [verified private copies](../fork_stage.blood) supply stat hints. Other files use [independent copying and comparison](../fork_files.blood). | Check staged changes with intent-to-add hidden, tracked state, source metadata and `HEAD` before registration. Install files and index without replacement. Never reset to `HEAD`. |

For larger compatible indexes on the same volume, `fork` checks each
eligible private file against **its own staged blob**, not `HEAD` or a
different file with the same staged ID. APFS can clone exact directory
groups. Linux uses reflinks or, without clone support, `copy_file_range`
when available. Changed files, links, selected extras and unsupported
conversions never inherit a clean hint. Git refreshes the private index
even when the calling application disables optional source index writes.
On Windows, Git supplies all stat information.

For repeated Apple Silicon SHA-1 forks, [the stream cache](../fork_cache.blood)
is a local optimization, not a prepared worktree. It applies to directory
batches with 128 to 1,000,000 eligible files across the snapshot. For
uncached files of at least 96 KiB, workers can start checking the donor
against the staged blob before the directory clone finishes. They open
without following links, bind the descriptor to the scanned identity and
length, and require unchanged metadata, generation and stream ID across
the read. The donor does not yet need a second reference at this step.
Only the **new clone** passing the full sharing checks below can use that
result. Otherwise read the staged clone directly. An unconfirmed early
read supplies neither a stat hint nor a reusable cache record. Save after
successful registration and verification, never into the source index.

For a prior run's result the ordered paths, staged IDs, LF policy, modes,
device, inode, sizes and nanosecond timestamps must match the snapshot
digest. For both early reads and prior runs,
Darwin `getattrlist` must report the same nonzero generation for the
**same donor** and the same nonzero clone ID on both files. Both must
report full sharing and at least two references. A generation of zero
(including a mapped file), missing fields or any mismatch forces ordinary
verification. `listxattr` and `getattrlist` forbid symlink traversal.
The staged file must still have independent identity, allowed flags,
permissions and attributes, and stable metadata. Neither a stat match
nor a clone ID alone certifies clean bytes. No work is deferred to a daemon.

Trust the local user's private cache as you would their Git index. Only
owner-only directories and owner-only single-link files are eligible.
The file is keyed by the hash of the worktree admin path and capped at
12,000,079 bytes. Its checksum detects corruption, not malicious writes
by the same user. A malformed or inaccessible cache is ignored, not
repaired in place. Missing cache support never prevents a fork.

Git may report a size change for CRLF working bytes that normalize to an
unchanged LF blob. If tracked status differs, require the raw working
diffs to agree, using a private copy of the original index for that
comparison. Otherwise stop before registration. Check the published
entries and tracked status against the verified private result.
Preserve each index's modification time when copying it: a newer timestamp
can stop Git from checking same-size edits made at the index timestamp.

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
| [Source file opens](https://github.com/dwisiswant0/git-coworktree/issues/3) | Batch scans use descriptor-relative `fstatat` for source files. Check clone flags and xattrs by descriptor or, for verified APFS stream reuse, with no-follow path queries and identity rechecks. |
| [Private umask](https://github.com/dwisiswant0/git-coworktree/issues/5) | `077` tests on Linux and macOS; compare Mac permissions to a Git checkout in the same process environment. |
| [Immutable file](https://github.com/dwisiswant0/git-coworktree/issues/6) | Reject flagged tracked clones. On failed private cleanup, clear only user immutable/append flags on eligible staged descriptors, never on the donor. The include fallback copies bytes rather than cloning the flags again. |
| [Directory xattr](https://github.com/dwisiswant0/git-coworktree/issues/7) | Recheck every cloned directory before admission. Only the system provenance attribute is allowed. Discard mismatched groups and descend using fresh directories. |
| [Read-only directory](https://github.com/dwisiswant0/git-coworktree/issues/8) | Match effective directory permissions after cloning. Retry rejected staging cleanup with owner access, never following symlinks. Exercise actual Git removal. |

These checks cannot guarantee behavior on every filesystem, under
arbitrary concurrent mutations, or after a power loss. Blood 0.0.28 is
pre-1.0 and its Windows toolchain is experimental. Neither the digest
implementation nor the native boundaries have an independent security
audit. Only the production Mac CLI is Developer ID signed and notarized.
Windows binaries are not Authenticode-signed; Linux binaries are unsigned.

# sha1dc

Streaming, checked SHA-1 for interoperability with existing Git object
IDs. This Blood 0.0.28 package has no host capabilities or runtime
dependencies. Set `REV` to the full Git commit you reviewed:

```sh
blood pkg add "github:chosohq/ketsuen@$REV" --path pkg/sha1dc
```

```blood
namespace demo

pub fn blob_id(data: [u8]) -> Option<[u8; 20]> {
    let state = sha1dc.CheckedSha1.new()
    sha1dc.dc_update(mut state, "blob ${data.len}\0")
    sha1dc.dc_update(mut state, data)
    sha1dc.dc_finish(move state)
}
```

`dc_update` takes borrowed chunks; `dc_finish` consumes the state.
`.None` means **reject**, not “retry with ordinary SHA-1”. The detector
is not an audit or a guarantee of security. Use SHA-256 where supported.

`fresh_streams()` creates eight independent states. `dc_wide(mut states,
parts)` accepts equal, whole 64-byte blocks on block-aligned states.
On `false`, no state advances: replay those same bytes with `dc_update`
per lane to isolate any rejection. Use the scalar API for tails and
finish each lane separately. No CPU probe is needed for this API.

`consecutive_blocks()` reports the single-stream backend compiled into
the package. It returns `false` with the stock SDK. The [Apple release
build](../../scripts/build-apple) stages a replacement backend using
Blood's own ARM SHA block compressor. `dc_update` and `dc_finish` keep
the same checked streaming contract. See [verification](../../docs/verification.md#apple-silicon).

`accelerated` is for a **trusted equivalent** implementation, not a
general hashing callback. It lends a temporary array of eight five-word
states after the same input checks. Only return `true` after checking
every block, every lane and the ABI trap code; it commits all states and
lengths together. [Ketsuen's adapter](../../linux/host/clone.blood) calls
the [same verifier](../../linux/fast/export.blood) compiled for v3.

Run `bash scripts/check` from the repository root. See the [test scope
and provenance](../../docs/verification.md#blob-verification), the
[SHA1DC MIT notice](../../NOTICE) and [project license](../../LICENSE).

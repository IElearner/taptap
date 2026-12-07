# Presentation decoder allocation and CPU pass

The staged decoder preserves MKP1, the original exact JSON/save codecs, every
field, numeric bit and UTF-8 value. The production Core/Assets are not edited by
the preparation tool. Review files are under
`.local-evidence/presentation-binary-fast-staging/Core` and `Tests`.

The default decoder preallocates each LuaTable from its already checked pair
count, reads little-endian Int64/double payloads through BitConverter on
little-endian platforms, shares immutable boxed booleans and inserts non-nil
pairs with one dictionary insertion. Duplicate keys remain errors, including
nil pairs. A duplicate value may be decoded before its duplicate key insertion
fails; all normal depth, byte and node bounds still apply.

Capacity allocation also reserves the unconsumed key/value nodes of ancestor
tables. A nested malformed count header cannot repeatedly allocate a large
capacity using the same remaining node budget. Canonical keys need at least six
wire bytes per pair (empty UTF-8 key plus nil value); this lower bound is checked
before allocating capacity. Valid MKP1 inputs retain the same limits.

Optional session pool:

```csharp
var strings = new PresentationBinaryStringPool();
var frame = PresentationBinaryCodec.DecodeTable(bytes, stringPool: strings);
```

Use one pool on the session's decoding thread and reuse it across presentation
frames/environment/auxiliary/UI. `Clear()` can be called on new-game/load/session
replacement. The default API does not pool. Default pool bounds are 8192 strings,
4 MiB retained UTF-8 bytes and 2048 bytes per eligible string; entries are not
added after either capacity is reached. Strings above the eligibility bound
still decode under the normal payload/string limits. No global intern table or
input buffer is retained. Copied byte arrays plus immutable decoded strings are
bounded by entry and byte limits; UTF-16 content is at most twice retained UTF-8
bytes, with entry/object overhead bounded by the entry count.

A sampled hash only selects a bucket. Every hit verifies all bytes against a
previous strictly validated UTF-8 byte sequence. A miss always uses the strict
UTF8Encoding decoder, even when the pool is full or a hash bucket collides. Each
bucket admits at most eight entries, bounding adversarial collision comparisons.
Unicode normalization and locale folding are not applied. NUL bytes and distinct
composed/decomposed strings remain distinct. Mutable caller buffers cannot alter
cached bytes.

Run the isolated pinned-Mono proof:

```sh
python3 Tools/delivery_presentation_binary_fast_check.py
```

The proof compiles the original decoder and staged decoder separately. It checks
19 original real/edge tables against original exact JSON and the original wire
bytes, plus the three existing bounds/type tests and three new pool/allocation
regressions. These include malformed UTF-8 deliberately colliding with a cached
sampled hash, modified input buffers, pool limits, nil/non-nil duplicate keys,
distinct Unicode keys and nested malicious capacity declarations.

The measured 689022-byte original 300-person projection in the recorded run had
median decode times of 5.24 ms original, 4.05 ms default staged and 3.69 ms with a
warm session pool. Allocations were 5.05 MB, 3.51 MB and 2.14 MB respectively.
This is a standalone CPU codec measurement, not Player FPS or complete
TownSession acceptance. Small environment/auxiliary frames may decode faster
without the pool; the caller can use the pool for the large main/UI frame and
keep small projections on the default path. Full measurements and source hashes
are in `Docs/validation/delivery-presentation-binary-fast.json`.

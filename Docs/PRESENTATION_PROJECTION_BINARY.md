# Environment and auxiliary MKP1 projections

The existing JSON entry points remain the default. The optional binary flag only
changes the encoding of the complete table returned by the original projection.
It does not change fields, update frequency, original module calls, geometry,
authority state, or presentation resource selection.

Configure each recorder after it is created:

```lua
local Encode = __mk_presentation_binary.Encode
__mk_graphics.Binary(Encode)
__mk_deposits.Binary(Encode)
```

The optional signatures are:

```lua
G.Instances(world, selection, binary)             -- flag 3
G.ConstructionFrame(world, time, distant, binary) -- flag 4
D.Frame(world, options, binary)                  -- flag 3
```

Omitted or false uses the existing `platform.Codec.Encode(table,1)`. True requires
the configured encoder and returns MKP1 bytes. A missing encoder fails explicitly.
`Binary(nil)` clears the encoder. The existing `Geometry()` and construction
geometry APIs continue returning their original MKG2 streams.

The Core caller can use its existing native length-aware `ExecuteBytes` ABI and
`PresentationBinaryCodec.DecodeTable`. Keep the existing JSON methods for public
callers and use the binary entry points internally when presentation binary is
enabled. Configure recorders after creation even when the binary encoder was
installed before the recorders.

For the combined post-bone auxiliary result, preserve the existing source call
order and all three outputs:

```lua
local actors = __mk_presentation.AnimationActors()
local state = __mk_presentation.State()
local water = __mk_graphics.WaterY(state.world)
local lines = __mk_lines.Frame(actors, input.lines, water)
local effects = __mk_effects.AfterBones(state, actors, input.effects, water)
local money = __mk_money.AfterBones(input.money)
local result = {lines=lines, effects=effects, moneyHouse=money}
if binary then return __mk_presentation_binary.Encode(result) end
return require('platform.Codec').Encode(result, 1)
```

Only the final encoding changes; the input payload, source evaluation and
post-bone ordering remain the existing caller's responsibility. No new native
export or plugin ABI is required.

Run the CPU proof after the native encoder check has created its isolated test
library and managed oracle:

```sh
python3 Tools/delivery_projection_binary_check.py
```

The proof uses the original formal opening, the original 300-person review save,
and the existing original AddCrossing bridge fixture. It compares every returned
environment, construction and deposit table against the original exact JSON,
then compares native C, fallback Lua and standalone C# MKP1 bytes. It separately
checks original deposit MKG2 bytes and exact authority/fixture snapshots. The
combined auxiliary table uses actual source outputs from the isolated bow/line,
source-effect, and legally triggered cashier checks. Those post-bone socket
contexts are controlled presentation fixtures, not live gameplay capture.

Evidence is written to `Docs/validation/delivery-projection-binary.json`; scratch
VM scripts and byte streams stay under ignored `.local-evidence`. No Unity or GPU
is used. CPU timing measurements concern codecs, not a Player FPS result.

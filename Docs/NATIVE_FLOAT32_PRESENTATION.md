# Native float32 conversion for presentation

The candidate replaces repeated Lua `string.pack('<f')` / `unpack` conversions
with one native Lua helper. It does not alter arithmetic expressions/order, the
frozen 311 rule modules, save formats or the exported native ABI.

Copy `Tools/delivery_float32_native.h` to the native wrapper include directory as
`mk_float32.h`, include it after Lua headers, and register after openlibs:

```c
#include "mk_float32.h"
/* In the existing successful-state branch: */
luaL_openlibs(state);
mk_install_presentation_binary(state);
mk_install_float32(state);
```

The helper uses `luaL_checknumber`, a `volatile float` conversion, and
`lua_pushnumber`. It neither allocates buffers nor changes the host rounding
mode. It retains the original conversion's overflow, subnormal, signed-zero and
nonfinite behavior. Presentation wire validation still rejects nonfinite values.

Generate the six reviewable Lua adapters without touching production files:

```sh
python3 Tools/delivery_float32_prepare.py
```

Outputs and source/staged SHA256 manifest are in
`.local-evidence/float32-staging/Tools` and its parent. These cover spatial math,
deposits, graphics, money house, pose transition and the production node SDK.
Each adapter chooses the native helper only when it is a function. The original
Lua expression remains the fallback. The spatial/deposit/graphics helpers retain
`v or 0` behavior; money/transition and color conversion retain strict numeric
arguments. Color multiplication, truncation, clamping and normalization retain
their original evaluation order.

`Tools/delivery_float32_check.py` builds a private dylib and verifies:

- 250000 raw random double patterns plus 24 edge inputs: original and native
  float32-to-double result bits are identical, including NaN/Inf and signed zero.
- 2000 original vector/quaternion trajectories: 940013 wire bytes identical.
- Original controller transition sequence: 17 outputs / 3561 bytes identical.
- Formal/300-person/bridge deposit cases: eight original Frame plus MKG2 outputs,
  18922565 bytes identical; original authority snapshots unchanged.
- Complete 300-person projection with production/room/near/far/mounted/night/
  meadow modules: 30 frames / 27141930 bytes identical, with authority unchanged.

The private test build fixes Lua's hash seed solely to compare independent VM
resource order. **Do not copy that compiler define into the production build.**
The runtime source is not modified by the check. Root owns actual native and
WebAssembly/IL2CPP deployment and testing.

The scalar microbenchmark measured 500000 conversions at 41.931 ms original and
5.584 ms native. The complete Frame median was 10.281 versus 9.879 ms in this CPU
run. A separate original warm Deposit count measured 67725 scalar conversions
per frame and an 8.162 ms median; this establishes where repeated conversion is
concentrated, but is not a measured native Deposit speedup or Player FPS claim.

Evidence: `Docs/validation/delivery-native-float32.json` and
`delivery-float32-roi.json`. No Unity/GPU was launched. The alternative world-TRS
cache remains an unproven quarantined candidate and is not part of deployment.

The adopted-source stage is idempotent: it validates the exact audited adapter
round trip, then preserves the source bytes. A duplicate or partial adapter is
rejected. `delivery_verify_prepared.py` also checks the canonical native header
and the three fast Core decoder sources against their tracked Tool drafts,
requires exactly one native float32 include/registration, and rejects the private
oracle seed override in production wrapper/header/build sources. This adds no
preparation step and does not inspect the vendor Lua seed implementation.

The small contract result is in
`Docs/validation/delivery-native-float32-contract.json`: six adopted modules
passed two unchanged stage runs; malformed adapters, stale header/Core sources,
duplicate registration and a leaked private test seed were rejected in temporary
copies. No native library, Unity or GPU was started for these contract checks.
The earlier performance report remains the recorded pre-promotion baseline;
these checks are not another performance measurement.

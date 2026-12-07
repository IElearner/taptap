# Presentation 二进制桥（MKP1）

此协议只替代内部渲染帧的 JSON transport。保存 ExactCodec、冻结 311 Lua 规则和公开 JSON API 不修改；Frame 的任何字段均不删减。值与键顺序由逐字段原 ExactCodec 对照验证。

## 接口与胶水

`Tools/delivery_presentation_binary.lua` 返回模块；`Encode(frame, limits?)` 返回 Lua binary string。模块名/安装 globals 由 root 的非冻结 glue 决定，不能通过 UTF8 string API 回传二进制。现 `NativeLuaState.ExecuteBytes` 已按原 ABI 的显式长度复制，NUL/非文本字节实际通过测试，无需修改 C plugin。

C# 当前正式实现为 `UnityProject/Assets/Game/Core/PresentationBinaryCodec.cs`、`LuaTable.cs` 和 `PresentationBinaryStringPool.cs`；对应可审查 Tool 稿为 `delivery_presentation_binary_fast.cs`、`delivery_presentation_binary_table.cs`、`delivery_presentation_binary_pool.cs`。`Tools/delivery_presentation_binary.cs` 与早期 staging 仅保留为原性能 baseline/oracle，不是恢复或覆盖正式 Core 的入口。优化、可选会话池与复跑说明见 `Docs/PRESENTATION_BINARY_DECODER.md`。正式 Core 可直接调用：

```csharp
LuaTable frame = PresentationBinaryCodec.DecodeTable(vm.ExecuteBytes(luaCall));
```

`Decode(byte[], PresentationBinaryLimits?)` 支持标量；`DecodeTable` 要求根表。另有同格式 `Encode(object, limits?)`，用于差分/往返验证。实际 decoder 仅依赖 Core 的 `LuaTable` 和基础系统库，不使用 Newtonsoft/JToken，也不依赖 Unity。

当前 `P.Frame`、内部 environment/aux 与 UI 已由 root 接入可选 binary return，公开 JSON 调用与保存通路继续保留；env/aux 细节见 `Docs/PRESENTATION_PROJECTION_BINARY.md`。旧 baseline 检查脚本只在隔离目录编译自己的 oracle，不覆盖共享 Core/Runtime/Assets。

## 精确格式

前 4 byte 为 ASCII `MKP1`，随后 uint32 little-endian 为 **payload 字节数**（不含 8-byte header）。payload 必须恰好消费到 EOF，拒绝短包、尾随、版本不符。

| tag | 数据 |
|---|---|
| 0 | nil |
| 1 | false |
| 2 | true |
| 3 | signed Int64，8-byte little-endian 原补码 |
| 4 | IEEE754 Double 原 64 bits，8-byte little-endian；拒绝 NaN/±Infinity |
| 5 | uint32LE UTF8 字节长度 + 原 UTF8 bytes；严格验证 UTF8 |
| 6 | uint32LE pair count + 逐 key/value 递归值 |

table key 只接受 canonical Int64/string，整数排在字符串前，整数按原 Int64 排序，字符串按原 Lua UTF8 字节顺序。Lua 自动将可整数化数值键变为整数；wire 不接受 double/bool/nil/table 键。负零与 float 1.0 作为 **值** 保留原 bits/type，不与 integer 0/1 混淆。`i123`/`f...` 仍是普通字符串。

nil 根合法；显式 nil table value 按 Lua assignment 语义删除键，但仍记入重复检测，不能用 nil 隐藏 duplicate。Encoder 略过 C# LuaTable 中 nil value，与原 ExactCodec 一致。共享子表按值展开，真正循环拒绝。

默认有界：整包最多 64MiB、递归深度 <100、总节点 4,194,304、单字符串 8MiB、每表 1,048,576 pair。reader 在长度/节点/剩余字节检查后才分配；不会按坏 count 创建巨大数组。Lua limit keys 为 `maxBytes/maxDepth/maxNodes/maxStringBytes/maxPairs`，C# 为 `PresentationBinaryLimits` 构造参数；仅允许收紧默认上限。

## 可复跑证据

```sh
python3 Tools/delivery_presentation_binary_check.py
```

前置是 42 步准备和 `delivery_animation_matrix_prepare.py`。该命令不启动 Unity/GPU：用真实已装 bundled Mono 编译不带 Unity/Newtonsoft 引用的 codec DLL；另用原 ExactSaveCodec + Newtonsoft 作为测试 oracle；真实 native Lua dylib 只做长度 ABI 验证。

测试覆盖 typed Int64/min/max、float/int区分、-0、最小 subnormal、UTF8/emoji/私用区排序、混合键、空表、nil、共享表/循环、坏 tag、非有限值、非法 UTF8/UTF16、EOF/长度/尾随、非法/重复键（含 nil）、深度/节点/字符串/表项/整包限额。全部原 300 人完整渲染帧和 5 个最大矩阵帧，经 Lua Encode→C# Decode 与原 ExactCodec 解码逐值对照，再 C# Encode 与 Lua 原 packet **逐 byte 相等**。

报告：`Docs/validation/delivery-presentation-binary.json`。独立 Mono/Lua 的时延只能证明这个桥的 CPU 节省；不能替代 Unity/IL2CPP/Player、正式游戏帧顺序或 FPS 实测。后续 root 统一接线运行回归，未接线前不标性能验收通过。

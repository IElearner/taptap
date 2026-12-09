# Unity 新版复查：8be055e

日期：2026-12-09（北京时间）。仓库 `IElearner/taptap`，分支 `codex/unity-migration`。

本次固定提交：`8be055e3a0f8ac44d9b1804c9a83bffbdb2e749a`。相对上一轮 `5814101` 新增一次提交 `Index town picking and restore mineral inspection`，涉及 11 个文件。本次逐项阅读差异、周边调用链与测试，并核对冻结源码；未运行 Unity Editor、Player、手机或 WebGL，未修改游戏代码与素材。

## 结论

这次有两项实质改进：点击拾取加入空间筛选与地形三角形分块；恢复矿物编号识别和四种矿物图标准备。代码方向合理，差异中未发现可确证的新严重回归。

R6 应从“仅复用缓冲、部分改善”更新为“已经加入空间加速，提交者记录桌面验证，独立运行复验待补”。资源缓存回收仍未改。WebGL 持久存档仍未验证。300 人场景有新的性能摘要，但其 p95 45.31 ms 仍未达到 33.3 ms 目标。

## 1. 拾取优化不是只改了缓冲

新增 [TownPickIndex:57](https://github.com/IElearner/taptap/blob/8be055e3a0f8ac44d9b1804c9a83bffbdb2e749a/UnityProject/Assets/Game/Runtime/TownPickIndex.cs#L57) 对地形、矿堆/桥梁和环境模型建立视图局部坐标下的包围盒层次树。射线只取命中的候选，再进行原有的精确三角形求交。

[CollectPickFilters:94](https://github.com/IElearner/taptap/blob/8be055e3a0f8ac44d9b1804c9a83bffbdb2e749a/UnityProject/Assets/Game/Runtime/TownInteraction.cs#L94) 使用各视图索引；静态建筑外观先做整体包围盒判断；室内、门、工件及其他动态分支仍按当前状态遍历，没有用静态包围盒错误替代活动部件的实际位置。

[地形分块:32](https://github.com/IElearner/taptap/blob/8be055e3a0f8ac44d9b1804c9a83bffbdb2e749a/UnityProject/Assets/Game/Runtime/TownTerrainView.cs#L32) 将命中的地形网格每 32 个三角形分成一块，整块不相交就跳过。缓存仅对该视图持有的不可变网格有效，网格替换/删除会移除对应块缓存。

本次核对的更新与保真点：

- 地形几何变化会使索引失效，重新收集有效网格。
- 环境/矿堆模型的新增、位置/旋转/缩放变化和移除会使所属索引失效。
- 局部包围盒变换使用绝对线性矩阵乘以原包围盒半径，包含旋转和非均匀缩放；查询射线也转换到同一局部空间。
- 候选恢复原层级遍历顺序后再求交，维持原 Unity 线性实现的同深度先后规则。
- 无标签的地形/环境仍参与最近遮挡，不是把遮挡物剔除后直接点穿。
- 内部与动态部件仍做实时求交；这次不是完整场景/所有三角形的统一 BVH，不应宣称所有点击开销已消失。

新增 [PickingPreservesMineralsOcclusionAndTiesAcrossViewUpdates:24](https://github.com/IElearner/taptap/blob/8be055e3a0f8ac44d9b1804c9a83bffbdb2e749a/UnityProject/Assets/Game/Tests/Editor/InteractionGeometryTests.cs#L24) 对实际 Hit 入口构造测试，覆盖地形替换/禁用、环境道具移动/移除、同深度遮挡、矿物路径和拒绝类似 `Deposit_17_scaffolding` 的非精确编号。该用例与本轮主要风险相符。

## 2. 矿物点击漏接得到补齐

原版 Scene 在命中节点向上查找精确的 `Deposit_ID` 祖先。Unity 记录器会把祖先压成 `/.../Deposit_17/...` 这样的节点名，先前只识别以 Deposit_ 开头的完整名字，无法可靠识别这些几何。

[DepositId:135](https://github.com/IElearner/taptap/blob/8be055e3a0f8ac44d9b1804c9a83bffbdb2e749a/UnityProject/Assets/Game/Runtime/TownInteraction.cs#L135) 现在提取精确的斜杠分段编号，交给既有原版 `ResourceInfo.Resolve` 和 `Interface.SelectResource`。仍由原规则检查资源是否存在、是否探索过、是否耗尽或已设矿场，没有绕过探索判断。

[prepare_ui_assets.py:23](https://github.com/IElearner/taptap/blob/8be055e3a0f8ac44d9b1804c9a83bffbdb2e749a/Tools/prepare_ui_assets.py#L23) 同时加入石料、煤、铁、金四种图标。这些图标由 ResourceInfo 动态引用，不能只遍历 game.Art 来准备。交付准备流程已经调用该脚本；全新克隆/重建必须重新执行它，单独更新 C# 而沿用旧生成目录不能保证四个图标已进入运行资源。

新增 [MineralInspectionHasAllOriginalIcons:17](https://github.com/IElearner/taptap/blob/8be055e3a0f8ac44d9b1804c9a83bffbdb2e749a/UnityProject/Assets/Game/Tests/Editor/InteractionGeometryTests.cs#L17) 会通过实际 OriginalUiAssets.Texture 加载四种图标，而不只是检查字符串表。

## 3. 新测试摘要与性能应怎样解读

本提交在 [town-interaction-coverage.json:44](https://github.com/IElearner/taptap/blob/8be055e3a0f8ac44d9b1804c9a83bffbdb2e749a/Docs/validation/town-interaction-coverage.json#L44) 增加 Mac ARM64 IL2CPP Player 验证摘要：

| 项目 | 提交者记录 |
| --- | --- |
| 场景 | 原 300 人档，118 建筑，5 个城镇视角与 8 个自然矿点附近 |
| 拾取对照 | 1181 / 1181 一致；242 建筑、132 单位、366 资源、441 无目标 |
| 候选数量中位数 | 1051 → 255，减少约 75.7% |
| 点击 p95 | 1.5843 → 1.4511 ms，减少约 8.4% |
| 点击最大值 | 5.8711 → 2.2339 ms，减少约 62.0% |
| Editor | 摘要记录 6 项通过 |
| 300 人 30 秒运行 | 平均 32.49 FPS；p95 45.31 ms；摘要记录 421 个原版 tick 匹配 |

上述属于提交者写入仓库的验证记录，不是本机重新测得。特别注意：

1. 拾取对照的参考实现是 5814101 线性版本，并在两种实现中同时修复矿物 ID 解码；它证明的目标是优化前后拾取一致，不是直接与旧引擎画面逐点比对。
2. 点击变快不等于每帧模拟计算同幅度变快。不能用候选减少 75.7% 声称游戏总体提速 75.7%。
3. 45.31 ms 仍高于 33.3 ms 目标；性能门槛尚未通过。
4. 本提交没有对应的新增测试 XML、1181 条原始对照结果、采样原始数据或 Player 构建哈希。现有已提交 XML 没有本轮新增用例。不能否定其本地已执行，但公开证据目前只到摘要，独立复核不足。

建议把此次测试 XML、原始拾取/性能结果和被测构建的代码版本或输入指纹一起保存，避免后续再次只剩口头或摘要结论。上轮两个异步加载用例也需要明确结果，不能用这次 Editor 6 项的笼统描述代替。

## 4. 目前仍需收尾的事项

| 项目 | 当前状态 |
| --- | --- |
| R1 近景工件加载 | 先前代码已修正；正式冷缓存 Player 证据仍需明确 |
| R2 异常恢复 | 先前代码已修正；新摘要称含 save recovery，需对应原始测试结果 |
| R3 在途等待及单请求超时 | 先前代码已修正；两个异步用例的运行结果仍需明确 |
| R4 取消触摸 | 先前代码已修正；新摘要称含取消用例；手机系统手势仍待测 |
| R5 缓存回收 | 本次未改，长期内存风险仍待量化和处理 |
| R6 拾取开销 | 已加入空间索引/地形分块，并记录桌面改善；补原始证据后可按桌面范围关闭 |
| V1 WebGL 存档持久化 | 本次未改，关闭页面后重开与 IndexedDB 落盘仍待实际构建验证 |
| V2 300 人性能 | 新摘要 p95 45.31 ms，仍未达 33.3 ms |

没有依据认定所有职业动作、平台与功能都已完成整体验收。本轮也没有改动画/美术资产，不应把点击优化描述为已经解决手腕、接触或穿模问题。

## 5. 完整性

311 份可读取的冻结 Lua 源码逐项 SHA256 核对，零差异。固定提交工作树保持干净，git diff --check 通过。这里只证明冻结输入与文本差异检查，不替代 Unity 编译、平台运行及画面验收。

上轮：[5814101 资源等待复查](https://raw.githubusercontent.com/IElearner/taptap/handoff-downloads/UNITY_CODE_RECHECK_5814101_20261209.md)。

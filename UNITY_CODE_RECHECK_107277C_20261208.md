# Unity 迁移代码复查：107277c

日期：2026-12-08（北京时间）。仓库：IElearner/taptap，分支 `codex/unity-migration`。

本次固定提交：`107277c6a141d1bb8855d0b96c7467f20cf58fb8`。对比上轮 `41e675a025d88688cc15c9f6e44b5a6be43bf12a`，新增两次提交、修改 12 个文件：

- `104cd6b`：Fix workpiece loading, town recovery and touch cancellation。
- `107277c`：Reuse mesh buffers during town picking。

本次复查了这 12 个文件的差异、周边调用链和新增测试。没有在本机重新运行 Unity Editor、Player、手机或 WebGL；下列“代码层已修正”不能替代实际测试通过。

## 上一轮问题的当前状态

| 编号 | 当前结论 | 还需要什么 |
| --- | --- | --- |
| R1 普通近景工件缺件 | 代码层已修正，新增针对性测试 | 冷缓存实际 Player：不选中建筑，近景工件可见 |
| R2 异常后读档仍冻结 | 代码层已修正，新增针对性测试 | 实际异常→有效读档→继续模拟/输入；失败读档不能掩盖原错误 |
| R3 在途资源导致读档空转 | 原先的无 yield/1024 次控制流已修正，新增异步用例 | 在真实异步加载下执行新 UnityTest，覆盖错误与取消清理 |
| R4 取消触摸误下令 | 代码层已修正，新增针对性测试 | Editor 注入用例及 iPhone 系统手势/切后台测试 |
| R5 资源缓存回收 | 尚未解决 | 资源生命周期/预算设计与长时间经营内存验证 |
| R6 点击拾取开销 | 部分改善 | 当前只复用缓冲；仍需候选加速与大城点击耗时测量 |
| V1 WebGL 存档持久化 | 尚未关闭 | 正式构建保存后关闭/重开、IndexedDB 落盘及失败恢复验证 |
| V2 300 人性能 | 尚未关闭 | 对当前候选重新做实际 Player 性能测量 |

## R1：加载与显示条件已统一

[TownSession.cs:253](https://github.com/IElearner/taptap/blob/107277c6a141d1bb8855d0b96c7467f20cf58fb8/UnityProject/Assets/Game/Runtime/TownSession.cs#L253) 现在对工件所属的完整建筑使用 `WantsDetail(id,row)` 判断资源需求；建筑 Apply 也使用同一函数，不再限定 `inspectedBuilding == id`。

`TownWorkpieces` 同时在工件种类变化时先隐藏/移除旧节点，避免下一种工件资源尚未完成时继续显示上一种。

新增 [NearbyUnselectedBakeryLoadsItsOwnWorkpiece](https://github.com/IElearner/taptap/blob/107277c6a141d1bb8855d0b96c7467f20cf58fb8/UnityProject/Assets/Game/Tests/Editor/PresentationRegressionTests.cs#L67)：使用原 300 人档，找到 dough，保持 selectedId 为空，镜头拉近检查详细建筑与工件，再拉远、进入检查视角。该用例与原问题的条件相符。

结论：原先加载条件不一致已消除。还需确认用例实际通过，并在正式异步冷缓存 Player 中复验。

## R2：成功恢复后清除错误，发生新错误时保留失败

[TownSession.LoadSnapshot](https://github.com/IElearner/taptap/blob/107277c6a141d1bb8855d0b96c7467f20cf58fb8/UnityProject/Assets/Game/Runtime/TownSession.cs#L430) 现在记录 failureRevision，在恢复期间出现新后台错误会拒绝当作成功。完成恢复、UI/相机恢复后才清除 Failure 并 MarkReady。

`OriginalTownInterface.LoadedCamera` 也会清除其独立 Failure 并重新 enabled。`loadingSnapshot` 防止同 Session 并发恢复，并在 finally 复位。

新增 [LoadingValidSlotRestoresTheSessionAfterAnUpdateFailure](https://github.com/IElearner/taptap/blob/107277c6a141d1bb8855d0b96c7467f20cf58fb8/UnityProject/Assets/Game/Tests/Editor/TownInteractionTests.cs#L71)：注入 Update 异常，先验证无效槽不会清掉错误，再读有效槽，检查 Failure、Ready、Paused、tick 推进和旧文件未改变。

结论：原先错误标志永不清除的路径已修正。应执行测试并补充实际 UI 入口下的异常恢复；本次代码审查不标记运行验收通过。

## R3：等待在途资源会让出帧，清理也已补上

[WaitForActorEntry](https://github.com/IElearner/taptap/blob/107277c6a141d1bb8855d0b96c7467f20cf58fb8/UnityProject/Assets/Game/Runtime/TownSession.cs#L178) 在没有新请求可启动时明确 `yield return null`，改以真实时间检查队列停滞，并监控加载期间的新错误。Initialize 与 LoadSnapshot 共用此路径。

配套变化：

- TownActorResources 在 finally 中移除 pending key。
- TownAssetStore 对完成的 ResourceRequest 在 finally 清理 pending。
- 一般 LoadRequested 在 finally 清理 requested。
- Session.Guard 与 Boot 的 StackEnumerator 在完成/异常时 Dispose 嵌套枚举器，使外层资源 finally 得到执行。

新增 [RestoreYieldsWhileARequiredCarrierModelIsAlreadyInFlight](https://github.com/IElearner/taptap/blob/107277c6a141d1bb8855d0b96c7467f20cf58fb8/UnityProject/Assets/Game/Tests/Editor/TownInteractionTests.cs#L98)：将搬运工必需模型保持在 C# pending 中，触发读档，要求至少让出两帧，再外部完成请求，最终恢复 Ready。这覆盖原报告的关键窗口。

结论：原先“全部请求已在途→不 yield→空转到 1024 报错”的路径已消除，需实际执行 UnityTest。当前 60 秒停滞检查位于两次加载之间，不是对永不返回的单个 ResourceRequest 的完整超时保证；若要这一层兜底，需要额外的可计时加载等待与测试。

## R4：Canceled 与 Ended 已分开

[TownInput.cs:64](https://github.com/IElearner/taptap/blob/107277c6a141d1bb8855d0b96c7467f20cf58fb8/UnityProject/Assets/Game/Runtime/TownInput.cs#L64) 提前处理 Canceled 并 continue。取消不再进入正常 select/endStroke 路径；CancelFinger 会使剩余手指不能形成误点击。

新增 cancelStroke 入口调用原 Normal.CancelStroke，保留选择工具但清理临时笔画。失焦、切后台、组件禁用时也清理手势。

新增 [CanceledTouchesDoNotPlaceBuildingsAndClearProvisionalStrokes](https://github.com/IElearner/taptap/blob/107277c6a141d1bb8855d0b96c7467f20cf58fb8/UnityProject/Assets/Game/Tests/Editor/TownInteractionTests.cs#L167)：覆盖单指取消、双指取消、正常 Ended 仍能建造、画路取消与失焦。

结论：原分支问题已修正。系统真实取消事件的交付顺序仍需手机验证。

## R5：缓存回收仍未补上

TownAssetStore 新增的是 pending 异常清理，并没有加入 loaded 模型/动画的释放、预算、LRU 或引用计数。TownDistantActorView 的 parts 缓存与 TownProductionObjectView 的 geometryCache 也没有本轮改动。

因此上一轮“整个 Session 累积曾访问资源”的风险仍成立；pending 清理不能代替资源回收。这是待测的长期内存风险，不是已证明必然 OOM。

## R6：拾取缓冲复用有改善，算法扫描仍存在

[TownInteraction.cs:47](https://github.com/IElearner/taptap/blob/107277c6a141d1bb8855d0b96c7467f20cf58fb8/UnityProject/Assets/Game/Runtime/TownInteraction.cs#L47) 改用复用的 MeshFilter/vertices/triangles List，矩阵变换也移出内层属性访问，避免每次通过 mesh.vertices、mesh.triangles 创建数组。这是实际改善。

但仍每次枚举 Session 全部 MeshFilter，再对包围盒命中的网格逐三角形求交；没有建筑/地块空间索引或三角形加速结构。因此不能把 R6 标成已全部解决。建议测量当前实现的 300 人场景点击 p95、分配量及三角形数，再决定是否需要进一步加速。

## 仍未关闭的验收

本轮没有改浏览器保存适配或提交新的 300 人性能结果。上一轮 V1（关闭页面后持久化）与 V2（当前候选性能）继续保持待验证。

旧报告中的性能数值属于当时记录的 checkpoint，不能原样当成 107277c 的实测结果。新增测试代码也不等于已经运行通过；需要本地提供当前 commit 的测试 XML/日志和实际 Player 结果。

## 本次核验边界

- 已逐项复查新增两次提交涉及的 12 个文件及相关旧调用。
- 311 份冻结 Lua 源码再次核对哈希，零差异。
- 没有修改游戏代码、素材、数值、存档或迁移工作分支。
- 本机未运行 Unity Editor/Player；未把提交者旧测试记录冒充本次复测。

建议本地 agent 下一步：执行并提供上述四项新增用例的结果；用正式异步 Player 复验工件与恢复；继续处理/量化 R5、R6，并完成 V1/V2。修复复查应按每项单独记账，不宣布“所有问题已解决”。

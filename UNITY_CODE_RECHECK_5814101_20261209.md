# Unity 新版复查：5814101

复查日期：2026-12-09。仓库 `IElearner/taptap`，分支 `codex/unity-migration`。

固定提交：`5814101f7aeaa1c3519a7ab992019b3d786f940d`。相对上次复查的 `107277c`，仅新增一次提交 `Bound individual town asset waits during restore`，涉及 3 个文件：1 个运行文件、2 个测试文件。

本次为代码复查。没有运行 Unity Editor、实际 Player、WebGL 或手机测试；没有修改游戏代码、动作、素材或迁移分支。

## 结论

这次补上了上轮提出的“单个 ResourceRequest 不返回时，外层停滞计时无法执行”的边界。代码修复方向正确，本次差异中没有发现可确证的新严重回归。资源回收、点击拾取算法、WebGL 存档持久化和当前版本 300 人性能没有在本提交中解决。

新增测试已经写入，但当前仓库的可读取测试 XML 不包含这些新增用例；因此保持“代码已修正、实际测试待验证”，不能报告整体验收通过。

## 1. 单个异步请求的超时现在能够执行

[TownAssetStore.cs:26](https://github.com/IElearner/taptap/blob/5814101f7aeaa1c3519a7ab992019b3d786f940d/UnityProject/Assets/Game/Runtime/TownAssetStore.cs#L26) 不再直接 `yield return request`，改为逐帧检查 `request.isDone`，并在每个等待者启动时设置 60 秒真实时间期限。

- 请求未完成：每帧让出执行权，期限到达时抛出 TimeoutException。
- 请求已完成：验证 asset 有效，再写入 loaded。
- 其他等待者已把资源放入 loaded：当前等待者直接结束，避免同路径重复 Add。
- 超时后：保留尚未完成的 pending ResourceRequest，下一次等待加入同一请求；Unity 本身不支持取消这个请求。
- 请求完成后：finally 移除对应 pending 项。

[上层 TownActorResources.Load:35](https://github.com/IElearner/taptap/blob/5814101f7aeaa1c3519a7ab992019b3d786f940d/UnityProject/Assets/Game/Runtime/TownActorResources.cs#L35) 仍只有在资源成功后才通知 Lua ready，finally 会清除其自身 pending key。[Session.Guard:63](https://github.com/IElearner/taptap/blob/5814101f7aeaa1c3519a7ab992019b3d786f940d/UnityProject/Assets/Game/Runtime/TownSession.cs#L63) 与 Boot 的嵌套枚举器处理会在异常时 Dispose，保证外层清理路径能够执行。

这是异步等待的兜底，不是主线程卡死的看门狗：Unity 主线程完全不再调度协程时，这段计时也无法执行。同步 Resources.Load 同样不受此期限保护。本次未把它当成解决全部卡顿的补丁。

## 2. 新增测试覆盖了什么

[TimedOutResourceCanBeJoinedAgainWithoutStartingAnotherLoad:18](https://github.com/IElearner/taptap/blob/5814101f7aeaa1c3519a7ab992019b3d786f940d/UnityProject/Assets/Game/Tests/Editor/ActorReadinessRecordingTests.cs#L18) 注入可控时间，先启动实际 ResourceRequest，然后推进计时触发超时。用例检查超时后请求仍被保留、重试加入同一对象，最终等待真实资源完成并清除 pending。

[RestoreYieldsWhileARequiredCarrierModelIsAlreadyInFlight:99](https://github.com/IElearner/taptap/blob/5814101f7aeaa1c3519a7ab992019b3d786f940d/UnityProject/Assets/Game/Tests/Editor/TownInteractionTests.cs#L99) 调整等待帧的判断：单个资源加载现在也会 yield null，测试不再把所有 null 都当成“等待被人为保持的搬运工请求”，而只统计队列仅剩该请求的帧。该调整与新加载行为相符。

上述测试有意义，但新增代码不等于运行通过。本提交没有更新测试结果或 Player 验证记录。当前 `Docs/validation/editor-evidence/latest-full-editor-tests.xml` 是 2026-12-07 的 80/80 结果，不包含本次新用例，也不包含上轮新增的工件、异常恢复、在途读档、取消触摸用例。文档所引的其他旧测试记录也不能替代当前提交的执行证据。

建议本地 agent 在当前提交上运行这两项异步用例，以及上轮四项回归；提供测试 XML 和实际异步 Player 的“加载失败→重试读档→继续运行”结果。当前资源级用例不等同于整条 UI 读档恢复链已经实测通过。

## 3. 各问题的最新状态

| 项目 | 代码复查状态 | 尚需验证或修复 |
| --- | --- | --- |
| R1 普通近景工件缺件 | 107277c 已修正，本次未改 | 冷缓存、不点击建筑的实际 Player 复验 |
| R2 异常后读档仍冻结 | 107277c 已修正，本次未改 | 当前提交测试及真实 UI 恢复链 |
| R3 在途资源导致读档空转 | 原忙循环已修正；本次补上单请求超时 | 执行两项异步用例，复验实际加载失败与重试 |
| R4 取消触摸误下令 | 107277c 已修正，本次未改 | 当前提交测试和手机系统取消手势 |
| R5 缓存回收 | 未解决 | loaded、远景模型 parts、几何缓存的生命周期/预算及长时间内存测量 |
| R6 点击拾取开销 | 仍为部分改善 | 已复用缓冲，但仍扫描 Session 的 MeshFilter，包围盒命中后逐三角形求交；需测量并决定空间加速方案 |
| V1 WebGL 存档持久化 | 未验证 | 正式 WebGL 构建保存、关闭页面重开、IndexedDB 与失败恢复 |
| V2 当前候选 300 人性能 | 未验证 | 当前提交的实际 Player 数据；旧 checkpoint 不能当成新版测量 |

R5 可见于 [TownAssetStore.loaded:12](https://github.com/IElearner/taptap/blob/5814101f7aeaa1c3519a7ab992019b3d786f940d/UnityProject/Assets/Game/Runtime/TownAssetStore.cs#L12) 与 [TownDistantActorView.parts:16](https://github.com/IElearner/taptap/blob/5814101f7aeaa1c3519a7ab992019b3d786f940d/UnityProject/Assets/Game/Runtime/TownDistantActorView.cs#L16)：这次 pending 清理不等于已加载资源回收。这里仍是长期经营内存风险，不是已证实必然 OOM。

R6 的扫描仍在 [TownInteraction.Hit:47](https://github.com/IElearner/taptap/blob/5814101f7aeaa1c3519a7ab992019b3d786f940d/UnityProject/Assets/Game/Runtime/TownInteraction.cs#L47)。本次没有改动该文件，没有新的点击耗时证据，不能标为完全关闭。

## 4. 完整性与审查范围

- GitHub compare 与本地 fetch 均确认 `107277c → 5814101` 为一次新增提交、3 个改动文件。
- 3 个差异文件、资源加载调用链、异常清理链及新增测试均已阅读。
- 311 份可读取的冻结 Lua 源码再次逐项核对 SHA256，零差异。该检查证明这些冻结输入未被改写，不等同于全部 Unity 资产/运行适配行为验收。
- 独立固定提交工作树保持干净；未运行 Unity，未改数值、姿势、动作或资源。

上一轮完整记录：[107277c 复查](https://raw.githubusercontent.com/IElearner/taptap/handoff-downloads/UNITY_CODE_RECHECK_107277C_20261208.md)。

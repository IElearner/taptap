# 商人与骑士·新生：Unity 迁移代码审查

审查日期：2026-12-08（北京时间）。仓库：IElearner/taptap，分支 `codex/unity-migration`。

**固定审查提交：`41e675a025d88688cc15c9f6e44b5a6be43bf12a`**（提交说明：Warm original carrier gait poses at town entry）。以下行号、判断和链接全部对应这个提交，不代表之后提交仍有同一问题。

范围：动画采样、原 Lua/Unity 交接、挂点和工位、资源加载、异常恢复、输入、存档、远景资源生命周期与性能。此次是源码/调用链审查；本机未安装本项目要求的 Unity Editor，**没有重新执行 Unity 测试、Mac Player 或手机/浏览器实测**。仓库内已有测试和性能记录标为“提交者证据”，不冒充本次复测。

## 结论与优先顺序

| 编号 | 级别 | 判断类型 | 需要处理的事项 |
| --- | --- | --- | --- |
| R1 | P1 | 代码可确认的条件不一致 | 普通近景建筑需要显示工件，但只有被选中建筑会请求工件资源 |
| R2 | P1 | 代码可确认的异常恢复缺口 | Session.Failure 写入后没有清除入口，成功读档也不能恢复 Update/输入 |
| R3 | P1 | 高置信、依赖异步时序的风险 | 读档需要的资源已在途时，准备循环可能没有 yield，空转到 1024 次报失败 |
| R4 | P2 | 代码可确认的输入分支问题 | TouchPhase.Canceled 与正常抬手共用选择/下令路径 |
| R5 | P2 | 已确认生命周期缺口；影响需测量 | Unity 资源/远景缓存只增长，没有复现原版的过期回收 |
| R6 | P2 | 已确认耗时路径；延迟需测量 | 每次选中对场景 MeshFilter 全扫描并逐三角形变换/求交 |
| V1 | 验证项 | 平台风险，尚未确认实际丢档 | WebGL 保存只见文件写入，未找到项目内 IndexedDB 同步与关闭重开验证 |
| V2 | 未关闭验收项 | 提交者性能证据 | 300 人场景显示桥接开销仍高，当前性能目标未通过 |

建议先修 R1、R2，并复现 R3；之后补 R4 和资源生命周期/点击压力测试。V1、V2 不应被写成已经证实的全部平台故障。

## R1：普通近景工件的加载条件与显示条件不同

证据：

- [TownSession.cs:221](https://github.com/IElearner/taptap/blob/41e675a025d88688cc15c9f6e44b5a6be43bf12a/UnityProject/Assets/Game/Runtime/TownSession.cs#L221)：`RequiredModels` 对 `workpieces` 使用 `inspectedBuilding == piece.building` 才请求 prop。
- [TownWorkpieces.cs:23](https://github.com/IElearner/taptap/blob/41e675a025d88688cc15c9f6e44b5a6be43bf12a/UnityProject/Assets/Game/Runtime/TownWorkpieces.cs#L23)：真正显示条件是 `view.Detailed`，与是否选中无关；第 28 行找不到已加载 prop 时直接跳过。
- [interface_adapter.lua:165](https://github.com/IElearner/taptap/blob/41e675a025d88688cc15c9f6e44b5a6be43bf12a/Tools/interface_adapter.lua#L165)：`closeExterior/near` 能使未选中建筑 `wantsDetail=true`。
- `TownSession.ApplyFrame` 后面的 workpiece graph 依赖 `Workpieces.Node(key)`。anchor 不存在时 `TownProductionObjectView.ApplyGraph` 提前返回，并不会替它补加载。

触发条件：靠近正在工作的建筑、不点击查看内部；其当前工件 prop 尚未被搬运/其他对象/此前查看所加载。

结果：建筑和人物可以正常显示/播放工作动作，但独立工件不出现；点进建筑后才可能因资源被请求而恢复。是否被其他路径碰巧预加载会掩盖此问题，因此同一城镇反复进入后未必稳定复现。

建议：把资源需求与实际 `wantsDetail`/可见工件条件统一，或让 Workpieces 对缺失的可见 prop 主动请求。不要为了触发加载强行把每栋建筑设置为“选中”。

回归：冷缓存；至少选择一种独立工件并非手持物的生产；镜头拉近但 selectedId 为空。断言资源请求包含该工件，实际 GameObject 存在且可见；再验证拉远与进出检查视角。

## R2：一次异常后，成功读档仍无法让 Session 继续

证据：

- [TownSession.cs:68](https://github.com/IElearner/taptap/blob/41e675a025d88688cc15c9f6e44b5a6be43bf12a/UnityProject/Assets/Game/Runtime/TownSession.cs#L68) 的 `Guard`、第 416 行的 `Update` 异常处理写入 `Failure`。
- [TownSession.cs:415](https://github.com/IElearner/taptap/blob/41e675a025d88688cc15c9f6e44b5a6be43bf12a/UnityProject/Assets/Game/Runtime/TownSession.cs#L415)：`Failure != null` 后，后续每帧直接返回。
- 第 382–408 行 `LoadSnapshot` 成功恢复状态、资源并 `FinishInitialize`，但没有清除 `Failure`。全文件未发现将该字段恢复为 null 的代码。
- `TownInput.cs:20` 同样在 Session.Failure 非空时直接停止处理。
- `TownBoot.Load` 使用同一个 Session 的 `Load(slot)`，不是总会销毁旧 Session 并新建，因此确实存在走到该恢复路径的入口。

触发：游戏中出现一次暂时性资源/显示异常；用户随后在同一局内加载一个有效存档。即使恢复流程成功，仍留下错误标志，表现可能是读档成功后所有人不动、场景输入失效。

建议：定义明确的失败/加载/运行状态，在成功完成恢复后清除旧的错误标志。不要一开始就无条件清除错误而掩盖新的加载失败。UI 的独立 Failure/disabled 状态也应一起核对。

回归：先在可控位置注入一次显示异常；确认旧存档文件保留；再通过正式局内入口加载合法存档，确认 tick 继续增长、人物移动、输入恢复、新错误仍可正常上报。

## R3：资源已在途时，读档循环可能空转失败

证据：

- [TownSession.cs:393](https://github.com/IElearner/taptap/blob/41e675a025d88688cc15c9f6e44b5a6be43bf12a/UnityProject/Assets/Game/Runtime/TownSession.cs#L393)：等待 EntryReady 的循环只有 `Begin(request)` 为 true 时才 yield Load；否则立刻重新 ReadFrame 并重试，超过 1024 次抛异常。
- [TownActorResources.cs:33](https://github.com/IElearner/taptap/blob/41e675a025d88688cc15c9f6e44b5a6be43bf12a/UnityProject/Assets/Game/Runtime/TownActorResources.cs#L33)：Begin 是 pending HashSet.Add。key 已在途时返回 false，只有 Complete 才移除。
- `actorResources` 在 CreateAuthority 创建；LoadSnapshot 复用它。日常 Advance 已经能启动后台 Load 协程。
- 原 Lua 侧的 `distant_actor_recording.Reset` 清 callbacks/源队列，新世界可以重新请求相同尚未完成的资源；C# 的 pending 不因读档同时清空。

可能触发：某近景动画/姿态资源尚未异步完成，此时加载同一视角或需要相同资源的存档；新准备帧所需请求全部已在 C# pending 内。

风险机制：这一轮没有新协程可 yield，主线程连续 ReadFrame；原本下一帧可完成的 ResourceRequest 没有得到运行机会，就先遇到“资源未稳定”的计数错误。它是条件明确的异步风险，**本次没有用 Unity 实机复现其发生概率**。

建议：无新请求但仍有在途工作时，明确等待下一帧或完成信号；超时按真实经过时间定义。区分当前加载代次的请求，异常时在 finally 清理 pending。不能简单地在仍有真实上传/加载时清空 pending 再启动重复请求。

回归：使用可延迟完成的实际/可控资源加载器，在原请求等待期间触发 LoadSnapshot；验证持续至少两帧等待、不会空转报 1024，并在资源完成后进入游戏。现有多项 InitializeSynchronously 测试绕过这个调度窗口，不能覆盖本问题。

## R4：取消触摸被当成点击/下令

证据：

- [TownInput.cs:76](https://github.com/IElearner/taptap/blob/41e675a025d88688cc15c9f6e44b5a6be43bf12a/UnityProject/Assets/Game/Runtime/TownInput.cs#L76)：Ended 和 Canceled 都加入同一个 ended 列表，没有保留取消标记。
- 第 93–98 行对这两种情况一律调用 endStroke 或 select；距离小于 10 且未 pinch 时可走 select。
- `Tools/interface_adapter.lua:78–86` 在 placement 状态把 select 交给 Normal.Place；冻结 `NormalPlay.lua:197–219` 的 Place 会提交建房、田地或军令。

触发：手指按在有效放置/下令位置，系统随后发送 TouchPhase.Canceled（例如系统接管手势、触摸被打断）。这不是玩家确认，却能走正常确认路径。

建议：Canceled 仅执行取消/清理，不发 select/军令；道路是否保留预览按现有取消语义处理。应用失焦时同步清理手势状态。

回归：分别测试 Began→Ended、Began→Canceled、双指后单指取消；确认取消不会提交建房/行军或残留画路状态。实际 iPhone 手势接管还需真机测试。

## R5：缓存缺乏与原版对应的回收

证据：

- [TownAssetStore.cs:11](https://github.com/IElearner/taptap/blob/41e675a025d88688cc15c9f6e44b5a6be43bf12a/UnityProject/Assets/Game/Runtime/TownAssetStore.cs#L11)：loaded 字典只见 Add/Get；没有 Release/Evict/Clear 或配额/引用计数。
- `TownDistantActorView.cs:16–48` 的 parts/materials 会随首次遇到的远景模型积累；材料仅在整组件销毁时清理，parts 中模型和主 store 的 prefab 保留整个 Session。
- 原冻结 `scheme1/DistantActors.lua:95–101` 对超过 8 秒未使用的批组有限量清理，并 ReleaseResource(Model)。Lua 侧记录器可模拟它，但没有看到把此释放通知交给 Unity store 的路径。
- `TownProductionObjectView.geometryCache` 也仅有按名字覆盖/增加，移除 binding 时未相应回收缓存项；是否显著增长取决于运行时节点编号复用情况，需单独观察。

影响：长时间经营、浏览全地图和多个生产阶段后，曾经看过的模型/姿态仍可能全部留在内存。并非已证明“必然 OOM”，但不能把销毁实例等同于已释放原资源；手机更需测量峰值与稳定上界。

建议：建立不会释放在途/正在显示资源的引用计数或 LRU/预算回收；把 Lua 的生命周期通知与 Unity 持有关系一并设计。避免每帧强行 Resources.UnloadUnusedAssets。

回归：冷启动记录基线，连续遍历区域/缩放/全职业工作 20–30 分钟，再静止和离开区域；记录 loaded/model/geometry 项数、原生/GPU/托管内存。应有明确稳定上界或可解释的热缓存预算。

## R6：点击拾取是全场景逐三角形扫描

证据：[TownInteraction.cs:42](https://github.com/IElearner/taptap/blob/41e675a025d88688cc15c9f6e44b5a6be43bf12a/UnityProject/Assets/Game/Runtime/TownInteraction.cs#L42) 每次 Hit 获取 Session 下 MeshFilter，并为命中的模型读取 mesh.vertices/triangles；第 48–58 行逐三角形执行三次 TransformPoint 和求交。只有单 mesh 包围盒筛选，没有建筑/区域空间索引。

这会随整城模型数增加而增加扫描和数组复制成本。它发生在点击/选择路径，不应据此断言静止 FPS 必然很低；但可能解释点选时的瞬间卡顿，需单独测量。

建议：先用空间索引/建筑包围盒获得少量候选，再沿原版遮挡语义精确求交；缓存静态 mesh 数据。可以使用合适的碰撞/射线加速结构，但不得放弃墙体、屋顶等遮挡规则。

回归：300 人/118 建筑和后续更大城镇，覆盖建筑、资源、人物和空地选择。记录每次候选数、三角形数、分配量和主线程耗时，并测试移动人物的可选择范围与遮挡。

## V1：浏览器存档的持久化尚需专项验证

`GenerationSaveStore.cs:22–29` 执行临时文件、Flush(true)、验证与 Replace/Move，`TownSession.cs:354` 默认使用 persistentDataPath 下的 DiskSaveFiles。项目源码中未找到 syncfs、autoSyncPersistentDataPath 或明确的 WebGL IndexedDB 保存完成适配。

这能支持 Mac 文件系统上的双代写入设计，但仅在同一浏览器运行中 Read 回来，不能证明关闭网页后数据已持久化。Unity/生成模板是否补充自动同步要检查最终 WebGL 产物，所以本项是**未确认的平台风险**，不是已复现的丢档故障。

回归：正式 WebGL 构建保存后，等待明确完成、关闭页面/结束浏览器进程再打开；验证最新代与损坏回退。还应覆盖异常中断、存储配额与同步失败。TapTap/微信各自文件系统另测。

## V2：现有 300 人性能证据没有关闭验收

提交者记录 `Docs/validation/mac-300-frame-costs.json` 的 20 秒 active 测量，118 建筑/300 人/默认 1×：显示投影 Lua frame+binary encode 平均约 11.58 ms，C# 解码约 3.46 ms，模拟平均约 4.45 ms。暂停模拟时显示投影+编码仍约 12.48 ms，解码约 3.67 ms。这些是该记录对应旧 checkpoint 的数据，不是本次复测或最新提交的精确性能。

`Docs/acceptance-state.json` 记录后续活动复验 p95=45.71 ms、目标 p95=33.3 ms 未通过；整体 wholeMigrationAccepted=false。此项应继续以候选提交重新测量，而非从 99 个 EditMode 测试通过推断画面流畅。

可优先核对的开销路径：TownSession 每显示帧 ReadFrame 生成/编码/跨 VM 传输/解码、辅助几何与 UI thoughts；以及碰巧同帧发生的模拟。性能改造需保留逐帧插值、动作接触和权威结果，不能通过少算居民/停止敌方模拟来达标。

## 已核对且不应误判为故障的部分

1. 新 checkout 中可直接读取的 **311 个冻结 Lua 文件全部匹配 Docs/runtime-freeze.json**，零哈希差异。冻结表其余 77 个资源位于重建输入体系，不因这个代码 checkout 没有直接展开它们就认定素材丢失。本次没有拉取全部大文件或运行其完整重建。
2. 动画不是只导了 walk：Tools/presentation_adapter.lua 实际复用原 choose/phaseTime/stairPose/bodyPose；OriginalPoseTransition 从绑定姿态开始按序采样；UrhoPoseSampler 的 UANI wxyz→Unity xyzw 写法存在且正确。不能笼统声称本次又漏了全部摆腿/手臂层。
3. TownRigView 在采样骨骼之后应用 TownAttachments；挂点公式保留 correction、grip 和 scale。是否所有具体 clip/道具/家具都对齐仍需原版同相位视觉回归，源码存在公式不能替代全局内验收。
4. 此前对搬运工原模型/原 walk.ani 的核对已经证明：交接采用片段本身双掌偏朝前。不能把这个原片段问题一律算成 Unity 新增错误，也不能未经授权重做动作掩盖其他转换问题。
5. 多个生产/环境/门/存档适配和专项测试已经存在。当前结论针对列明的遗漏与风险，不等于所有迁移工作都无效。

## 建议交给本地 agent 的处理要求

按 R1→R2→R3 的顺序独立处理，每项先补一个能触发条件的回归场景，再提交实际修复。R4 加取消手势用例；R5/R6 与 V2 用当前候选做实际 Player 测量。V1 保留为平台专项验收。

每项回复：是否复现、实际根因、修改文件/提交、修前失败证据与修后通过证据。若认为某项被现有其他路径覆盖，给出具体路径和冷缓存/异常/异步条件下的验证，不仅回复“已有测试通过”。

本轮交付为审查报告，未修改游戏代码、资产、数值、工作分支或运行存档，也未进行 Maker/商店发布。

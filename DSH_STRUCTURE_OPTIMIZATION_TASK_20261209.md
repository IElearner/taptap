# 商人与骑士·新生：现有结构性能优化任务书（交给 dsh）

日期：2026-12-09（北京时间）｜范围：纯代码性能优化与必要的局部分层整理。

## 1. 接手后直接执行的任务

在现有 Unity 工程上减少重复状态构建、跨语言传输、场景应用和内存分配。保持动作、美术、玩法、动态细节与操作结果一致；本轮不把全部 Lua 改写成 C#。

项目位于用户本机“游戏开发/商人与骑士·新生”目录下；先定位实际仓库，不假定更深层绝对路径。仓库 https://github.com/IElearner/taptap ，工作分支 codex/unity-migration。本任务编写时核对的提交是：
`8be055e3a0f8ac44d9b1804c9a83bffbdb2e749a`。

先读本地 AGENTS.md、Docs/MIGRATION_HANDOFF.md，核对分支、工作区改动和最新提交。后续若有新修复，先保留、辨认后再工作；不得 reset、覆盖别人未提交的内容或退回本任务的旧提交。建立自己的优化分支或隔离工作树，阶段性本地提交，推送/合并/发布遵循用户最新授权。本任务不授权商店发布。

用户只需提供必要的机器/账号权限，不必重新解释本文件已写明的要求。不要安装无关软件、重做素材、恢复旧 Maker 构建/归档任务。

## 2. 不可改变的边界

- 原模型、纹理、骨骼、蒙皮、动画文件、动作曲线、时长、幅度、握持修正和挂点不变。
- 不改动画选择、过渡、步幅/距离相位、工作接触、取放工具、吃饭、休息、骑乘和近远景接管规则。
- 不改生产配方/速度、库存、资源预约、饥饿恢复/消耗、施工、寻路结果、招募、战斗、难度、胜负或开局。
- 默认 1×=原先2×，当前2×=原先4×；不更改模拟步长，不用减慢游戏换FPS。
- 全部单位继续正常模拟。不能减少人数、暂停敌方/物流、冻结不可见单位、删环境特效或降低画质来提交“优化成绩”。
- 不修改冻结原始 Lua、原始素材和已采用索引；现有运行兼容修复也必须保留。优化适配器/C#时保持同输入同结果。
- 不更改现有存档格式和旧档兼容性；表现缓存不进入权威存档。
- 不顺手修动作或玩法瑕疵。发现基线本来存在的问题，记录证据，本轮不以重新摆姿势等方式掩盖。
- 本轮不引入全量 C# 规则重写、全项目 ECS/Burst 改造或跨线程运行 Lua/Unity 对象。需要这些方向时只记录建议。

## 3. 当前分层：已有骨架，但桥接层需要控制复杂度

| 层 | 当前位置与职责 | 必须守住的边界 |
| --- | --- | --- |
| 规则与原生流程 | 冻结 scripts/sim；scheme1/NativeSession、NativeFlow、NativeInterior 等 | 权威数据与命令结果不依赖Unity画面 |
| 画面状态计算 | Tools/presentation_adapter.lua、room_recording.lua、production_object_recording.lua；调用原版表现函数 | 保留动作/工位时序；只减少重复描述和导出 |
| 跨语言与数据格式 | Core/LuaAuthority.cs、NativeLuaState.cs、PresentationBinaryCodec.cs、LuaTable.cs | 明确协议、生命周期、错误语义；不把缓存写入规则 |
| Unity场景表现 | Runtime/TownRoomView、TownProductionObjectView、TownDistantActorView 等 | 各视图拥有各自对象/缓存；只消费状态 |
| 会话编排 | Runtime/TownSession.cs | 负责初始化、推进、恢复与调用顺序，不继续塞入所有缓存算法 |
| UI/输入/存档 | OriginalTownInterface、TownInput、LuaFrontend、GenerationSaveStore 等 | UI通过命令改游戏，保留取消、保存确认和错误恢复 |
| 导入/制作/验证 | Editor、Tools、ArtSource、Docs/validation | 生成物与生成入口可追踪，不只手改生成结果 |

已存在的硬边界：Game.Core.asmdef 设置 noEngineReferences=true；Runtime引用Core，Editor与测试另有程序集。
注意：当前“Core”主要是Lua桥接、编解码、时钟和存档设施，并不表示规则已经全部迁成C#。

主要维护风险是：TownSession集中编排较多；LuaAuthority同时暴露规则和多种表现接口；大量Dictionary/object与字符串字段使契约主要在运行期检查；Tools里存在生成C#/Lua资源的入口。不要以更多临时标志、全局缓存或新增v2/v3平行实现扩大这些风险。

本轮分层要求：

1. 各缓存留在拥有数据的模块；公共协议定义集中，禁止同一缓存由Lua、Session、UI分别维护不一致的副本。
2. 必要时从Session提取小的资源等待、表现帧或房间同步职责；不为了目录“漂亮”全面搬家或制造大量只有转发功能的接口。
3. 新增传输边界使用有文档的字段/更新类型；可在边界引入小型C#结构，不要求一次替换全部LuaTable。
4. 新增缓存写明拥有者、键、失效条件、删除条件、内存上限或可解释的大小边界。
5. 查明实际维护源。若文件由Tools生成，同时修改生成器/模板，并验证重新生成不会覆盖修复。
6. 保留现有“Unity采样最终骨骼/挂点→Lua计算绳索/特效”等表现反馈；不能把它误删，也不能让它回写权威物资或饥饿。
7. 不按v1/v2文件名批量删除。这里只优化有效运行链路，不扩大为历史素材清理项目。

## 4. 已知耗时及目标的正确理解

当前提交的Mac桌面测试摘要：300人、118建筑、1280×720、30秒，平均32.49 FPS、p95帧耗时45.31ms。它是提交者记录，不是本文件作者独立复测结果。
Docs/validation/mac-300-frame-costs.json 中较早细分记录：

- 最初Lua画面状态整理+编码约11.58ms/帧，C#解码约3.46ms/帧。
- 过滤不显示的房间后，后续记录约10.29ms与2.32ms。
- 更早完整测次中，权威模拟摊到所有帧约4.45ms，场景Apply约3.19ms，CPU绘制提交约3.73ms。
不同版本/测次不能混成同一次实测；嵌套计时不能重复相加；CPU绘制提交不是GPU时间。

30FPS对应33.3ms，60FPS对应16.7ms；这是工程参考预算，不是用户设定的额外强制门槛。目标是先证明实际净收益，60FPS作为挑战方向，不能承诺或伪造达成。
10.29ms包含必须保留的状态/姿态计算，不是全部可删除的编码开销。只迁规则也不能自动消除Lua表现层的逐帧传输。

## 5. 优先实施顺序

### P0：一次建立可复用基线

保存当前候选提交、生成输入指纹、300人测试档SHA、机器/构建/画质与镜头设置。优先复用现有测试、录像和合法存档，不重新从零经营到300人、不重打征服、不重新全职业逐帧人工验收。

将以下耗时分别记录：模拟、画面状态计算、编码、解码、房间图导出/应用、远景批次准备、UI、内存分配/GC。能低成本拆开的计时再拆，不能为了分析先造大型框架。

### P1：提前过滤不显示的导出，保留必要状态计算

Tools/presentation_adapter.lua 当前先 rooms.Frame，再在onlyVisibleRooms分支删除visible=false行；room_recording.R.Frame仍先ExportGraph全部房间。优先让无需发送的房间少做导出/编码。
不能跳过BeforeActors/AfterActors中工具所有权、工位、门、近远景接管等必要逻辑；“不在屏幕上”不等于“状态不存在”。
重新进入视野、拉近、切剖面、点击内部、读档或新建视图时，必须恢复完整当前状态，不显示旧盘子或旧饲料。

### P2：复用容器，减少无效应用

TownDistantActorView.Apply/PrepareForCamera会新建列表、数组、批次和LOD选择容器，可复用容量；数量下降时清理尾部引用，不留下幽灵人物或材质。
TownProductionObjectView.ApplyGraph逐节点设置父子关系/变换/显隐，逐部件拼材质身份并更新参数。对确实不变的字段跳过重复处理，保持实际变更仍生效。
不要复用仍被前一帧、异步加载、渲染或测试持有的可变缓冲。禁止未经说明的全局对象池。

### P3：仅在有收益证据时，做局部版本/增量同步

模型/材质描述、节点层级可按版本建立一次，动态变换和状态继续刷新。优先局部房间/节点方案，不要求一开始把整帧协议全部重写。
已有实验表明“每帧把所有房间序列化后逐字节比较”反而多花约1ms；不能把这种做法当成优化，也不能把少传字节直接当成CPU提速。

若引入增量协议，必须先实现下列契约：

- 明确区分新增、更新、删除、无变化；未出现在增量包里不等于删除。
- TownProductionObjectView.BeginFrame/EndFrame当前按本帧live集合删除旧binding；跳过不变房间时必须保留它们的存活状态，不能因少传而被EndFrame清掉。
- 新会话、读档、视图替换、食客/工件替换、资源卸载重载需要epoch/版本失效及完整快照恢复。稳定ID不能跨世界误用。
- 显隐、父子关系、模型、材质参数、灯光、部件数量、实例/几何版本及移除都属于可变状态，不能只观察位置。
- SDK节点/材质有直接赋值、嵌套表变化，不全走setter；只挂setter或比较table引用会漏变更。无需修改冻结原版，通过适配层或可证明便宜的局部状态比较覆盖实际写入。
- CustomGeometry/SDK.Geometry是有消费语义的共享增量；每帧按原顺序读取一次，将同一结果交给现有消费者。新缓存不能先读走导致Rooms、ProductionObjects、Money/Night缺几何。
- 保留完整状态回退路径用于恢复/诊断，但正式热路径不同时构建全量和增量两套数据。
- 协议内部可改变表示，但重建出的值、显隐、生命周期及更新时序必须等价；不改变存档协议。

### P4：UI局部更新及缓存生命周期

OriginalTownInterface.UpdateThoughts每帧投影人物并走Lua/UI状态更新。可分离气泡位置、内容和普通面板的变化，避免仅气泡移动就重做不相关内容；保留优先级、遮挡/重叠处理、数量上限、模态抑制、安全区和输入命中。
布局、字体测量或界面尺寸变化时正常失效，不缓存错误点击区域。
新缓存必须可在世界/界面销毁或切换时清理；不得用无界缓存换短跑分。全局资源回收的大改可另列，先控制本轮新增缓存。

## 6. 必须保留的动态细节与对应入口

| 内容 | 当前有效入口/机制 | 优化后的要求 |
| --- | --- | --- |
| 面包、肉、鱼及盘中逐块减少 | scheme1/DiningPortions.lua的Progress/Stage/Apply；room_recording.updateRoom；ServiceStock.servedDishes | 根据真实diningServed及elapsedTicks/durationTicks选择正确食物和剩余阶段。保持所有既有分块、移除时点、空盘、结束/换食客状态，不能只看餐厅库存或食物种类 |
| 同阶段餐盘缓存 | DiningPortions.Apply已按prop+removed避免重复换模型 | 保留这个优化；新食客/新盘子即使种类相同也正确初始化，阶段变化仍能触发模型/材质更新 |
| 猪槽加料与食用消耗 | sim/economy/Production→Pens.CommitCorn/Tick；NativeFlow字段；scheme1/PenAnimals.Update | 真实料量递增/递减、previous/current插值、空槽显隐、料堆缩放均保留。不能四舍五入成只有空/满，也不能只在搬运送到时刷新 |
| 猪的活动和成长 | PenAnimals.Update及现有SwineContact有效修正 | 走动、接近食槽、吃食、头腿动作、年龄大小、死亡/移除和近远景切换保持原样，不回滚已采用接触修正 |
| 吃饭用具 | ServiceStock、SkinnedActors、room_recording.AfterActors/heldSourceNodes；TownRoomView | 手持和桌上副本只有一个可见所有者；拿起、归还、换食客、卸载/重载不能复制或丢失勺子/杯子，不改握持坐标 |
| 生产工件/货物/工具 | production_adapter、production_object_recording、TownWorkpieces、TownProductionObjectView、TownAttachments | 真实阶段、库存、取走/放下、隐藏/出现及手持归属保留；不能冻结面包、锯木、屠宰等过程 |
| 苗圃/农田/库存 | room_recording nursery分支、生产与原状态 | 小苗成长、拿走后减少、粮食/成品库存变化及既有作物阶段/特效正常更新 |
| 门、施工、家具动件 | 现有Rooms/Construction/BuildingMotion链路 | 开关门、施工阶段、工人接触时序、动态家具变换保持；别把整栋建筑按“静态”冻结 |
| 水、天气、昼夜和灯 | 当前Environment/Meadow/Night/SourceEffects及材质参数 | 时间驱动的水流、雨雾、昼夜渐变、灯光亮度/颜色和特效继续变化，不能仅相机移动才刷新 |

这些是本轮回归重点，不是限制保留范围。其余已有效实现的动态表现同样不得减少。

## 7. 控制token和测试成本的验收办法

原则：先自动比较，再只看受影响画面；保持未修改素材的既有验收，不反复制作长片。发现本轮修改影响既有通过项目时，该项目仍须针对性复验。

### A. 状态/协议自动对照（每个有效优化块）

固定存档、种子、命令序列、tick和相机输入。对比基线与候选的权威world/actors/cargo和存档读取结果；模拟状态不因FPS或缓存而改变。
对导出协议做语义重建对照，覆盖节点增删、父子关系、变换、模型/材质、显隐、灯和用具所有权；不能只比节点数量。
不得删除事件、放宽误差或补资源让结果相同。基线已登记的原始非确定记录顺序例外单独保留，不新增宽泛忽略规则。

必测边界：

1. 正式新开局→建造/物流短流程；300人现有档正常推进与暂停/恢复、1×/2×。
2. 餐点开始→各既有移除阶段→空盘/结束→同座位新食客，并覆盖当前已有的面包、肉、鱼和远近景切换。
3. 猪槽空→逐渐加料→进食下降→空→再次加料；猪活动和既有接触同步。
4. 镜头静止、拖动/缩放、进入/退出内部、近远景切换；缓存热/冷和加载中状态。
5. 删除/替换物件、读档/新游戏后同ID、组件销毁重建，缓存不能串档或漏删除。
6. 保留本轮之前工件加载、异常读档恢复、在途等待、资源超时重试、触摸取消和矿物拾取修复。

复用已有相关测试而不是重造全部测试系统：

- RoomRecordingTests.OriginalInnGraphRendersAndSharedUtensilHasOneVisibleOwner
- Tools/check_room_recording.lua（已有真实24tick餐点变化检查）
- InteractionGeometryTests的两个矿物/遮挡测试
- TownInteractionTests的异常恢复、在途读档、Canceled触摸用例
- ActorReadinessRecordingTests的超时后加入原请求用例
- PresentationRegressionTests.NearbyUnselectedBakeryLoadsItsOwnWorkpiece
测试存在不等于通过。只新增用于本轮缓存失效/动态变化且现有用例未覆盖的必要测试。

### B. 有限画面抽验

优先用基线同镜头、同阶段的节点/骨骼/挂点数据对照。对餐点、猪槽、用具交接、进出内部和本轮实际影响项各保留必要关键帧或短片，确认动态过程，不用大量静态截图冒充变化检查。
若素材、动画控制和挂点完全未改且自动对照一致，不重新进行全职业长视频人工验收。仅失败或受影响项目扩大检查。局内画面证据必须来自实际Unity运行，不用Blender渲染代替。

### C. 性能对照

同一机器、Unity版本、ARM64 IL2CPP/Metal构建方式、300人118建筑起始档、1280×720、质量设置、镜头和默认速度。记录真实机器信息，不从旧报告照抄型号。
保留约7栋与约12栋建筑的两种既有镜头；不要为了提高FPS换成空地。先预热到资源稳定，基线/候选各测2次30–60秒，波动大或差异很小时再补第三次；性能测量不同时录屏。
记录VSync、帧率上限、后台状态与显式/自动相机绘制，避免重复绘制或改变限帧造成假提升。若要无VSync诊断，双方相同设置另列，不能替换正式运行对照。
输出平均FPS、帧耗时中位/p95/p99、主线程分项、每帧分配/GC、传输字节/节点/变化节点、缓存条目与内存。没有GPU计时则写未测，不从CPU绘制提交推断GPU耗时。
分项计时避免嵌套相加。暂停只是诊断，不算正式300人性能通过。单项优化无净收益时撤回该项或保留为未采用实验，不继续堆在正式链路。

## 8. 完成标准与交付

本轮完成必须同时满足：

- 行为/动态细节没有新增回归；通过受影响的自动对照和必要画面抽验。
- 当前实际构建有可重复的CPU/帧时间或分配收益；收益与代价如实报告，不只报更少字节。
- 生成流程仍可复现，原素材/动作/冻结输入无非授权修改。
- 结构边界没有恶化：缓存有拥有者与失效规则，Session未继续成为所有算法的堆放处，新协议和生成源有文档。

建议交付到 Docs/optimization/current-structure-v1/（可沿项目现有命名微调）：

- README.md：改了什么、未改什么、有效调用入口、重建/测试/测量命令。
- architecture.md：当前实际依赖、模块/缓存拥有者、生成源、生命周期与未来扩展入口；只记录真实实现。
- protocol.md：仅在协议/缓存契约改变时写新增/更新/删除/重置语义与恢复方法。
- results.json或等价结构化记录：基线/候选commit、构建/输入指纹、测试原始XML/日志、性能原始数据路径/哈希与统计。
- dynamic-details.md：本表逐项是“自动通过/局内抽验/未测”，给出证据，禁止统一写“全部正常”。
- 一份简短结论：净省多少毫秒、平均/p95变化、分配与内存变化、残项、已知基线问题。

先完成小而可审查的一项，再进入下一项。不要同时更换语言、改画面、改玩法、重做架构，导致无法归因。仅在必要授权或真实阻塞时问用户，不让用户重复解释要求。

## 9. 已核对的代码与资料索引

以下链接固定到本任务基线；本地有更新时查有效继承关系，不覆盖新修复：

- [会话编排与逐帧通道](https://github.com/IElearner/taptap/blob/8be055e3a0f8ac44d9b1804c9a83bffbdb2e749a/UnityProject/Assets/Game/Runtime/TownSession.cs)
- [Lua画面适配](https://github.com/IElearner/taptap/blob/8be055e3a0f8ac44d9b1804c9a83bffbdb2e749a/Tools/presentation_adapter.lua)
- [房间整理/导出](https://github.com/IElearner/taptap/blob/8be055e3a0f8ac44d9b1804c9a83bffbdb2e749a/Tools/room_recording.lua)
- [SDK图与共享几何](https://github.com/IElearner/taptap/blob/8be055e3a0f8ac44d9b1804c9a83bffbdb2e749a/Tools/production_object_recording.lua)
- [Unity图应用与对象生命周期](https://github.com/IElearner/taptap/blob/8be055e3a0f8ac44d9b1804c9a83bffbdb2e749a/UnityProject/Assets/Game/Runtime/TownProductionObjectView.cs)
- [耗时分解与失败实验](https://github.com/IElearner/taptap/blob/8be055e3a0f8ac44d9b1804c9a83bffbdb2e749a/Docs/validation/mac-300-frame-costs.json)
- 冻结对照源位于 RebuildSource/FrozenRuntime/ReviewCode/LegacyPublish/scripts/；本地准备后使用实际运行来源映射，不修改冻结副本。
- 任务编写时对照的盘中分块：scheme1/DiningPortions.lua；猪槽规则：sim/economy/Pens.lua；料堆/动物表现：scheme1/PenAnimals.lua。
- [当前提交复查记录](https://raw.githubusercontent.com/IElearner/taptap/handoff-downloads/UNITY_CODE_RECHECK_8BE055E_20261209.md)

本文件是待执行的优化任务书，不代表这些优化、测试或60FPS已经完成。


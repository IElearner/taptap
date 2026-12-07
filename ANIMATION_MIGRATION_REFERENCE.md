# 商人与骑士·新生：Unity 动画、挂点与动线迁移补充

修订：2026-12-07。交给正在迁移的本地 agent 直接执行。本文不含凭据，可单独下载。

## 先执行什么

当前任务是把已采用的 UrhoX/Lua 游戏保真迁移到 Unity，并优化代码。**不重新设计走路、工作、用餐或搬运，不重绑骨，不改变原动作幅度、工具握持和交互流程。** 恢复原有动画效果属于迁移修复。

旧总交接文档第 10–12、19 节已有保真、坐标、骨骼和验收原则，但没有展开下面的分层播放、手动采样、挂点变换与实际入口。原源码和动画已经在交接资料中，不能因为没有找到入口，就让用户重新描述动作或用临时程序摆腿代替。

先暂停把同一个错误传播到全部职业。在独立验证场景中恢复搬运工和建筑工：前者验证完整烘焙动作，后者验证基础动作加步态覆盖层。两个都通过，再恢复工作、室内交互、用餐和全职业。

## 资料与路径约定

- `LegacyPublish/`：3.25 GB 资料包里的采用版运行资源与 Lua。以下 `scripts/...`、`assets/...` 均以此为根，不是 Unity 的 Assets 目录。
- `LegacySource/`：同包里的原代码、部分制作脚本、Blender 制作源和历史记录。这里的新日期或更大版本号不自动表示采用稿。
- 小交接包的 `reference/runtime-code/`：运行代码副本；`reference/authoring-support/`：制作、解析和检查脚本副本。
- 冻结表：小交接包 `manifests/runtime-freeze.json`，388 项；完整资料包也带 `LegacySource/docs/recovery/peace300-build-v129/runtime-freeze.json`。先核对文件，而不是用 Maker 旧构建的网页画面作为唯一基线。
- 本次核对的候选基线为 `v1.2.29 · 20261206.02`。该版不能声称已在 Maker 成功构建。此前已核验的可玩远端为 `v1.2.27 · 20261205.03`，两者不能混作同一资产基线。

已下载且校验通过的资料直接使用，不必重下。缺件时的既有下载入口：

- 小交接包：<https://raw.githubusercontent.com/IElearner/taptap/handoff-downloads/merchant-knights-local-handoff-20261206.zip>
- 完整资料下载合并脚本：<https://raw.githubusercontent.com/IElearner/taptap/handoff-assets/download-assets.py>

脚本下载的完整资料包 SHA256：`91cd2469a546aa1e6f4ae65bce102f20ad6c7b8ef1f15db342e360fc316b17e9`。本文不会要求重新上传制作源或恢复 Maker 构建。

## 1. 真正的运行入口

| 文件，位于 `scripts/scheme1/` | 优先读取的函数／内容 | 必须迁移的职责 |
| --- | --- | --- |
| `Scene.lua` | `pose`、`updateActors`、`bindDrawable`；搜索 `WalkStride`、`SceneDrawableUpdateFinished` | 产生最终显示位置、朝向、工作阶段与室内状态；计算步态；在骨骼求值后更新道具与机器 |
| `SkinnedActors.lua` | `Definition`、`InteractionDefinition`、`choose`、`WalkStride`、`phaseTime`、`limitBodyTracks`、`bodyPose`、`stairPose`、`Update`、`Attach` | 最终动画选择、覆盖层、手动采样、身体姿态和挂点 |
| `DistantActors.lua` | `Distance` | 按实际显示位移累计步态相位，并在远近景共用 |
| `ProductionMotion.lua` | `Bank`、`Definition`、`StationDefinition`、`Choose`、`FieldPlayback`、`WorkPlayback`、`StageTime` | 已采用生产动作及工位覆盖；阶段时间、取放接触、工具和工件联动 |
| `OccupationActors.lua`、`WorkRepairs.lua`、`CarrierMotion.lua`、`DiningRepairs.lua` | 各自 `Definition` | 职业、护林/采石、搬运和用餐的实际覆盖，不能只导入基础人物表 |
| `CastStations.lua` | `Data`、`Station`、`StockSlots`、`Definition` | 与同一配方绑定的站位、货架、握点、接触、工具和休息位 |
| `Library.lua` | 完整的构造与覆盖顺序 | 当前建筑版本、室内、旅店、仓库门口、道具和屋顶的最终选择 |
| `NativeFlow.lua` | `Placement`、`Unit`、`Building` | 权威模拟到画面；门口对齐与格子/米制转换 |
| `NativeInterior.lua`、`MotionPath.lua`、`ProductionPortals.lua` | 室内阶段、路径、通过门口的条件 | 真实进出、工位路线、转向和门的协调 |
| `DiningPortions.lua`、`ConstructionMotion.lua`、`ProductionObjectMotion.lua`、`ProductionMachineMotion.lua` | 各自阶段和更新 | 盘中食物、施工、道具、机器与人物保持同一时间 |

`scripts/art/FrontWalkV4.lua`、`DirectionalWalkV5.lua`、`AllWalkV6.lua` 是独立展示/检查代码，不能拿它们替换正常 3D 游戏里的 `scheme1` 播放链。旧拼装演员回退也不应代替实际蒙皮人物。

本地定位命令（把根目录替换为已恢复目录）：

```sh
rg -n 'function M\.(Definition|WalkStride|Update|Attach)|local function (choose|phaseTime|bodyPose|stairPose|limitBodyTracks)' LegacyPublish/scripts/scheme1/SkinnedActors.lua
rg -n 'walkPhase|WalkStride|SceneDrawableUpdateFinished|Skinned.Attach' LegacyPublish/scripts/scheme1/{Scene,DistantActors}.lua
rg -n 'function M\.(Bank|Definition|StationDefinition|Choose|FieldPlayback|WorkPlayback|StageTime)' LegacyPublish/scripts/scheme1/ProductionMotion.lua
```

## 2. 动画来源与覆盖顺序：不要只找一个 walk

基础人物表：`assets/tripo-cast-v1/actors.json`。基础 clip 可以通过 `clip.file` 指定，也可以回退到 `animationRoot/name.ani`。**不能按文件名猜当前播放的是哪一个文件。**

`SkinnedActors.Definition` 的实际逻辑包含：

1. 樵夫安装 `woodcutter-blender-v1/actions.json`，其中砍树再采用 `woodcutter-chop-v3/actions.json`；历史 v2 不是默认替代。
2. 普通职业由 `OccupationActors.Definition(role, buildingKind)` 或基础人物表取得身体。
3. `authoredDefinition` 安装 `playtest-blender-v2/actions.json`，并继续执行餐饮、搬运的定义覆盖。
4. 外层 `WorkRepairs.Definition` 安装早期工作修复；护林人还有浇水覆盖。
5. 外层 `ProductionMotion.Definition` 根据建筑采用索引再覆盖生产动作。
6. 锯木坊是特例：工作骨架和普通交互人物不同，`InteractionDefinition` 会按用餐、搬货等状态切换。不要把两副骨架的 clip 交叉使用。

这不是一份要求每次重新制作的清单。应读取现有函数，生成可审计的“角色 + 建筑 + 状态 → 最终模型、动画、挂点、参数”映射。

关键运行索引：

```text
assets/tripo-cast-v1/actors.json
assets/tripo-cast-v1/playtest-blender-v2/actions.json
assets/tripo-cast-v1/playtest-blender-v2/carrier/grips.json
assets/tripo-cast-v1/body-motion/windows.json
assets/tripo-cast-v1/body-motion/overview.json
assets/tripo-cast-v1/playtest-motion/poses.json
assets/tripo-cast-v1/workstation-profiles.json
assets/tripo-cast-v1/dining-repair-v1/actions.json
assets/tripo-cast-v1/early-work-blender-v1/actions.json
assets/crop-care-v1/watering/utForester/actions.json
assets/production-motion-v3/index.json
```

生产索引中每栋建筑的 manifest 和 `nativeReviewed` 决定采用稿；还要追踪其 `interactionBank`、`stationBindings`、`clipAliases`、`recipeBindings`、家具/工具替换。不要遍历 candidates 目录选择“最新文件”。覆盖 clip 时不能误继承旧版的 attach/detach 事件，源代码已经对此作了明确处理。

受保护的 V4 运行索引是 `assets/tripo-cast-v1/playtest-blender-v2/actions.json`，SHA256 为 `fb91efe567e49b346e69cb7a6adfa28760dbbcb2bb0d1b03588b22182e6960b0`。保留其原件与覆盖关系，不修改它来掩盖导入错误。

## 3. 走路摆腿的完整规则

### 两种路径必须都支持

**A. 完整烘焙动作：** 例如搬运工 `utSerf` 的空手走路，当前 V4 覆盖引用：

```text
assets/tripo-cast-v1/playtest-blender-v2/carrier/walk.ani
duration = 1.0 秒
strideM = 1.1 米/完整步态周期
fullBody = true
```

这段已经包含全身动作。`bodyPose` 发现 `fullBody` 后，不再叠加通用 gait/arms，楼梯也要检查 `blenderStairs` 优先关系。

**B. 基础动作 + 身体覆盖层：** 没有 `fullBody` 的部分职业/状态，需要在基础动作上叠加 `body-motion/<id>-gait.ani` 与相应手臂层。只导入基础 `walk.ani` 可能无法重现最终摆腿。

例如建筑工基础 walk 来自 `tripo-cast-v1/utBuilder/posture/relaxed-actions/walk.ani`；其身体参数在 `body-motion/windows.json` 中，当前 stride 为 `1.131849`。不要把所有职业一律写成 1.1 或 0.94。

| 原层 | 用途 | 原代码的筛选 |
| --- | --- | --- |
| 0 | 选中的基础/完整动作 | `choose` 决定；不等于永远 walk |
| 1 | 非完整烘焙楼梯时的楼梯覆盖 | `stairPose`；保留工具/搬运的基础手臂 |
| 2 | 非完整烘焙平地步态 | `Leg$`、`Foot$`、`Hips$` 命中的骨骼；详见 `limitBodyTracks` |
| 3 | 非完整烘焙手臂/握持层 | `Spine2$`、`Head$`、`Arm$`、`Hand$` 及指定工具 socket；grip 片段另按原函数处理 |

原代码逐骨骼屏蔽非目标轨道，不应把层号理解成 Unity 的默认 Additive 层。要保真复现原来的覆盖、权重、优先级；不能直接把所有 `.ani` 都设成 additive，也不能让下肢层覆盖手掌/工具。

### 时间不是每帧随便加一个值

原 `DistantActors.Distance` 核心等价规则：

```text
若有上一帧位置，而且当前 mode == walk：
    deltaMetres = length(currentRenderedPosition - previousRenderedPosition)
    若 deltaMetres < 3：
        accumulatedDistance += deltaMetres
        walkPhase = (walkPhase + deltaMetres / 当前选中动作的 strideM) % 1
记录当前位置；将 distance 与 walkPhase 传给详细与远景表现。
```

- stride 由 `SkinnedActors.WalkStride` 对最终选中的身体/动作求出；楼梯、完整动作、身体表都有优先关系。
- 步态片段按 `walkPhase * clip.duration` 采样。旧 gait 层本身按原代码对应时间采样，不把它误当整段 arms 时间轴。
- 步长改变、拿起货物、上下楼或 LOD 切换时保留相位，不因切状态每帧清零。
- 原代码 `PlayExclusive` 后 `SetSpeed(file, 0)`，再显式 `SetTime`；不是动画没播放，而是游戏自己采样时间。Unity 若只照搬 speed=0 却漏掉每帧采样，人物会滑行；若自动播放与手动推进同时运行，又会双重加速。
- `windows.json` 的 `arms[name]` 是拼接时间轴上的起点；旧手臂层可能采样 `offset + clipTime`。忽略 offset 会播到别的姿势。
- 路径移动由模拟/显示路径控制。不要同时让 Root Motion 再推动人物根节点，造成走过门口、偏离道路或双倍位移。
- 新正式 1×=旧 2×；新 2×=旧 4×。移动、模拟和动作使用原本一致的时间，不对每层 Animator 再乘一次全局倍率。

### 状态选择也要保留

`choose` 先检查生产动作与搬运专用动作，再处理职业状态。拿工具、抱货、端树苗、提水壶、拿长木、军人巡逻、骑乘、上下楼各有分支。不能所有移动都无条件播放普通 walk，否则会放开货物、丢工具姿态或军人朝向错误。

## 4. 骨骼转换：先数值对照，再调外观

`.mdl`/`.ani` 不是 Unity 原生资源，不能改扩展名就当作 FBX/AnimationClip。可以使用匹配的 Blender 制作源保真导出，也可以用经过核验的二进制转换器；最终必须对照当前采用的运行资源。原 `.blend` 若未包含最后一次运行修复，单独重导它也可能退回旧动作。

必须保存并核对：骨骼名称与父子关系、rest/local transform、inverse bind matrix、顶点骨骼索引映射、权重、position/rotation/scale 轨道、socket 子节点与单位。

特别检查：

1. 运行引擎是 **Y 向上、左手系、+Z 前**，与 Unity 的基本世界轴定义相同。不要因“换引擎”就再全局镜像一次。Blender 导出坐标仍要按真实导出器单独处理。
2. JSON 中 `rotationXYZW`、`nativeCorrectionXYZW` 明确是 xyzw；源 `quaternion(v)` 为适应 UrhoX 构造器写成 `Quaternion(v[4],v[1],v[2],v[3])`。Unity 的四分量构造器则是 xyzw。不要复制旧实参顺序。二进制 UANI 的旋转存储按解析器读取，不能把 JSON 顺序直接套过去。
3. 若进行基变换，骨骼 rest、动画局部变换、网格、bind pose、socket 与三角形朝向必须一致处理。不能只翻 mesh 的一个轴，再用额外 180° 抵消手臂错误。
4. 缺失的动画通道保留原局部 rest 值，不填零位置/零缩放。骨骼按名称映射，不按两份数组碰巧相同的下标对应。
5. 检查四元数归一化和等价正负号的连续插值，避免腕部绕长弧突然翻转；不要用欧拉角逐轴线性插值代替原曲线。
6. 先使用 Generic 原骨架保真验证。未经对照，不用 Humanoid 重定向改变矮身角色比例、手掌或骨长。
7. 若动画轨道包含 Hips/局部位移，不能为了禁止 Root Motion 把全部 position 曲线删除。区分角色世界根位移与骨骼局部姿态。
8. 若有骨骼优化/剔除，确保工具和货物 socket 仍能读取。不要让导入器丢掉“不影响蒙皮”的挂点。

可参考小交接包中已提供的解析/检查实现：

```text
reference/authoring-support/docs/recovery/early-playtest-v1/actor-motion/native_rig.py
reference/authoring-support/docs/recovery/playtest-blender-v2/carrier/verify.py
reference/authoring-support/docs/recovery/playtest-blender-v2/carrier/far_check.py
reference/authoring-support/docs/recovery/playtest-blender-v2/clock/dining-v3/check_cup_rigidity.py
reference/authoring-support/docs/recovery/playtest-blender-v2/clock/dining-v3/check_course_blend.py
```

这些是阅读和复用算法的依据，原脚本可能依赖旧环境或绝对路径，不能原样执行失败就声称没有解析器。不要执行 author/bake 脚本重做当前动作；读取轨道、重建姿态和进行对照即可。

## 5. 工具、勺子、货物为什么会错位

原 `SkinnedActors.add` 保存骨骼/socket、`nativeCorrectionXYZW`、物品局部握点 `grip`、比例 `scale` 等；`Attach` 在当前帧骨骼求值后定位。不能只把道具 pivot 对齐掌心，也不能手动在世界坐标拍一个偏移。

普通分支的等价公式（cargo 还需要原 `CargoRotation` 等修正）：

```text
F = 当前 socket 的最终世界变换
R = rotation(F) * nativeCorrection * 可选局部旋转
P = translation(F) - R * (grip ⊙ scale)
物品.worldRotation = R
物品.worldPosition = P
物品.worldScale = scale
```

这里 `⊙` 是逐分量乘法。grip 是物品自身空间的握点，不是角色根坐标；先缩放握点再旋转并从 socket 减去。已经父子绑定时再套一次世界变换，会重复变换。

- 道具通常挂在 `ToolSocketR`、`ToolSocketL`、`CargoSocket` 或 `SawSocket`，不是一律右手骨。
- 搬运视觉还涉及 `cargoVisuals`、货架 slot 的 origin/handL/handR/rotation/yawDeg，以及 `CargoSpec`、`CargoGrip`、`CargoRotation`。`cargoSocketOrigin == mesh` 的原始烘焙分支不能再加一次普通 grip 偏移。
- 取放动作在接触事件转移同一个实物的归属。不能刚开始动作就瞬移到手里，也不能在交货后仍保留手中副本。
- 用餐有左/右手、吃饭/喝酒、入座/离座、餐次衔接等选择；`DiningRepairs` 会生成 `_repaired` 别名并校验模型/sourceSHA。勺子不能直接引用基础表里旧的 dine 动作。
- `Scene.bindDrawable` 在 `SceneDrawableUpdateFinished` 中调用 `Skinned.Attach`，随后同步工件、工具、机器和特效。Unity 应在当前帧骨骼/Playables/Animator 求值完成后读取 socket（例如正确排序的 LateUpdate），不能先取上一帧骨骼位置再更新动画。
- 盘中食物按 `DiningPortions` 等现有配置逐块变化；视觉切块不重复扣模拟库存。机器/工具/食物与身体共用动作阶段，不另外开自由运行的时钟。

## 6. 建筑、门、工位的位置必须来自同一份选择结果

现用 `scripts/data/Scheme1AssetVersion.lua` 为 `version=5, cellSize=2.8`，一个源格子当前对应 2.8 米；`Library.PixelsPerMetre()` 为 `40 / cellSize`。源地图格子是 **1-based XY**，显示空间是米制 XYZ，地图 y 对应世界 z。

原 `NativeFlow.Placement` 按实际门锚点放置模型：

```text
buildingOrigin = {
    doorGridX * cellSize - localDoor.x,
    -localDoor.y,
    doorGridY * cellSize - localDoor.z
}
```

不能用建筑包围盒中心或 prefab pivot 代替这套对门口的定位。`Library.lua` 还明确把仓库 `anchors.door` 修到 `anchors.entry`，否则会重现仓库进出先横挪一下的问题。

工作点也不只在基础建筑表里：`CastStations.Definition` 加配方站位，`ProductionMotion.StationDefinition` 还应用已验收 `stationBindings` 的 feet/yawDeg 与家具替换。**必须把同一组身体动作、同一套家具、同一站位和同一挂点一起迁移。** 单换动画但漏工位覆盖，很容易正好穿进桌子/机器。

- 建筑本地路径、门槛、楼梯、取放点、椅子、工作点、触发区，用统一建筑根变换转换一次到世界。
- 三维点的第二分量是高度，不是源地图 y。不要把旧像素路线当米、把局部路线再加两遍建筑原点。
- 保留原路径节点、可达区、转角和门叶通过规则。不要用通用 NavMesh 替代后悄悄改变室内站位与走法。
- 当前保真迁移不自动增加任意角度建造旋转/自动短接路；它是未完整验收的未来扩展。
- 旅店维持 `inn-counter-v1` 的采用版本及六座位；四栋屋顶与施工阶段按现用 `BuildingRoofsV1`、`BuildingRoofsConstructionV1` 接入。不要拿历史候选的桌椅/屋顶替换当前交互几何。

## 7. 现场排错表

下表是排查顺序，不是已对本地 Unity 错误作出的根因判定。

| 可见问题 | 先验证什么 | 应留下的证据 |
| --- | --- | --- |
| 人在移动但腿不摆 | 实际 clip 是否只有上身；是否漏 gait 覆盖；speed=0 后有没有采样；walkPhase 是否变化 | 最终 clip 路径、fullBody、各层/骨骼掩码、连续 10 帧相位和脚踝矩阵 |
| 小碎步、步频乱、滑步 | 实际位移是否以米计；stride 与 clip 时长；Root Motion 是否重复推动；时间是否双重乘速 | 距离、phase、脚落地轨迹与根位移同屏/同表 |
| 搬货时手放开、楼梯手臂乱 | 普通 walk 是否错误替代 carry；全身动作是否又叠了 arms/gait；楼梯层是否覆盖上肢 | 状态→最终 clip→层权重与掩码 |
| 腕翻转、裂缝、肌肉扭曲 | quaternion 顺序、rest/bind pose、骨骼映射、通道默认值、曲线插值、权重 | 同一骨骼同一相位旧/新局部矩阵及蒙皮网格对照 |
| 勺子贴手背、货物落地 | socket 是否选对、grip 空间/缩放顺序、correction、动画之后更新、是否重复父子变换 | socket 和握点 gizmo；同相位正侧面；握点距离 |
| 工人背向机器、手穿桌面 | 是否采用正确 manifest、stationBindings、家具版本、feet/yawDeg 与工作 clip | 身体+家具+站位+挂点同一来源记录 |
| 门口偏移、绕路、穿门 | Placement 是否按门对齐；仓库门修正是否漏掉；局部/世界单位；门和路径用同一坐标 | 门槛、路线、占用边界及角色根的调试视图 |
| 近景正常，拉远货物/手跳动 | 是否漏远景 pose/frames/sockets；LOD 相位是否重置；工具是否取了另一相位 | 两级 LOD 同相位、同一套道具及归属对照 |

远景使用 `LodPose`、`overview.json` 或完整动作的 `frames/phases` 与各帧 sockets。Unity 可换合适的性能实现，但要保留效果；不应迁移时强制用静态站立模型充当全部远景人物。

## 8. 必须能复现的验收，而不是“动画文件存在”

1. **导入检查**：骨骼、绑定、权重、socket、材质及最终 clip 引用完整。先比较原资源与 Unity 的 rest 姿态和多个动画相位。
2. **走路样板**：搬运工 A 路径、建筑工 B 路径，覆盖空手、携带、工具、停走、转角、楼梯；每周期至少取 0/.125/.25/.375/.5/.625/.75/.875，边界前后额外取样。
3. **工作样板**：从已采用 manifest 选真实职业，带正确家具验证预备→接触→回收→取放；保留开始/结束事件和权威生产时间。
4. **用餐样板**：不同食物、左右座位、持勺/持杯、入座与离座；全程手掌和工具连接，盘中食物逐块减少。
5. **建筑样板**：仓库门、旅店六座位、楼梯和至少一栋有新屋顶的建筑，门口路线、家具、工位与实际模型一致。
6. **全职业和全景**：覆盖其余职业与远近 LOD；正式默认 1×局内录屏。不得用 Blender 渲染、静止截图或“测试脚本无异常”替代真实播放。

同一相位的数值比较至少包括：角色根、Hips、两侧上臂/前臂/手、腿/脚、工具 socket 的局部和最终世界变换，以及持物握点和接触面距离。设置并记录转换误差容差，不把原先已有的接触误差全部归零后当作基准。

每项记录旧输入状态、最终模型/动画路径与哈希、Unity 对应资源和采样时间、矩阵/握点误差、截图或视频、结果与剩余问题。若采样器不一致，先修转换/播放链；不能通过把每个角色手动挪一点来掩盖共同错误。

原版已有瑕疵单列；**不得新增腕翻转、撕裂、握持丢失或人物静止滑行**。本补充只核对了原工程并提供实现合同，尚未读取/运行用户本地 Unity 工程，不能把本文完成当作 Unity 修复或验收完成。

## 9. 制作源与未来修改

未来如获授权修改模型/动作，维护正式 Blender 制作源，保真导出更新对应 Unity 资源，保留 Unity `.meta` 与引用映射。原备份保留原样。当前迁移只做格式、骨骼/坐标与播放适配，不用“重画动作”解决漏层、错挂点、错模型和错坐标。

本地 agent 应为每个最终资源记录：legacyPath、sourceSHA、采用的覆盖索引、制作源（如有）、converterVersion、轴向/单位、Unity GUID、模型骨架、clip 时长/stride/fullBody、挂点与使用它的 Prefab。这样不再靠用户口述寻找素材。


## 10. 本次核对的关键文件 SHA256

以下是原工程文件哈希，不是 Unity 产物哈希。源码已核对小交接包中的运行代码副本一致；冻结表收录项已核对一致。使用这些记录识别旧包或错误资源，不要求 Unity 转换后输出同一二进制哈希。

| 原相对路径 | SHA256 |
| --- | --- |
| `scripts/scheme1/Scene.lua` | `93f4099d3976a922ccf933b2a0ac6c7a9abfbde2ad5d0aed2bb3675d69e99fb2` |
| `scripts/scheme1/SkinnedActors.lua` | `5d034a971c35ae66bf64817b9022472c2a113baf3dd715444eb66b9287c8ac19` |
| `scripts/scheme1/DistantActors.lua` | `9a26cce8be166157d506612769fa03bf2a08bae89acdafd114587a5839115c29` |
| `scripts/scheme1/ProductionMotion.lua` | `abddb2724628034d0decbc54d0be29cf229185808ec96c67225c6143b93e5d68` |
| `scripts/scheme1/OccupationActors.lua` | `57cf3a3e7d75a9568e3c9fc8c3498d8e8640bf19ab79c720ee1a8985e5298fe0` |
| `scripts/scheme1/WorkRepairs.lua` | `c539a03352977cb2d65e73752fd3a2dab7c47221f8be92516e4ea03b9510cf44` |
| `scripts/scheme1/CarrierMotion.lua` | `57a944a73260e9ec3ed67b98e729c98947b99cd2e9940c61cfc35f7db204a572` |
| `scripts/scheme1/DiningRepairs.lua` | `2578737d6156707ea0f67f656b2e0ca39853063564b2408aee68efb13b969f4a` |
| `scripts/scheme1/CastStations.lua` | `29af1b9d98a14211e365745a6215fb8aaf1e8799df4b7fa80957a2718fb2d58d` |
| `scripts/scheme1/Library.lua` | `117627205292738c616b2aaa4a8659cb52ecdd3178568cae0fd7a4f1c4000ae9` |
| `scripts/scheme1/NativeFlow.lua` | `1bd69dcfd5766d9bd7139401acfb3a772aa2767af8e5e72d114d704a908369f6` |
| `scripts/scheme1/NativeInterior.lua` | `818c9b308ae8809017759ad8669ab12435d0d0a3d67ea233d9680dba8ca3e64a` |
| `scripts/scheme1/MotionPath.lua` | `9e4dc9ec2633977c2a7761ea0601a087a50ba3b17b1785308a034bd524ad0268` |
| `scripts/scheme1/ProductionPortals.lua` | `d796f101f11fb7696387816358985ebbb8fec222a88298036c6e9e5ef2ff7b3c` |
| `scripts/scheme1/DiningPortions.lua` | `cab9c3934859d9ba9b29e2656a634243ac3087b6dd30b71df2fc0adeb06f82c6` |
| `scripts/scheme1/ConstructionMotion.lua` | `8639ed6ad62cda296f466a90caa58dbef72718e7bf890eec6b7198ee826fd61d` |
| `scripts/scheme1/ProductionObjectMotion.lua` | `13cddc77deb35c1460b57224e16575e2f1918d13c4a648a545170c3d9e4b5dfb` |
| `scripts/scheme1/ProductionMachineMotion.lua` | `2758b03f48803fc78130a380ae3fb9040b4a269c830737395fee712b88db443e` |
| `scripts/data/Scheme1AssetVersion.lua` | `8aff71562fce5a06a17193d3f0a99954140d4dbf917ad8d6fad187bde5a9f48f` |
| `assets/tripo-cast-v1/actors.json` | `8eb31ac8ac09b4dcf51891528150d4feeadc9b5429f7f0470f5d5f68e6343294` |
| `assets/tripo-cast-v1/playtest-blender-v2/actions.json` | `fb91efe567e49b346e69cb7a6adfa28760dbbcb2bb0d1b03588b22182e6960b0` |
| `assets/tripo-cast-v1/body-motion/windows.json` | `dc21e25c4acef3292ee6e9187bcc5884ec1987eb155e39e1203d8f77ae5d8f35` |
| `assets/tripo-cast-v1/playtest-blender-v2/carrier/walk.ani` | `dd333590e229509508f93f02413dbbcb9f3aeea85cec5d6b4bf7f2ac1606c558` |
| `assets/tripo-cast-v1/utBuilder/posture/relaxed-actions/walk.ani` | `720903282fd42f54e693e376522e1c11705a52c5097c4a5899d43d68641e42fd` |
| `assets/tripo-cast-v1/body-motion/utBuilder-gait.ani` | `e6e4ffcf19ce30d7f67d6a65e7112b753285c49fc6bae89d0582b953327525d5` |
| `assets/tripo-cast-v1/workstation-profiles.json` | `a644491ad46a12e4f50f987f7735ad95acadab2d7ad3f7c1bf5963ea989d10ab` |
| `assets/tripo-cast-v1/dining-repair-v1/actions.json` | `67fcc165450ddd3bf20a126b7e55f3d1a1bda808acdfb3bc039920ac7a87f2c2` |
| `assets/production-motion-v3/index.json` | `311bd9feab095a1398cc89fc13d92401091c2a4f5a77430f724e55d16b358ae2` |

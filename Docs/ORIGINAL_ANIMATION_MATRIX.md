# 原动画同相位可渲染矩阵

现有 Mac Player 实录 62 case / 5,580 帧只覆盖 16 种角色、43 个 clip 名称，不能代表全部 33 角色、35 建筑外观、24 production banks。`delivery-animation-matrix.json` 按三个维度列出源 clip、已有实录和新增 fixture 的精确缺口；CPU 生成与实际渲染分别记账。

## 执行入口

```sh
python3 Tools/delivery_animation_matrix_prepare.py --priority
# 或全部：
python3 Tools/delivery_animation_matrix_prepare.py
python3 Tools/delivery_animation_matrix_cpu_compile.py
```

生成 `.local-fixtures/animation-matrix/index.json`、逐相位 exact2 帧和原 MKG2 几何。第一版完整产物 388 case / 1,940 原相位帧，覆盖 33 角色、24 banks、34 个有实际原模拟上下文的建筑；未运行 Unity/GPU。9 个缺录优先 bank 的原材料放置/取成品、生产循环、原工具与工件变体均可逐 case 过滤。数量是 fixture 覆盖，不能当作视觉通过。

`Tools/delivery_animation_matrix_capture.cs` 是正式可追踪原稿；待 root 释放 Assets，再把其复制到 `Assets/Game/Editor/CaptureOriginalAnimationMatrix.cs`。当前暂存于 `.local-evidence/animation-matrix-staging/Editor`，离线 C# API 编译通过。已有 Town catalog/ProductionObjects/Mounted/post/IBL 必须准备完毕。

root 串行使用 Unity（例子中的路径均为运行时真实绝对路径）：

```sh
unity-editor -batchmode -projectPath "$game/UnityProject" \
  -executeMethod MerchantKnights.Editor.CaptureOriginalAnimationMatrix.Run \
  --animation-matrix-root="$game/.local-fixtures/animation-matrix" \
  --animation-matrix-output="$capture_output" \
  '--animation-matrix-select=htIronMine;htTannery;htIronSmithy;htArmorSmithy;htWeaponSmithy;utKnight;utScout;utVagabond' \
  --animation-matrix-yaws=30,150 --animation-matrix-pitch=30 \
  -quit -logFile "$capture_output.log"
```

省略 selection 则拍全部。相同原相位不改变身体/工具/家具数据，只改变两个观察角度；PNG 索引逐张记录 yaw/pitch、输入 exact2、源 clip layers、原生产阶段与 fixture 标记。默认 960×540，包含原后处理与已确认 Mac IBL 分支。Editor 单帧强制刷新蒙皮并明确记录 `editorOnlyForceMatrixRefresh=true`，不冒充 Player 普通刷新实测。

## 原调用与隔离边界

原 `Runtime.Stages → KamWorkTimeline → ProductionWorkWindow.At / ProductionMotion.WorkPlayback` 选 clip/time，原 CastStations feet/yaw 放置身体；bench 输入使用原 `ProductionMotion.Bench`。源工作计划、原阶段比例、原 tick-six 展示所有权标量进入独立 presentation context，调用现 `animate` 的原 choose/phaseTime/bodyPose、原 Skinned.Attach、SDK UpdateTools/ObjectMotion、原 Room loadDetail/Update、原 Building/Machine motion 和 Mounted integrator。工件与身体使用同一时刻。未创建、推进、发命令或修改任何 authority 世界。

该 context 中的材料/工件存在状态是明确 QA 输入，不是领取/消耗/生产证明。实际 Gameplay 仍以合法快照与 Player 实录为准。3 骑乘、战斗模式的孤立姿态不证明正式战斗发生。室外农夫/渔夫使用原 `actorAtResource/actorAtBank` 局部坐标，不伪造作物、河岸、资源或路线。

Renderer 复用 `TownRigView/TownAttachments/TownBuildingView/TownWorkpieces/TownProductionObjectView/TownRoomView/TownMountedView`。原 RGB/Linear 公共 Color 边界与当前 TownSession 一致；IBL 使用原 raw ambient。当前独立 capture **没有执行 post-bone bow/fishing-line/effects finalizer**，result 明确 `postBoneLinesAndEffectsIncluded=false`，相关最终画面必须由正式 Session/Player 覆盖或后续追加回传。不得将此 fixture 叫全动画最终验收。

## 可用快照与精确排除

原 `peace-population-300.json` 可由原恢复器读取，是既有 62 case 实录来源。另四份冻结历史 save 只读尝试后未擅自升级：`workflow-town-v43-review` 原道路迁移失败；`full-chain-test`、`fixed-map-interaction-v8`、`road-walk-review-v12` 原基准/版本不兼容。未把它们伪装成新合法快照。

`htMarket` 虽在原 CastStations/appearance 注册，但原 `reborn.Catalog.buildings` 没有该项；原 `World.Definition` 调用 `Catalog.Recipe` 即失败，正式命令也拒绝该建筑。矩阵精确登记 registry-only disposition，不制造 recipe 或 Room；其余 34 建筑有原上下文。未在矩阵中选到的源 clip 全部逐项列在报告，不能以一个工作循环代替所有别名、handoff、slot、field、dining/rest 变体。

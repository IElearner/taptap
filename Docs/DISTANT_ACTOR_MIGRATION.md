# 原版远景静态姿态迁移

当前证据只覆盖 Lua 与原资源闭包，Unity 导入、编译与画面尚待统一验收。

## 实际入口与资源

`Scene.Update → DistantActors.Update → Skinned.InteractionDefinition/LodPose → ViewResources.Request/Pump` 原函数保持不变。挂点、携货姿态、生产工具模型、坐骑代理、餐具所有权、未就绪时整套保留均由原函数决定。

`python3 Tools/prepare_distant_actor_assets.py` 只生成私有 `.local-fixtures` 元数据与依赖清单。它用当前 frozen `Skinned.Definition` 解析 mobile 与 byBuilding（职业使用 simulationRole），读取 LodPose 实际 upvalue，严格按照 authoredDefinition → woodActions → gripPose → overview 优先级选已有帧。它不把 `clips.frames` 的整数当文件。

本次原始闭包：14398 个模型、151 个材质、15327 文件、925413016 字节；3361 个角色/建筑动作入口。每项均对 BackupBundle TRANSFER_MANIFEST 验证哈希，缺件立即失败。包含当前 AnimalModels.RiderLOD/Mount、原 PropDefinition、生产工具变体与所依赖材质/纹理。没有生成新姿态或使用高模 BakeMesh。

`--stage` 显式写入原始 Imported/Legacy 文件、Imported/distant-actor-assets.json 与 Resources/LegacyDistantActors.lua.txt / LegacyDistantActorsData.json。工具不启动 Unity、Blender，不读远端凭据。

## Core glue

在共享 production SDK 配置后：

```lua
local far = loadDistantRecorder()
far.Configure(objects, distantData) -- AddResources 合并，不重置 room/production 引用
```

每帧在原 pose/Distance 已建立后先 `far.Begin(s)`。对每个活人调用：

```lua
local decision = far.Actor(u, p, definition, wantsDistant)
```

`wantsDistant` 必须来自原 Quality/Scene 选择，不由此 recorder 再造阈值。`handled` 是原 Update 返回值，`ready` 表示实际显示组已有 body，`heldForReady` 是原动作切换屏障。仅在远景 ready 后隐藏近景，未 ready 保留已显示近景；已在远景时原逻辑维持旧整套身体/挂点/道具。`false` 调原 Hide 并归还餐具所有权。近→远成功时还必须沿原 Actors.SetVisible(false) 的流程调用 objects.ReleaseActor(a)、清 attachment graphs、设 a.visible=false，归还原近景工具/工件/餐具；仅隐藏 C# rig 会留下近景所有权。不要重复调用 Distance，也不要继续运行近景 actor 后处理来抢回远景餐具。Begin 会把独立远景的 distantProps/distantGroups 桥到纯投影 state，使 Room.AfterActors 的原 ServiceStock.SyncDiningUtensils 使用同一物权图。

完成全部 Actor 后 `frame.distantActors = far.Frame()`，再导出 room graph，保证 `distantSpoonOwner/distantCupOwner` 对当帧餐具生效。Frame 会原 Remove 死亡/离场实例并原 Trim 空组。

输出：

- `groups[key] = {model, materials[{path,parameters}], castShadows, instances[nodeKey] = {position,rotationXYZW,scale,enabled}}`，均为原 StaticModelGroup/instance node 数据。
- `actors[id] = {handled,ready,heldForReady}`。
- `machinePoses` 为原 ProductionMachineMotion.Distant 输出的标量字段（visible/clip/clipTime/workCompletedLoops/workTotalLoops），需保留给现有建筑机器视图。原 pose 含 room SDK 引用，不能跨 Codec；Lua 内可用 far.State().distantMachinePoses 取得原对象交给原 Machine.Apply。
- `resources = {queued,started,completed,active}` 与 `requests` 表示原队列状态。

## 就绪屏障与 Unity

默认离线方式使用同步本地 SDK 引用，原 Pump 每帧最多启动两个请求，资源在下一次 Request 领取。`TownDistantActorView.Apply(frame)` 在完整预检并同步加载当帧 model/material 后才替换显示批次，父级应先 Apply 成功再隐藏近景。它从原静态模型直接读 MeshFilter，GPU instance 提交；发现 skinned mesh 会明确失败，不临时 BakeMesh。补充结构核验：14398 模型均无骨骼，83 个道具（85 geometry）另有原 mesh LOD；目前与 TownAttachments 相同使用 importer 已启用的原 LOD0，所有 LOD1 保留在原导入 prefab。原引擎对这些道具的距离型 geometryLOD 选择尚待统一 Quality 映射，不能据本任务声明全层次 LOD 已验收。

可选异步协议已经可执行：`Configure(objects,data,{readyResources={}})`。原 Pump 启动的最多 4 个待载资源会出现在 `requests[{key,kind,path}]`；C# 完成真正资源与依赖加载后回传 `far.ResourcesReady({"Model:原路径",...})`。其回调才让原 Request 领取，新姿态未就绪时由原代码保持整套旧数据。未来接入异步模式必须先接真实 C# 加载回传，不能预填全表假装已就绪。当前 Unity renderer 标明同步方式。

暂存 C# 位于 `.local-evidence/distant-actor-staging/`。正式路径为 Runtime/TownDistantActorCatalog.cs、TownDistantActorView.cs，Editor/PrepareDistantActorCatalog.cs，资源目录 `DistantActors/catalog`。Editor Run 须在 raw stage 后由统一 Unity 进程运行。

## 可重复验证

```sh
python3 Tools/prepare_distant_actor_assets.py
../Toolchain/bin/lua Tools/check_distant_actor_recording.lua
```

真实 300 活人档：92 个原组、452 实例（152 道具）、92 个原资源请求完成、队列清空，权威快照不变。专项覆盖携货冷切时原 body/socket/props 整套保留、外部真实资源完成屏障、切回近景 detach，以及完整Room联动下9名远景食客的餐具单一所有权。证据分别在 delivery-distant-actor-inputs.json 和 delivery-distant-actor-recording.json。

实例构建变体：PrepareDistantActorCatalog 对生成的原材质资产设置 enableInstancing=true 并保存，避免只在运行时 clone 上开启导致构建strip。TownDistantActorView 提供 DrawForCamera(Camera)；专属 Editor 测试显式调用后 Camera.Render，使用隔离layer31、RenderTexture像素检查与LogAssert，实际触发GPU实例绘制。当前只已落测试代码，执行结果以统一Editor回归为准。

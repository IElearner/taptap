# 原生产物品后处理与共享场景SDK

本次直接执行冻结 `ProductionMotion.UpdateTools`、`ProductionObjectMotion.Phase/PhaseVisibility/Update/Restore` 和 `Buildings.Update` 内的原 `updatePhasePieces` 闭包。没有制作新动作、修改关键相位/工具挂点、改变物资所有权或把工件当成额外产出。

实际采用的分布是：**htBakery倒粉/空袋与接粉堆、htMill食材与包装、htVineyard剪刀刀口**；htIronSmithy风箱杆和htSaltWell摇柄还有原工具模型替换。Bakery没有原packageMotion，不能替它新增包装动作。

## 准备与证据

```sh
python3 Tools/prepare_production_object_assets.py --stage
../Toolchain/bin/lua Tools/check_production_object_recording.lua
../Toolchain/bin/lua Tools/check_production_object_live.lua
```

默认不带 `--stage` 只写 `.local-fixtures/`；stage才复制校验一致的原件及适配器到忽略的生成目录。当前闭包为1854份原依赖，834份模型的真实geometry数、151材质、284份Prefab/scene XML。枚举来自正式production banks、真实 `Assets.PropDefinition`、resolvedBuildings、实际矿藏shell、equipment tools/fixtures/states、rest/phase fixture、DiningPortions.Resources与选中AnimalModels.Pen/Mount/Led（含gait）。序列化在stations.buildings顶层但已不使用的旧prefab不作为正式入口。缺实际依赖会明确失败，不自动选相近模型。

生成资源：

| 文件 | Resources键/用途 |
| --- | --- |
| `LegacyProductionObjects.lua.txt` | `LegacyProductionObjects.lua`，共享SDK和原后处理 |
| `LegacyProductionObjectsData.json` | `LegacyProductionObjectsData`，原模型/材质/XML元数据 |
| `LegacyRooms.lua.txt` | `LegacyRooms.lua`，由独立room agent维护，此helper统一复制 |
| `Imported/production-object-assets.json` | Unity catalog生成输入，不是Unity生成完成证明 |

Unity须调用 `MerchantKnights.Editor.PrepareProductionObjectCatalog.Run()`，生成 `Resources/ProductionObjects/catalog`。普通模型材质保留原PBR；原ConstructionView先Clone再切DiffNormal的atlas用独立ConstructionAtlas.mat，GeometryMaterials与普通Materials分开，不修改共享原PBR材质。

Lua证据：`validation/production-object-recording.json`（真实原索引三条模型行为、3个工具bank的14个关键相位、复位、原Construction SDK/Light/增量重发）；`production-object-live-review.json`（原300档完整原phase函数与原后处理调用，权威world/actors/cargo不变）。真实档当前4项工件需要model/material override；原先80个工件节点继续通过原P.Frame显示，不因缺override而删除工件。

这些是源码、节点与格式证据。实际Unity画面、手/刀口/物品接触和全职业长时间表现仍由主任务统一录制复验，不能把Lua检查称为画面完成。

## 共享SDK契约

`Tools/production_object_recording.lua` 是生产、餐具、停放工具与room共享的节点SDK；不另建第二套SDK。

- `Configure(data)`：载入已核验的models/materials/prefabs。
- `WithSDK(fn)`：仅在调用期间安装资源、Material、Scene、常量与同步已存在资源回调；结束后恢复原全局/API。
- `CreateNode(name,parent)`、`CreateProp(prop,parent)`：后者执行原 `Assets.Prop`，不自造形状。
- `Adopt(record,prop,parent)`：保留已有record并附加原StaticModel/材质/子节点接口，`.node=self`兼容原originalPiece；只导出标量，不把这个环送Codec。
- `FindNode(key)`：找回同一个实际SDK节点，供共享工具/餐具所有权使用。
- Node支持原GetChild/GetComponents、CreateChild/CreateComponent、Clone、Remove/RemoveAllChildren、local/world变换及深度开关；Material.Clone/SetShaderParameter；StaticModelGroup实例；原ConstructionView所需CustomGeometry/GenerateTangents和Light。
- `ExportGraph(roots)`：扁平原节点图；`Geometry()`：独立增量MKG2；`ResetGeometry()`：新渲染器/读档重新发布首次几何。

Graph按node key索引，每row为：

```text
key, parentKey, name, prop, enabled
position[3], rotationXYZW[4], scale[3]
models[]: {model:<原资源路径>, materials:[{path,parameters,technique,vertexColor,cullMode}], castShadows}
lights[]: {type,color[3],range,brightness,castShadows,enabled}
geometryKeys[]: </OriginalSDK/...>原程序几何chunk地址
```

所有模型/材质仍指向原路径。SDK记录原CustomGeometry顶点，MKG2顶点保持该节点局部坐标，Unity把渲染器放在对应节点变换下。不会把原程序板材替换成自定义立方体或跳过楼板。

## Core与presentation胶水

在现有 `spatial_math.lua` 安装后加载SDK，Configure使用 `LegacyProductionObjectsData`。presentation新增SDK引用时的顺序：

1. 保留原 `production.Prepare(s)`，之后执行 `objects.Prepare(s)`。它保留view.motion并给现root/phase record添加SDK接口，执行原phase处理。
2. room的BeforeActors在此后桥接实际停放工具/餐具节点给当前state.buildings。
3. 在 `animate(id,...)` 内先完成原recordAttachments选择，再调用 `objects.Actor(a,p,records,id)`。
4. 返回的animation保留原 `attachments=records`，增加 `objectGraphs`；帧末增加 `productionObjects=objects.Frame(s)`。
5. Actor离开/死亡或原appearance被释放时调用 `objects.ReleaseActor(a)`，它走原Skinned.Release恢复原变体，只移除私有附件节点。

Actor结果按附件key索引：`{nodeKey,graph}`。附件record若有 `SourceNodeKey`（也兼容sourceNodeKey），SDK复用同一个实际停放/就餐节点，保持其key，离手不删除该节点。缺目标会报错，不偷偷再创建一份。Room显示端按SourceNodeKey隐藏停放副本，维持单一可见物权。

普通私有附件/工件没有模型或材质变化时不输出重复override；现有TownAttachments/TownWorkpieces继续承担原显示和变换。源函数按near-detail投影求值，Unity应用原有near/detail/可见性条件，不能让未加载的房屋额外显示室内物品。

## Runtime显示调用

`TownProductionObjectView.Bind(Resources.Load<TownProductionObjectCatalog>("ProductionObjects/catalog"),store)` 后，每帧：

```text
BeginFrame()
现有TownRigView.Apply / TownWorkpieces.Apply先完成原socket与工件变换
ApplyGraph(bindingKey, graph, nodeKey, actualExistingAnchor, anchoredRoot=true, replaceAnchorRenderers=true)
extras的anchor是房屋detail，anchoredRoot=false，replaceAnchorRenderers=false
ApplyGeometry(sharedGeometryBytes)
EndFrame()
```

已有附件anchor名来自原 `OriginalAttachment-{key}-{prop}`，已有工件来自 `OriginalWorkpiece-{prop}-{key}`；由Core提供实际Transform，不按坐标猜挂点。anchoredRoot=true忽略重复的SDK根local变换，保留已经应用的原socket/工件变换；子节点及模型保持原local变换。临时隐藏的原Renderer会在override结束后恢复；不会修改共享网格或原材质资产。

`Geometry()`读取后排空，**Core每帧只读取一次，把同一bytes交给生产和room的两个显示端**；不可各取一次导致第二个读到空流。C#会缓存未挂载chunk，近景后来出现时仍能接收首次几何。整个渲染器重建/读档时，在下一次完整Frame前ResetGeometry；正常显示期间不要每帧Reset。

已新增 `ProductionObjectRecordingTests` 两项：原倒料实际导入模型/显示检查、共享附件原节点与离手恢复检查。Unity执行结果由主任务补充；本工具任务没有启动Unity、commit或push。

原 `Assets.Box` 的 `Models/Box.mdl` 已从本机官方 UrhoX Data.pak 只读提取并通过原包资源checksum；与官方MIT上游1.7.1/1.7逐字节一致。原始1436B UMDL位于 ArtSource/EngineBuiltins，准备器仅换顶点声明为UMD2（1456B），全部vertex/index/geometry payload不变，manifest分别记原SHA与转换SHA。日常准备只依赖归档原件/许可，不依赖原引擎或网络。弓弦/钓线CLI原函数专项通过，实机画面另验。

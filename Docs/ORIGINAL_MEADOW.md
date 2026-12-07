# 原近景草地与河岸装饰

原 `Scene.updateView` 在资源Pump及重复pose提前返回之前，依次调用 `MeadowTufts.Update(s)` 与 `RiverMeadow.Update(s)`。两者此前未被正式Unity路径调用。新录制器直接执行这两个原模块，不复制摆放规则、不重新制作草形或网格。

## 输入与状态

原 `Environment.Create` 建立TreeWork、ParcelClip、StoneRoad并调用HeightView.Create/Environment.Update；原Update产生`meadowOccupied`。现有G已分别执行原HeightView和原Environment创建，所以录制器复用两份现存状态：

```lua
local frame = Meadow.Frame(s, G.Environment(s.world), G.FoliageEnvironment(s.world), G)
local bytes = Meadow.Geometry()
```

投影仅连接真实`heights/waterY/terrainMaterials`、`roads.tiles/builds`、`clip`、原`meadowOccupied/treeWork`，其scene是G相同Node/CustomGeometry接口的独立根，不进入G的terrain发布树。`OriginalNearMeadow/`为专用MKG2命名空间。树荫密度、地块避让、地形三角采样、原道路轮廓草带、花、岸石、芦苇及forms坐标全部由冻结模块计算。

必须先在当前world执行G.Terrain与G.Instances，再调用presentation Frame。Meadow.Frame应随每个真实presentation/camera settled帧调用，不能只在tick变化时调用。原函数分别每次最多处理一块，九环顺序不变，拖动不生成新块，原Q淡出/远处隐藏或删除不变。两个模块各自拥有原预算，不合并成新规则。

`M.Frame`按chunk key保留尚未消费的最新delta。多次Entry warming不会覆盖前几块；仅`M.Geometry()`取出后清空。`M.Reset()`用于替换renderer：保留原chunk历史，仅清发布队列并标记存活几何待全量重发。不得为普通显示帧重置。切换world清理旧pending。

## 资源准备与Unity胶水

```sh
python3 Tools/prepare_meadow_assets.py               # 只生成夹具
python3 Tools/prepare_meadow_assets.py --stage       # Root在导入窗口执行
../Toolchain/bin/lua Tools/check_meadow_recording.lua
../Toolchain/bin/lua Tools/check_meadow_shore_night.lua
```

15份原制作forms、3份材质、10项源输入逐份对冻结manifest核SHA；Resources为`LegacyMeadow.lua.txt`、`LegacyMeadowData.json`，原文件stage在Imported/Legacy。原Godot `.shader`保留原键与SHA，用明确`stagedPath=原名+'.source.txt'`存为文本，不能直接让Unity误编译。缺件明确失败。

独立C#/shader/test暂存在`.local-evidence/meadow-staging`：TownMeadowCatalog、TownMeadowView、PrepareMeadowCatalog、两个原unlit表达式shader及MeadowRecordingTests。Root复制对应Runtime/Editor/Tests目录并运行`PrepareMeadowCatalog.Run`，得到`Resources.Load<TownMeadowCatalog>("Meadow/catalog")`。TownMeadowView复用TownTerrainView，Bind预载真实3材质与纹理；Apply接frame与MKG2。没有额外Collider，装饰不能截获拾取。

原草卡材质是双面透明、不开深度写入；植物材质是双面不透明unlit，保留`COLOR * bank_atlas * meadow_light * .92`。岸石继续原DiffVCol/双面材质。两个图集原sidecar均sRGB=true、aniso8，Tufts clamp、Bank repeat。原Q在PNG仅一级时为MeadowVergeAtlas重建最多5级mip；现公共Unity texture importer的mip数量/anisotropy策略仍需与该限定核对，未用自造采样公式补齐。

## Night衔接

Meadow先更新，再把`Meadow.State()`作为`Night.Update`第三参。该投影保留原terrainMaterials/stoneRoads，同时暴露真实tuftMaterial/riverMaterials，让原`Atmosphere.Update`直接修改它们。MeadowView.Apply后再调用`ApplySourceParameters(night.terrainMaterials)`，从而使用原阴晴/夜间的实际grass_light/meadow_light，不重写颜色公式。

## 已有证据

- 正式seed17：9个tuft块、9个RiverMeadow块，89丛低草、163条道路草带、404886个原制作形状顶点；每模块每settled调用至多一块，drag零新增，Q淡出、远近回切、同world renderer重建、未消费warm累计均通过；权威快照不变。此开局河流尚未探索，没有拿它冒称岸石/芦苇可见证明。
- 原300人存档的真实已探索河岸：27块岸石、18丛芦苇、11簇花。控制展示时间/夜间参数后直接执行原Atmosphere.Update，两份草地材质接收到一致的实际原夜光参数；未改探索、资源、建筑或权威。该专项没有展示房间，不能据此宣称完整用餐夜景验收。
- `python3 Tools/delivery_meadow_cpu_compile.py`可复跑；需现有已编译项目引用，不包含在从空准备阶段。4份C#含Editor测试通过本机Unity2022实际managed引用的离线Roslyn编译。未启动Editor/GPU；Unity shader编译、实际近景与完整场景画面由Root统一验收。

机器证据见`validation/delivery-meadow-recording.json`、`delivery-meadow-shore-night.json`、`delivery-meadow-cpu-compile.json`。当前总准备合同42步、33份TextResources，完整从空链仍待统一复跑。

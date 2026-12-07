# 矿藏、桥梁与道路施工的原调用记录

此项补充独立的SDK记录/Unity显示层，不改规则、矿物数量、道路/桥梁状态或原造型函数。现阶段Lua闭环通过；Unity编译、Editor测试及可见画面由主任务统一复验，本文不提前标记通过。

## 原版调用与接入

`scheme1.Scene` 创建并刷新 `scheme1.Environment`。该模块的原 `showDeposit` 闭包决定探索、绑定建筑、数量、施工准备、距离和切开视图；`DepositView` 调用原 `CoalOutcrop` / `DepositOutcropGroups`，从原Blender烘焙Relief、保存的矿区归属与原坐标生成顶点。桥和施工由同模块的原 `roadView` 闭包调用 `ConstructionView.Block/EndBlocks`，使用原atlas、方向、标高、施工阶段和交付物。`reborn.Bridges` 保持原通行与水域数据。

`Tools/deposit_recording.lua` 用冻结闭包名取出原函数，直接执行它们；找不到闭包会明确失败。没有复制/改写它们的规则。正常铺路继续由现有terrain记录器负责；本适配器调用原 `KamStoneRoad.Update` 取得specials分类，只输出原桥梁和施工节点，不重复显示普通铺装。

SDK侧记录原CustomGeometry或原VertexBuffer/IndexBuffer数据，转换为现有MKG2布局。静态部分保留原Prefab层次开关、原模型地址、原材质/矿物tint和世界变换；Unity仍用既有UMD2导入器，不用新模型替代。原生共享buffer合批在此SDK代理中不启用，使用原模块支持的未合批Prefab路径；几何和节点选择保留，绘制批次数不声明相同。构建中产生的三角形来自原构造函数，切线生成属于SDK属性适配，不是重新设计施工形状。

所有MKG2名称以 `/OriginalDeposits/` 开始。`TownDepositView` 的独立子节点复用 `TownTerrainView`，与主terrain和preview对象字典分开；静态模型由独立 `TownDepositCatalog` 地址表加载。材质克隆按实例重复使用，矿物数量改变时更新原MatDiffColor，不按每个颜色无限缓存材质。

## 准备与统一验证

```sh
python3 Tools/prepare_deposit_recording.py --stage
../Toolchain/bin/lua Tools/check_deposit_recording.lua
```

准备工具先核验交接清单SHA256，再复制152份原XML/模型/纹理依赖（包括原施工atlas、石料与木板），生成54份解析XML的只读数据。默认不加 `--stage` 时只写本地夹具；加参数才更新忽略的Imported依赖、独立清单和Resources数据；纹理sidecar设置XML也按原件保留。任何已有不同的staged资产都会拒绝覆盖。

Unity由主任务运行 `MerchantKnights.Editor.PrepareDepositCatalog.Run()`；构建入口需要在打包前调用它。新增 `DepositRecordingTests` 包含原300人矿藏完整记录/导入显示与不变帧检查、原桥/施工夹具检查。原ConstructionView把其atlas从PBR切到DiffNormal，专属catalog相应材料按该调用选择LegacyConstructionNormal，复用LegacyLit光照并采样原RGB normal atlas；不修改公共terrain材质映射。

资源为 `Resources/LegacyDeposits.lua.txt`（适配器副本）与 `LegacyDepositsData.json`（原XML数据），两者是生成物，忽略规则由主任务统一维护，其Unity.meta应跟踪。不得把XML数据当成已经权属确认的公开素材清单。

## 共享glue

LuaAuthority只需保留适配器实例并执行：

```lua
__mk_deposits=(function() -- adapter text here
end)()
__mk_deposits.Configure(cjson.decode(originalParsedXmlJson))
local encoded=__mk_deposits.Frame(__mk_session.view,{distant=false,cutawayId=currentOriginalCutawayId})
local geometry=__mk_deposits.Geometry()
```

Frame返回原ExactSaveCodec格式的models/audit表，Geometry返回原始bytes。TownSession绑定 `Resources.Load<TownDepositCatalog>("Deposits/catalog")` 与现有store，解码Frame并调用 `TownDepositView.Apply(frame,geometry)`。`RequiredModels(frame)` 可用于提前异步加载。距离和cutaway参数应来自主场景原有选择，不能自行假定UI状态。

销毁旧TownDepositView并准备新renderer（包括读回同一个档）时，**在下一次Frame前调用 `__mk_deposits.Reset()`**。它只清空发布缓存，保留原只读world/节点图；下一帧重新发布全量。不要在仍正常显示的renderer上每帧调用Reset。正常不变帧只有8byte空MKG2。

## 已有证据与限制

`Docs/validation/deposit-recording.json` 记录：正式seed17开局按原探索可见性为0矿藏；原300人展示档为56矿藏view、36静态原模型和约9.2MB首次程序几何。记录前后原权威world/actors/cargo完全相同。不变帧不重复发送几何；同world重建renderer时重新发布全量且权威不变。

桥梁夹具先调用原 `Bridges.AddCrossing/Check` 创建真实原数据，再交给原Environment显示闭包：5个桥面格，施工phase2，以及2个实际原石料/木板模型。它是隔离的表现夹具，不能当成正式经营建桥或资源取得的玩法验收。原版不足之处不借此改动。

二进制与帧夹具放在忽略的 `.local-fixtures/`。Unity实际导入、构建、原引擎/Unity视觉对照、远景与cutaway组合及性能仍须分别验证；Lua数量/状态检查不代替这些项目。

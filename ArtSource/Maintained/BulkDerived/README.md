# BulkDerived：实际采用原 Urho 输入的独立可编辑维护包

**DERIVED_EDITABLE，不是恢复的原 Tripo/Blender 制作源。** 不读取 Unity 派生网格，不依赖 LegacyPrivate、Handoff 或历史备用包。原始制作源 94+6+7 在各自独立子包，本包不增加其数量。

SPECS/BINDINGS 精确映射 33 mobile、35 byBuilding、35 完整建筑 prefab。包含近景、实际 RiderLOD 与坐姿模型；建筑保留全部 XML 节点、父子关系、Transform、多件模型、原组件属性。Bakery/StoneWorks 按原 ProductionMotion.ApplyInterior 的三项替换展示，并同时保留原 prefab 依赖与 override 记录。

Editable/Models 为每个原 MDL 的派生场景；Editable/Buildings 为完整建筑集合，绝非只取 Structure 件。Original/assets 中原件只读；Editable/Materials 的 XML 是可编辑副本。Blender 材质节点仅预览，原 XML 是材质契约。所有图片为包内相对路径。

## 使用

先把本目录复制到日常工作区：

```sh
python3 maintenance-tools/native_editable_bulk_maintain.py verify
python3 maintenance-tools/native_editable_bulk_maintain.py workspace --output /新的工作区
```

查 BINDINGS.json 对应角色/building 的 model/assembly id，打开 Editable 下相应 .blend。修改 mesh 使用 Edit Mode，修改建筑节点使用对应 Node Empty 的局部 TRS。多个组件共享同一原 MDL 的 mesh 数据；若人为拆开且结果不同，导出会明确拒绝，须显式设计新资源。

```sh
python3 maintenance-tools/native_editable_bulk_maintain.py export-models --archive /工作区 --id model-ID --blender /Blender可执行文件 --output /外部候选
python3 maintenance-tools/native_editable_bulk_maintain.py export-buildings --archive /工作区 --id building-ID --blender /Blender可执行文件 --output /外部候选
```

不编辑的核验使用 roundtrip-models / roundtrip-buildings；create-* 仅用于重新生成派生场景（会覆盖选中 Editable 场景，请先留工作副本）。`--id` 可重复，不填则批量。一次 Blender、单线程 CPU。新候选不会自动替换运行资产。

## 已证实范围与边界

522 MDL 全部无修改逐字节往返；35 完整 XML 全部逐字节往返；557 场景搬到项目外独立打开，全部纹理包内相对，无外链库/自动脚本。41 个近景/坐姿骨架的 idle/walk 共 82 组合使用原 native_rig、原 key-time/track/channel 数值核验。全部模型 skin weights、骨名、inverse-bind、索引/LOD ranges 与其他未编辑原字节保留。

24 production bank 的 665 条实际 clip 绑定及原 UANI 已归档，但不是已经逐条烘焙/重新导出的 665 份动作证据。已找回的制作源关系见独立 AdoptionMap/Production/ActiveProduction。没有虚称原上游场景已找回。

支持保留拓扑的现有顶点位置、同一原顶点一致 UV、原材质 XML、完整建筑节点 TRS。拒绝拓扑增删、拆 UV、骨架重绑/权重更改、morph、新 topology modifier 与不能由 Urho TRS 表示的 shear。位置编辑保留原法线/切线，不自动重算；碰撞骨 bounds 仍保持原值。更大形变/拓扑/碰撞更改需明确扩充转换器。

骨骼动画编辑维护的既有入口以包内 SPECS 默认 idle/walk 为证据范围；未自动把全部原片段嵌入每份 Blender 场景。需要新增片段时，应以 BINDINGS 指明的原 UANI、现有精确保真导入流程生成并核验该片段，不用同名历史候选。

Blender 5.1.2；动作数值工作器需 numpy/scipy（原 native_rig 依赖）。完整指标见 Evidence/VALIDATION.json；这些是 CPU/维护证据，不替代运行 Unity 重导入或全游戏 GPU/平台验收。

# 当前采用模型与完整建筑的派生可编辑维护

`ArtSource/Maintained/BulkDerived` 是独立子包，明确标注 **DERIVED_FROM_VERIFIED_ORIGINAL_URHO_NOT_RECOVERED_AUTHORING_SOURCE**。原输入来自当前采用 MDL/UANI/XML/纹理，并逐件匹配 Git `RebuildSource/FrozenRuntime/manifest.json` 的原 SHA；没有读取 Unity 派生 mesh。它不把未交付的原 Tripo/建筑制作场景改称“已找回”。原 94+6+7 共 107 份制作源仍独立保留，本包不增加该数量。

绑定覆盖实际 `SkinnedActors.Definition` 的 33 mobile、35 byBuilding，以及 `resolvedBuildings` 的 35 座完整 prefab。远景采用 `AnimalModels.RiderLOD` 的实际三种骑乘 override，不收已经停用的三份旧 rider body-LOD。完整建筑保留原 XML 的全部节点、父子、局部 TRS、多件模型及其他组件原属性；不是只把旅馆 Structure 片段当整屋。

原 `ProductionMotion.ApplyInterior` 实际覆盖 Bakery 一件、StoneWorks 两件。场景展示对应采用模型，同时保留原 prefab 中的旧模型依赖与精确 override 记录。总计 522 份原 MDL：81 份角色近/远/坐姿模型，以及 438 份原 prefab 模型和 3 份实际替换模型；其原材质与纹理依赖一并保留。

已运行的 CPU 证据：

- 522 模型无修改导出全部与原 MDL 逐字节相同，原材质 XML 也逐字节相同。包含原 vertex/index buffers、geometry/LOD ranges、骨架、inverse-bind、weights 与未编辑元数据。
- 35 完整 prefab 的 475 节点、440 组件全部保留，XML 无修改导出逐字节相同。
- 包整体搬到项目外后，557 份 Blender 场景全部独立打开；全部图片为包内相对引用，无外链库、自动脚本或 GPU 渲染。
- 41 个近景/坐姿骨架的 idle/walk 共 82 组合，以原 native_rig、原 key-time/track/channel 对照通过。最大关节误差约 0.002975 mm / 0.001842°。
- 实际 Knight 顶点与完整旅馆的顶点/根 TRS 编辑控制通过：候选仅改一个原顶点的位置通道（本次各 3 字节差异），XML 仅改一个原根位置；其他骨骼/索引/LOD/组件原数据、源场景和当前运行资产不变。

正式清单与机器证据见包内 `MAINTENANCE_MANIFEST.json`、`Evidence/` 和 `Docs/validation/bulk-derived-editable.json`。这些是制作维护、CPU 与数值证据，不代替修改后的 Unity 重导入或完整游戏 GPU/平台验收。

日常先运行包内 `maintenance-tools/native_editable_bulk_maintain.py workspace --output /新工作区`，在新工作区打开 `Editable/Models` 或 `Editable/Buildings`。用 `BINDINGS.json` 查角色/职业/建筑对应 ID。导出候选使用 `export-models` 或 `export-buildings`，明确指定 ID、Blender 可执行文件及外部输出目录；不会自动覆盖当前运行资产。完整命令见包内 README。后续打开/修改/导出不依赖 LegacyPrivate、Handoff 或 3.25 GB 旧源包。

24 production bank 的 665 条当前 clip 绑定和原 UANI 已归档；**665 条并未全部烘焙进 Blender 或逐条重新导出验证**。原制作源关系仍由 AdoptionMap 逐项登记，不把上述 82 组合扩称为全部动作通过。全部其他环境、装备、工件等制作源维护也不能由本子包数量推断为完成。

当前转换器支持保留拓扑的顶点位置、一致 UV、原材质 XML 和建筑节点 TRS。拓扑增删、拆 UV、重绑/权重修改、morph、新 topology modifier、不可表示的 shear 有明确拒绝检查。位置编辑保留原法线/切线与骨碰撞 bounds，更大形变需要单独扩充对应通道。Blender 材质节点只是预览，原 XML 仍是材质契约。

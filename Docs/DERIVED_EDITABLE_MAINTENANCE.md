# 原 Urho 输入的派生可编辑维护入口

`ArtSource/Maintained/DerivedEditable/` 已落入新工程，明确标记 **derived-editable，不是恢复的原 Tripo/Blender 源**。输入是冻结原 MDL/UANI/XML/图像，未读取 Unity 派生网格；原上游输入缺口仍由 AdoptionMap 单列。

三类代表可直接独立维护：55 骨 utSerf（idle、carrier walk）、实际旅馆 Structure 建筑件、四材质 shears 工具。包保留 27 个原输入与依赖，37 个不可变输入/工具/规范文件，以及 3 份明确派生 Blender 场景和可编辑材质 XML。其初始工作区 SHA 与原输入 SHA 分开登记。

## 已运行的证据

- 完整包复制到项目外创建场景，再整体改路径；3 场景重新打开，全部图像仍为内部相对引用、无外链库，未执行嵌入脚本或渲染。
- 3 类 MDL 不作编辑的回写与原件 **逐字节相同**，包括原 vertex/index buffers、draw/LOD ranges、骨架/inverse-bind、碰撞及尾部元数据；材质 XML 默认往返也逐字节相同。
- 角色 idle/walk 保留原 UANI track 名、channels、时长及全部 key-time 网格，经原 native_rig 对照通过。最大关节误差约 0.000925 mm / 0.000075°。
- 各类在隔离副本中改动 1 个顶点；候选只改变原位置通道及全局 bounds，索引、骨架和其他原字节不变。原场景及当前运行资产未变。
- 改动可编辑材质 XML 后，候选与编辑副本字节相同，原 XML/MDL 不变。
- 增加顶点的拓扑改动被明确拒绝，未写出丢信息的候选。

机器证据在 `Docs/validation/derived-editable-validation.json`、`derived-editable-promotion.json` 和包内 `VALIDATION.json`。这些是 CPU/数值维护验证，未替代 Unity 重导入或 GPU 画面验收。

## 日常入口

```sh
python3 ArtSource/Maintained/DerivedEditable/maintenance-tools/native_editable_maintain.py verify
python3 ArtSource/Maintained/DerivedEditable/maintenance-tools/native_editable_maintain.py workspace --output /新的工作区
```

在新工作区打开 Editable 场景修改，再运行包内 `export` 写外部候选目录。完整命令和环境要求见该包 `README.md`。工作区不读取 LegacyPrivate、Handoff 或大备用包。

扩展新的原资产时，准备器支持显式资产根、冻结清单、当前选择 catalog 及 role/prop/building 选择：

```sh
python3 Tools/native_editable_authoring.py --prepare /新派生包 \
  --assets-root /已恢复Git冻结输入/LegacyPublish/assets \
  --inventory RebuildSource/FrozenRuntime/manifest.json \
  --catalog .local-fixtures/runtime-catalog.json --role utSerf
```

已实测将 assets-root 指向本包的 Original/assets，并使用 Git FrozenRuntime manifest，能准备独立角色包；不需要原 3.25 GB 源备份。该公开准备入口仅在采集新资产时读指定冻结输入；后续打开/修改/导出都仅消费小包内部依赖。

## 当前边界

当前支持现有拓扑的顶点位置、同一原顶点一致的 UV 和原引擎材质 XML；对象 Transform、拓扑增删、拆 UV 顶点、骨架重绑、skin weights、shape keys、新 topology modifier 等有明确拒绝检查。位置编辑保留原法线/切线，重算法线/切线尚未实现。材质节点只是编辑预览，不伪称与原引擎 shader 完全相同。

本 `DerivedEditable` 子包保留为 3 类代表的证据；其旧 `--building` 入口只取实际 prefab 第一个静态模型件。后续已用独立 `BulkDerived` 子包覆盖实际 33 角色、35 byBuilding 与 35 完整建筑层级，见 `Docs/BULK_DERIVED_EDITABLE_MAINTENANCE.md`；二者不混成原始制作源。原 94 源、Production 6 源及 ActiveProduction 7 源均作为原始制作源单独保留，派生工作区不增加其数量。维护转换未改当前采用动作、美术或 Assets，未提交或推送。

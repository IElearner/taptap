# Derived-editable：由已验证原 Urho 输入转换的维护工作区

**本目录不是找回的原 Tripo/Blender 制作源。** 原始上游来源缺口仍在 AdoptionMap 登记。本目录从原 Urho MDL/UANI/XML/图像直接转换，未读取 Unity Mesh；派生 `.blend` 的 Scene 自定义属性也写明 DERIVED_EDITABLE_FROM_VERIFIED_ORIGINAL_URHO。不会自动替换当前游戏资产。

## 当前可运行代表

- `actor-utSerf`：原 55 骨角色、原 skin weights / inverse-bind / 碰撞元数据，及原 idle / carrier walk 动作。
- `building-inn-structure`：实际采用旅馆原 Structure 静态建筑件；不是整套 35 建筑已恢复。
- `tool-shears`：原 4 材质剪刀工具网格；不是重做几何或新动画。

`Original/assets/` 保存 27 个冻结 SHA 原输入和依赖。`Editable/` 是明确派生的可编辑场景、原材质 XML 的编辑副本；可以整体移动。所有图像都是包内相对路径。Blender 中的材质节点只是 XML 的编辑预览，原 Urho XML 才是引擎材质合同，不能将 Principled 外观当成原游戏着色器验收。

## 日常修改

先复制为一个新的工作区（不需要 LegacyPrivate 或 3.25 GB 包）：

```sh
python3 maintenance-tools/native_editable_maintain.py verify
python3 maintenance-tools/native_editable_maintain.py workspace --output /新路径/美术工作区
```

在新工作区用 Blender 打开 `Editable/*.blend`。当前支持 Edit Mode 移动现有顶点、修改同一原顶点一致的 UV；也可编辑 `Editable/Materials/` 下的原引擎 XML 参数。对象 Transform、拓扑增删、拆 UV 顶点、骨架重绑、skin weights、shape keys 和新拓扑 modifier 尚无对应导出器，会明确拒绝。原法线/切线字节保留；为编辑后几何重新生成法线/切线仍需后续适配，不能称全功能 Blender exporter。

导出只写新候选目录，不覆盖原输入或游戏资产：

```sh
python3 maintenance-tools/native_editable_maintain.py export --id tool-shears --blender /绝对路径/Blender --output /新路径/候选输出
python3 maintenance-tools/native_editable_maintain.py export --id actor-utSerf --blender /绝对路径/Blender --numeric-python /数值venv/bin/python --output /新路径/角色候选
```

角色导出保留原 UANI track 名、channels、时长与 key-time 网格；通过原 native_rig 对照的数值报告会记录差异。`export` 允许未来有意修改动作后的候选差异；`roundtrip` 则要求与原参考对照通过。当前游戏未采用任何修改后的候选。材质 XML 输出与编辑副本逐字节相同，未把 Blender 着色节点擅自反推为另一套引擎参数。

测试环境 Blender 5.1.2 / numpy 2.0.2 / scipy 1.13.1。模型原封往返 MDL 字节完全相同，原材质 XML 字节相同；原 idle/walk 每个 key-time 骨骼数值对照通过。三类各做过隔离的单顶点编辑，回写只变原位置通道和全局 bounds；材质编辑副本导出、拓扑不支持的拒绝、整体移位后重新打开均已 CPU 验证。`VALIDATION.json` 提供精确数据。未启动 GPU，未做 Unity 重导入/画面验收，未把上游来源缺失涂成已恢复。

`verify` 校验原输入、转换工具和规范；Editable 是可修改工作区，其初始派生 SHA 单独列在 manifest.derivedWorkspaces 中，不冒充原件 SHA。创建/导出不依赖 Unity、原备用包或账户服务。未提交或推送。

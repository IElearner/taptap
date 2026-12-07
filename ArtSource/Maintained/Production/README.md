# 已采用生产动作制作源补包

本包独立保存 6 份原 Blender 场景，来自正式采用 manifest 的内容 SHA 字段，与冻结交接清单逐字节相符；不是按目录新旧或外观选稿。关联范围为 23 个生产 clips：锯木工作 1、武器木工工作/材料阶段 6、甲胄木工工作/材料阶段 6、石工作坊搬运/装卸 10。原有父目录的 94 份就餐/屋顶源清单保持原样，本包不混入其中。

包含 8 张精确原纹理、3 个原角色 MDL 输入、23 份正式 UANI 参考、4 份采用 manifest，以及原制作/转换脚本。MDL 是原工作流的输入/数值参考，未冒充 Blender 制作源。`relative-image-map.json` 只按场景实际图像路径的精确 assets 后缀映射，保留所有原 .blend 字节；维护工具打开时在内存重定向为相对路径。

已在项目外新路径独立核验全部文件，并 CPU 打开全部 6 个场景：无缺图、无外链库、未执行嵌入脚本、未渲染、未修改原件。每场景 1 个代表动作，共 6 个，经原 native_rig 的坐标基与 UANI writer，在原 key-time 网格重新导出并逐关节对照通过。最大误差约 0.000865 mm / 0.000239 度；未替换运行输出。仅 6 个代表动作经过重导出，不能据此声称 23 个 clips 全部重导出或 Unity 重导入通过。

## 独立维护

在本包根运行（Python 3；Blender 5.1.2；数值转换另需 numpy 2.0.2 / scipy 1.13.1）：

```sh
python3 maintenance-tools/maintain.py verify
python3 maintenance-tools/maintain.py open --blender /绝对路径/Blender --output /新路径/打开检查
python3 maintenance-tools/maintain.py convert --source 'LegacySource/docs/recovery/production-motion-v3/wood-actions-v4/htSawmill/work.blend' --blender /绝对路径/Blender --numeric-python /数值venv/bin/python --output /新路径/转换检查
python3 maintenance-tools/maintain.py workspace --source 'LegacySource/docs/recovery/production-motion-v3/wood-actions-v4/htSawmill/work.blend' --blender /绝对路径/Blender --output /新路径/编辑工作区
```

`workspace` 生成 Archive 与 Editable 两个子目录。Editable 场景的图像使用指向同工作区 Archive 的相对路径，可整体移动后打开；保存后已重新打开并核对几何、骨架及动作曲线指纹。请在 Editable 副本中修改，不覆盖包内原件。所有输出要求新工作区；所有入口先验证包内 SHA，不依赖 LegacyPrivate、备用包或 Unity。

## 精确边界

原早期 `woodcutter-blender-v1/author.py` 与 `early-playtest-v1/actor-motion/bake.py` 已从冻结 Handoff authoring-support 找回，原 SHA 与 handoff-files.json 相符；恢复证据见 MAINTENANCE_MANIFEST.json。现有源场景与原 native_rig 转换可独立维护，旧 author.py 的完整从零重建工作区未恢复。其余 20 个生产 bank、33 个基础角色网格、35 类建筑的制作源未由此补包证实完整，SOURCE_MAP.json 保留未完成状态。没有制作新动作、改变原曲线、提交、推送或授予新增公开分发许可。

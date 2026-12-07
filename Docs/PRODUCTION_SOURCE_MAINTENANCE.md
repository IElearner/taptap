# 已采用生产源维护补包

正式补包在 `ArtSource/Maintained/Production/`，拥有自己的 `MAINTENANCE_MANIFEST.json`、`SOURCE_MAP.json`、相对图像映射和独立维护工具。父目录原 94 份就餐/屋顶源清单未改，SHA256 为 `d5f9baed3485ca273222ce77536bddba883d30d68356d658b9171e60176076ce`。

这次找到的 6 份源由正式采用 manifest 的 `authoringSourceSHA256`、`stageSourceSHA256` 或 `cargoSourceSHA256` 与原交接清单内容 SHA 精确对应，补足此前仅查 `.blend` 路径字符串的漏项。来源分区同时对照原写出脚本及真实 Blender Action 名称：

| 原场景 | 正式动作范围 |
| --- | --- |
| wood-actions-v4/htSawmill/work.blend | work，1 clip |
| wood-actions-v5/htWeaponWorkshop/work.blend | plane_haft / plane_shaft / plane_stave，3 clips |
| wood-actions-v5/htWeaponWorkshop/stages/work.blend | roughHaft / greenStave 材料阶段，3 clips |
| wood-actions-v5/htArmorWorkshop/work.blend | stitch_leather / bind_shield，2 clips |
| wood-actions-v5/htArmorWorkshop/stages/work.blend | stitchedFront / leatherArmor / sawnBlank / woodenShield 阶段，4 clips |
| stone-station-v4/cargo.blend | 输入/输出/工位装卸/负重搬运，10 clips |

共关联 23 clips，来自 4 个正式生产 bank。包内含 8 张原纹理、3 个原角色 MDL 输入、23 份正式 UANI 数值参考和 4 份采用 manifest；原文件逐份核对冻结 SHA。MDL 保留为原制作工作流输入及对照，未被算作 Blender 制作源。

## 已运行验证

- 67 个包内文件完整性校验通过，原 6 份 `.blend` 字节不变。
- 将整个包复制到项目外新路径，仅使用包内工具和依赖打开 6 份场景：全部图像可解析、无外链库、禁用嵌入脚本、无渲染。
- 每场景选择其原写出脚本命名的 1 个 Action，共 6 个代表动作，按原 UANI 全部 key-time 采样，经原 `native_rig.py` 坐标基及 writer 重导出并逐关节对照通过。最大位置误差 0.000865 mm、旋转误差 0.000239°；未替换运行输出，未声称 Unity 重导入通过。
- 6 个 `workspace` 可编辑副本保存后重新打开，几何/骨架/曲线指纹保持；将工作区整体改路径后，再次 CPU 打开全部 6 份副本，图像均为内部相对引用且存在。

机器证据：`Docs/validation/production-maintained-promotion.json`、`production-maintained-relocation.json`、`production-editable-relocation.json`。正式包自身保留精简的 `OPEN_VALIDATION.json`、`CONVERSION_VALIDATION.json`、`EDITABLE_VALIDATION.json`，日常维护不需要原备用包。

## 维护入口与边界

```sh
python3 ArtSource/Maintained/Production/maintenance-tools/maintain.py verify
```

打开、生成可编辑工作区与数值转换的完整命令见子包 `README.md`。原件保持不可覆盖，所有输出写到另一个新目录。

原早期 `woodcutter-blender-v1/author.py` 和所需 `bake.py` 已从冻结 Handoff authoring-support 找回并核对原 SHA（清单追加，原 6 份场景及原 94 份父清单均不变）。现有原场景可编辑、原数值转换入口可独立运行；旧脚本从零重建工作区未恢复。23 个关联 clips 中只重导出了 6 个代表动作，其余 20 个正式生产 bank、33 类基础角色网格、35 类建筑的完整制作链仍未由此补包证实。没有将 Unity 网格、同名工作稿或历史候选冒充采用制作源。未修改 Assets、运行规则或动作；未启动 GPU、提交或推送。

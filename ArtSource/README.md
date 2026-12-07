# 正式素材维护

最终日常美术修改从本目录的正式制作源继续，不依赖3.25GB历史备用压缩包。运行模型与可编辑源分别维护，不能把转换后的Unity网格当作已补齐制作源。

现有四屋顶Editable保留；新增`Maintained/`正式维护包，纳入94份已确认源（含同4屋顶，非另加94类素材）及相对依赖。94/94已独立CPU打开，4个角色代表源原数值重导出通过；10条缺源及全游戏源覆盖、修改后的正式再导入仍未完成。被用户否决的旅店屋顶不在采用列表；旅店继续使用 inn-counter-v1。

- `Maintained/`：独立源/依赖、SHA与采用映射、LFS规则、无旧备用包的验证/工作副本/候选转换入口；见其README。
- `Editable/`：用 Blender 5.1.2 打开；纹理已内嵌，并在重新打开后验证网格与骨骼绑定数据未变。
- `Original/`：按原目录保留的制作源和依赖，哈希与已校验交接清单一致。修改使用 Editable 副本。
- `source-integrity.json`：原文件与可编辑副本的独立哈希、打开验证及覆盖状态。
- `../Docs/art-source-selection.json`：采用依据与运行资源对应关系，不能按文件名最大版本选稿。

制作源放在 Unity `Assets` 外，避免 Unity 自动调用旧 Blender 隐式转换。现行运行模型/动画经项目内的 UMD2/UANI/XML 转换器导入；制作源修改后的正式导出入口和回归还未全部完成，不把“能打开”当作“完整维护流程已验收”。

旧四屋顶恢复入口仍是 `python3 Tools/prepare_art_sources.py`。新增 Maintained 是独立维护包；在其目录运行 `python3 maintenance-tools/maintain.py verify`，按README创建可移动工作副本，无需旧备用包。当前新增包尚待最终Git/LFS提交，不能把工作树落地称为已经推送。

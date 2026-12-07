# 正式采用制作源维护包

本包纳入94份明确被采用的原制作场景：49份汤匙用餐循环、40份站坐转换、1份最终Serf用餐源、4栋屋顶。不是全游戏制作源，也不是新增94种独立美术；4屋顶与现有上级Original/Editable重复，是为保证本包独立维护而保留的原件。

468项原件/运行参照/维护工具约336.4MB，406份二进制由LFS管理。全部原blend、纹理及运行参照保留原SHA；`LegacySource/assets`下的MDL/UANI是数值参照或输入，不能冒充可编辑制作源。没有收取旧Markdown章节、账号配置、凭据或完整SDK。

- `MAINTENANCE_MANIFEST.json`：每份来源、SHA、采用字段对应、用途、10条精确缺源，以及验证范围。
- `relative-image-map.json`：从blend原存储路径得出的精确纹理映射。补齐的3张真实素材为ServedFood/WorkshopColor/WorkshopNormal；没有猜同名文件或造替代图。
- `OPEN_VALIDATION.json`：Blender5.1.2后台CPU1线程打开94/94；禁止读取LegacyPrivate、Handoff、旧staging及网络，外链库/未解析图片均为0，不保存原件、不渲染。
- `export-profiles.json`：90个角色源的原模型/原动作/时长对应。4个代表源已用原native_rig数值读写器校验，见CONVERSION_VALIDATION；其余86个转换尚未验证。4屋顶仅完成独立打开，原始历史导出脚本保留但不自动执行。
- `PUBLICATION.json`：当前用户授权范围、原项目代码许可保留与敏感信息检查边界。没有把所有美术自动改授同一代码许可。

## 无旧备用包的日常入口

在本目录执行；Blender应使用正规本机5.1.2，数值环境固定numpy2.0.2/scipy1.13.1。所有路径来自本包，正常维护无需3.25GB备用包、Maker账号或网络。

```sh
python3 maintenance-tools/maintain.py verify
python3 maintenance-tools/maintain.py open --blender /path/to/Blender --output /fresh/open-check
python3 maintenance-tools/maintain.py workspace \
  --source LegacySource/docs/recovery/dining-repair-v1/spoon/utButcher/dine/cycle.blend \
  --blender /path/to/Blender --output /fresh/artist-workspace
python3 maintenance-tools/maintain.py convert \
  --source LegacySource/docs/recovery/dining-repair-v1/spoon/utButcher/dine/cycle.blend \
  --blender /path/to/Blender --numeric-python /path/to/pinned-venv/bin/python \
  --output /fresh/native-candidate
```

`workspace`复制有界维护包，在独立Editable下保存已改成相对纹理路径的新工作副本，再重开并验证几何/骨架/动作指纹不变；不覆盖本包或上级Editable。已实测移动式副本在同时禁止读取原正式包和所有旧源根时仍可独立打开。使用者从这个工作副本继续编辑。

`convert`当前是原场景的保真重导出检查：打开已序列化动作并按原UANI的完整关键时间集采样（不按Blender显示FPS降采样），以原坐标基变换和原写入器生成候选ANI。它不运行author.py重构场景，不替换任何正式运行文件。4个代表验证最大误差为0.003289mm/0.000731度；新字节并非原文件逐字节相同。当前转换只产生ANI候选，尚未自动同步远景静态姿态帧与正式动作registry。编辑后的正式再导入仍需另做回归，不把这4项当90项或全游戏完成。

## 尚缺10条原件

六职业utMiller/utBrineDrawer/utWorksClerk/utTanner/utTownOfficer/utVintner的relaxed-actions/actions.blend，以及htCoalMine/htGoldMine/htIronMine/htQuarry建筑源。精确路径与运行关联保存在manifest。检索已验证交接包及本机现有游戏目录未找回这些路径；同职业用餐稿、矿工作业稿不是它们的原件，不擅自替代。没有从运行网格重造blend来关闭缺口。

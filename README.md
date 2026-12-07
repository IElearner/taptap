# 商人与骑士·新生 — Unity 迁移

这是现有 v1.2.29 / 20261206.02 游戏的迁移工程，目前尚未成为可玩的完整移植。
规则与现有动作、美术、交互保持原有行为，验收阶段见 `Docs/acceptance-state.json`。

开发编辑器：Apple Silicon Unity **2022.3.62f1c1**（由官方区域下载链接取得）。
当前依赖版本锁在 `UnityProject/Packages/`；最终版本仍需通过真实素材、Mac 和 WebGL 构建验证。

## 已迁入的第一批代码

- `MerchantKnights.Core` 无 UnityEngine 依赖。
- `ExactSaveCodec` 读取 `kam-lua-exact-2` 和 `exact-1`，保留 Int64、Double 位模式、数字键及空表。
- `SimulationClock` 保持正式 1×/2× 与旧 2×/4× 的步进映射和帧时间截断。
- `Tools/save_oracle.lua` 使用冻结原版代码生成对照，包含正式开局、100 tick 和原 300 人存档。

这些检查尚不代表 C# 已迁入完整模拟，也不代表 Unity 的 300 人回归通过。

## 本地验证

先准备 Git、Git LFS、Lua 5.4 与对应 Unity 编辑器，恢复独立的 `LegacyPrivate` 原版资料。

```sh
python3 Tools/prepare_baseline.py
python3 Tools/prepare_native_authority.py
python3 Tools/prepare_asset_probes.py
python3 Tools/prepare_calibration.py
python3 Tools/prepare_visual_calibration.py
python3 Tools/prepare_town_assets.py
python3 Tools/convert_road_shader.py
lua Tools/prepare_geometry_oracle.lua
lua Tools/prepare_restore_oracle.lua
"$UNITY_EDITOR" -batchmode -nographics -projectPath "$PWD/UnityProject" \
  -runTests -testPlatform EditMode -testResults "$PWD/.local-evidence/core-tests.xml" \
  -logFile "$PWD/.local-evidence/core-tests.log"
python3 Tools/prepare_baseline.py --verify-csharp
```

先建立 `.local-evidence` 目录。`UNITY_EDITOR` 指向编辑器可执行文件。
`prepare_baseline.py --help` 可覆盖原版、制作源和 Lua 路径。
本地存档与测试材料位于忽略的 `.local-fixtures`，不上传个人存档、认证文件或私密交接文档。

## 许可与来源

原项目为 AGPL-3.0-only；迁移保持此许可，不因重写 C# 变更原许可。
旧第三方记录在 `Docs/LEGACY_THIRD_PARTY_NOTICES.md`，素材来源与采用范围仍须逐项记录。
完整历史制作源和运行基线位于仓库外，只读保留。正式采用的可编辑副本逐批归入 `ArtSource/`；当前四栋屋顶的场景已经内嵌纹理并通过重新打开及网格/绑定校验，整体覆盖和修改后的导出回归仍未完成。

原权威规则阶段性采用原生 Lua 5.4.8 后端。原 sim.Game 和完整 NativeSession 的世界/角色/货物均已在 Unity Editor、实际 Mac 程序与实际浏览器的 WebGL/IL2CPP 构建验证 seed17 的 100 tick 状态；全模式、长期经营及 300 人游戏回归仍在进行。解释器为 MIT，原游戏规则继续遵循 AGPL。原生库和规则资源由上述准备脚本从固定来源生成，生成物不提交。

当前 30 项 Editor 检测已分轮通过，包含实时城镇100 tick的状态对照、二进制地形传输、按需目录、双代存档损坏恢复及原版保存/读档后继续推进对照。最近整轮29/30，定位到原版读档会递增寻路缓存版本后，改用原版 Persistence.Write/Read 做完整恢复基线，针对性复验通过。原寻路缓存版本与缓存键的差异不等于资源、路径坐标或人物状态差异，不修改原版恢复规则来消除它。

`Assets/Game/Scenes/Town.unity` 已接入正式开局的4建筑、9人物、原版地形和动作选择逻辑，100 tick集成离屏截图位于项目外 `Captures/Town`。锁屏不影响代码开发、批处理检查和这些程序内的离屏渲染。界面、完整环境/职业表现、旧引擎视觉对照及最终验收仍未完成，不能把这个场景当成完整交付。

正式采用目录已转换35类建筑、68种角色配置、2103段动作。目录只保存资源地址，按当前场景请求具体模型/纹理/动作；原版远景烘焙帧仍完整保留在归档中，未宣称LOD已经验收。地形执行原 HeightView 和 KamStoneRoad 逻辑，并通过有版本的二进制流交给C#显示；原引擎浮点与GPU画面对照仍须继续。

`Tools/export_legacy_catalog.lua` 运行冻结的正式选择逻辑，`Tools/audit_runtime_catalog.py` 追踪其 XML 依赖，结果在 `.local-fixtures/runtime-asset-map.json`，摘要在 `Docs/validation/catalog-dependencies.json`。当前覆盖建筑/人物/生产/屋顶/外观/矿点目录，UI、地形及其余动态入口仍需继续补齐，不能称为全游戏资源闭包已经完成。

用户最新发布约定：整体迁移与必要验收全部完成后才一次性推送远端，标记迁移初代版本；阶段工作只做本地提交。

本地开发检查更新：32 项 Editor 整组测试通过，原版主菜单另有 2 项检查通过；已生成 Mac 开发构建并在实际 Player 中通过正式开局 100 tick 检查。原版 300 人测试城镇已在 Unity 载入 118 栋建筑、300 名居民并运行 10 tick，拒绝覆盖个人存档。它不是长期稳定经营或零死亡荣誉验收。菜单复用冻结 Lua 与 123 份原有 UI 资源，桌面/手机离屏画面已生成；完整游戏 HUD、环境、生产交互、视觉与性能验收仍在迁移。

补充资源准备命令：`python3 Tools/prepare_ui_assets.py`、`python3 Tools/prepare_review_save.py`。`MerchantKnights.Editor.BuildTownPlayer.Mac` 生成本地开发构建；普通入口为原版菜单，`--town-check=/绝对路径/result.json` 为隔离检查入口，不写个人存档。阶段代码只在本地提交，整体迁移和必需验收完成前不推送。

环境接入后整组 Editor 检查为 35/35 通过。冻结 Environment/CropFields/CropGrowth 生成正式开局 13 个、300 人城镇 388 个可见树木/树桩/葡萄/麦田实例，原版田地地面与建筑接触阴影已接入；地质矿层、桥与道路施工外观、草丛、树冠遮挡和 LOD 仍待迁移。Mac 开发构建的通过记录早于这批环境变化，需在后续构建复验。

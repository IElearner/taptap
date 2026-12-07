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

当前 Editor 检测 22 项通过，包括原版人物位置/朝向计算的读取接口、读取插值/暂停帧不改变权威状态，以及此前存档、时钟、模型、蒙皮、动画、材质和建筑节点检查。实际 Unity 模型标定截图位于项目外 `Captures/Calibration`，画面一致性尚未验收；内部兼容性场景不是完整游戏。

`Tools/export_legacy_catalog.lua` 运行冻结的正式选择逻辑，`Tools/audit_runtime_catalog.py` 追踪其 XML 依赖，结果在 `.local-fixtures/runtime-asset-map.json`，摘要在 `Docs/validation/catalog-dependencies.json`。当前覆盖建筑/人物/生产/屋顶/外观/矿点目录，UI、地形及其余动态入口仍需继续补齐，不能称为全游戏资源闭包已经完成。

用户最新发布约定：整体迁移与必要验收全部完成后才一次性推送远端，标记迁移初代版本；阶段工作只做本地提交。

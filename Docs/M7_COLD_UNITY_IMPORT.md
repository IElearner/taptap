# M7：无 Library 的 Unity 冷导入待执行步骤

已完成的 CLI 证据固定于 `0c78ac3692e53fb0d8b7da83979675d5f46b1519`：真正本地 clone、460 个 LFS 原件逐 SHA 验证、42/42 准备、33 个文本资源、独立 94+6 制作源包 verify。对应 clone 记录在 `.local-evidence/M7-current-clone.txt`，`Library` 仍不存在。后续 SDK heldtool、环境修正、mesh LOD 等工作未自动包含在这次固定版本证明中。

以下命令只供 root 在新 checkpoint 后、释放 GPU 时串行执行。本轮未运行 Unity 导入/测试/构建，不能标记 M7 Unity 通过。先由 Git 同步新 checkpoint，而非从主工作区复制代码、`.local-fixtures`、Imported、Resources、Library 或 Unity 缓存。

## 当前独立克隆（2026-12-08）

提交 `3a16bcea79c08ce77cf22a243ce16c6880801bc6` 的真实独立 Git clone 已完成：3,616 个 LFS 实物逐 SHA256 验证、OS 禁止读取原 Game/LegacyPrivate/Handoff 后，仅使用克隆中 FrozenRuntime 归档恢复原输入，42/42 准备步骤通过。结束时 `Library` 不存在。证据 `validation/latest-clean-clone.json`；本地路径记录 `.local-evidence/latest-clean-clone.txt`。后续着色和测试修正仍须通过 Git 提交同步，不复制主库生成产物。此项只证明源码与资产可独立重建；冷 Unity 导入、完整测试和构建尚未执行。

当前机器所有 Unity 命令需加 `-upmIpcPath Upm-mk-migration`，连接官方已安装 JS PackageManager server；不使用已知会挂起的原生 UPM 启动路径。下方早期 checkpoint 证明保留为历史，不代表最新版本。

## 更新固定版本

只在新 clone 中操作，本地 `origin` 仍指向 Game 源仓库；不改源仓库配置、不推送、不访问旧 GitHub main。先审阅 clone 的证据输出差异并归档；当前 clone 的三个报告文件属于可重建报告，切换后仍需重新跑 42 步。

```sh
# 在新 clone 的 Game 内；final_checkpoint 为 root 新建的完整提交 SHA。
git fetch origin "$final_checkpoint"
GIT_LFS_SKIP_SMUDGE=1 git checkout --detach "$final_checkpoint"
git lfs fetch origin "$final_checkpoint"
git lfs install --local --skip-smudge
git lfs checkout
git lfs fsck --objects HEAD
python3 Tools/delivery_prepare.py --prepare --output ../M7-final-preparation.json
```

不能只依赖 `git lfs checkout` 的 exit 0：本轮初次曾 exit 0 却输出未安装、留下全部指针。必须重新核对 `git lfs ls-files --json` 中的每个 oid 与磁盘文件 SHA256，且磁盘不是 LFS pointer。若更新需要覆盖已修改报告，由 root 在证据归档后处理，或创建另一个唯一 CleanRebuild clone，避免默默丢弃修改。

## Unity 导入合同

固定编辑器为 `2022.3.62f1c1 (b0109b07edb8)`，安装入口：
`/Users/juandanluo/Applications/Unity/Hub/Editor/2022.3.62f1c1/Unity.app/Contents/MacOS/Unity`。

`PrepareTownCatalog.Run` 已级联 Deposits、ProductionObjects、Mounted、DistantActors、SourceEffects、Night、MoneyHouse、后处理、IBL、Meadow；它不调用 OriginalUI 或 calibration。因此除主 catalog 外，仍须调用这两项入口。IBL 编辑器导入需要刚在本 clone 第 27 步生成的 `.local-evidence/visual-ibl-staging/OriginalDaySpecular.<platform>.ktx.bytes`；不能复制主工程已经生成的 cube asset。导入器使用真实平台支持分支，最终资源名 `VisualEnvironment/DaySpecularHDR`。

GPU 释放后在 clone 内将路径绑定到当前 clone，逐条串行运行，任一步失败即停止：

```sh
set -e
unity_editor='/Users/juandanluo/Applications/Unity/Hub/Editor/2022.3.62f1c1/Unity.app/Contents/MacOS/Unity'
clone_game="$PWD"
job_reports="$PWD/../M7-UnityReports"
mkdir -p "$job_reports"
"$unity_editor" -batchmode -upmIpcPath Upm-mk-migration -projectPath "$clone_game/UnityProject" -executeMethod MerchantKnights.Editor.PrepareTownCatalog.Run -quit -logFile "$job_reports/01-cold-town-import.log"
"$unity_editor" -batchmode -upmIpcPath Upm-mk-migration -projectPath "$clone_game/UnityProject" -executeMethod MerchantKnights.Editor.PrepareOriginalUi.Run -quit -logFile "$job_reports/02-original-ui.log"
"$unity_editor" -batchmode -upmIpcPath Upm-mk-migration -projectPath "$clone_game/UnityProject" -executeMethod MerchantKnights.Editor.UrhoXmlAssets.PrepareCalibration -quit -logFile "$job_reports/03-calibration.log"
"$unity_editor" -batchmode -upmIpcPath Upm-mk-migration -projectPath "$clone_game/UnityProject" -runTests -testPlatform EditMode -testResults "$job_reports/04-all-editmode.xml" -logFile "$job_reports/04-all-editmode.log"
"$unity_editor" -batchmode -upmIpcPath Upm-mk-migration -projectPath "$clone_game/UnityProject" -executeMethod MerchantKnights.Editor.BuildTownPlayer.Mac -quit -logFile "$job_reports/05-mac-build.log"
```

测试命令不加 `-quit`，由测试 runner 完成后退出。不加 `-nographics`：shader、Camera.Render、导入平台实际格式都属于这次冷导入验证范围。必须确认机器上没有主工程 Editor/Player/native 参考并发占 GPU；进程结束后检查 exit code、XML 失败/忽略数量和 shader/资源错误，不能只检查 catalog 数量日志。

## 通过条件与剩余边界

先记录导入前 Library 不存在、新 commit/LFS 校验通过、42 步完整成功。完成后检查全部 catalog、材质贴图、原 MDL/UANI 与新 LOD metadata、实际 shader 编译、无 Unity 错编译的 Godot 原 `.shader`（应 `.shader.source.txt`）以及原始资源 provenance。必须实际执行所有 EditMode 测试；原件数目与离线 Roslyn 编译不能代替它们。

Mac build 写到新 clone 旁的 `Builds/MacTownIntegration.app`，不覆盖主工程 Player。Player 正式交互、各职业近景/远景、读档、UI、动作与环境仍需在 GPU 窗口实际运行，不能因为本地构建成功自动标记视觉/真机/上传通过。官方原 UrhoX RenderTarget 参考现已实际读回 PNG；受控屠夫配对发现了直射 BRDF 差异，正在按原公式修复。该受控模型图不能代替完整原场景与 Player 的画面验收。

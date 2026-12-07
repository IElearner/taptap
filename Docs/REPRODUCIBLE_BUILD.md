# 本地准备与可复现交付

本轮只迁移并保持原游戏行为。以下入口不调用 Unity、Blender、Maker、Git 推送或下载。当前准备通过不代表完整迁移或发布验收通过。

## 一键准备

在 `Game/` 内运行：

```sh
export PATH="$(cd ../Toolchain/bin && pwd):$PATH"
python3 Tools/delivery_prepare.py             # 只核验，不生成运行输入
python3 Tools/delivery_prepare.py --prepare   # 核验后按顺序运行14个现有准备工具
python3 Tools/delivery_audit.py --release     # 发布门槛尚未满足时明确返回非零
python3 Tools/delivery_history.py            # 本机历史扫描；缺历史对象返回2
```

必须保持 `Game/`、`LegacyPrivate/`、`Toolchain/` 为同级目录；现有工具有固定相对路径。当前自动准备支持 macOS arm64。不得设置 `PYTHONOPTIMIZE`。缺件、哈希差异或任一步失败都会停止；日志留在 `.local-evidence/delivery/`。一键入口不会运行制作源打包工具，不会重做美术或动作。

`--prepare` 会重建忽略的 Lua bundle、动态库、Imported/Calibration 运行输入和隔离测试夹具，并运行现有道路着色器转换器；该转换器会更新已跟踪的着色器和转换证据。完成后审查工作区差异，不能在其他任务同时修改这些输出时运行。

| 必需输入 | 来源与核验 | 分发/缺口 |
| --- | --- | --- |
| Unity 工程代码、ProjectSettings、Lua54 C源码 | 当前 Git；Lua 源码逐文件对照 `lua54-source.json` | 游戏代码维持 AGPL-3.0-only；Lua 5.4.8 保留 MIT 声明 |
| 精确编辑器 | `2022.3.62f1c1 (b0109b07edb8)`，Apple Silicon | 需要合法 Unity 安装与许可；准备工具不激活/启动编辑器 |
| Unity 包 | `Packages/manifest.json` + `packages-lock.json` | 33个直接依赖固定版本；包注册站或已填充本地缓存仍必需 |
| Lua oracle 解释器 | `../Toolchain/bin/lua`，5.4.8 | Toolchain 不在 Git；可从正式 Lua 源码构建，不能替用 LuaJIT/5.1 |
| 原版发布目录 | `../LegacyPrivate/LegacyPublish/` | 388项冻结文件先核验；完整 assets 还须与独立交接清单相符 |
| 测试 JSON 适配器 | `../LegacyPrivate/BackupBundle/LegacySource/tests/campaign-v1/json.lua` | 来自原版，按 TRANSFER_MANIFEST 哈希核验，不可省略 |
| 完整素材完整性清单 | `../LegacyPrivate/BackupBundle/TRANSFER_MANIFEST.json` | 来自已验证交接包；哈希证明完整性，不证明公开分发权 |
| 原生库编译器 | Apple Command Line Tools 的 `clang` | `prepare_native_authority.py` 从跟踪的 Lua54 与 C ABI wrapper 重建 macOS dylib，无需复制现成动态库 |
| 当前采用制作源 | `ArtSource/` 与14份LFS二进制 | 首次本地 checkout 须恢复实际LFS对象；不可把指针当模型/纹理 |

运行输入生成顺序由 `delivery_prepare.py` 统一维护：基线 → 原生权威 → 导入探针/校准 → **原目录导出与依赖审计** → 城镇/UI/300人展示档 → 道路着色器 → 地形/恢复/行走oracle。原 README 的分散命令未列出的 catalog 导出和依赖审计，实际是城镇准备的前置步骤。没有回退到占位素材或跳过失败资源的路径。

## 已有证据与待完成门槛

- `validation/delivery-audit.json`：工作区预检、冻结源码/额外JSON、包锁、Unity.meta、LFS工作文件、敏感内容启发式与制作源覆盖。
- `validation/delivery-snapshot.json`：当前跟踪及未忽略文件的**隔离工作区快照**，从无生成目录/夹具开始，完整14步准备成功；记录工具哈希与生成bundle哈希。没有启动Unity。它含尚未提交改动，不能称为最终commit的干净checkout。
- `validation/delivery-failure-smoke.json`：隔离快照缺少Lua解释器源文件时返回失败，0个生成步骤执行。
- `validation/delivery-history.json`：本机可用历史对象的敏感内容扫描，只输出文件名/类型。部分克隆缺少1280个对象；扫描不请求下载，不能证明远端全部历史清白。

最终仍须在整体代码冻结/本地提交后，以该提交创建全新本地checkout，恢复LFS实际对象和上述独立原件，运行准备、Unity导入、完整Editor测试、Mac构建与实际Player回归。Unity首次导入生成树后还需复核序列化GUID引用稳定性。每个非生成Assets文件和目录的 `.meta` 均应随代码提交，当前新增 `.meta` 尚需进入最终本地提交。

## 制作源独立打开与公开分发

当前 `ArtSource` 只有四栋屋顶的Editable场景及对应Original依赖，18个文件哈希核验通过。此前记录为 Blender 5.1.2 纹理内嵌后重新打开通过；本轮没有启动 Blender，也未重新确认打开。Editable 使用嵌入纹理；Original 保留相对路径与共享纹理目录，移动时必须一起保留。修改后正式导出/再导入流程尚未验收。

建筑保留的底层/室内、人物/骨架/动作、道具/工具/机器、地形/环境、UI/字体/音频的正式制作源覆盖仍未形成完整对应。四份屋顶场景不能当作全游戏可编辑源交付。

工作区与已存在历史对象未发现当前高置信凭据模式，忽略规则排除了 LegacyPrivate、用户存档夹具、生成的原版Lua/素材、录屏与认证文件。该扫描不等于人工私密章节审查或资产许可审查。`MIGRATION_HANDOFF.md` 与 `requirements-ledger.json` 存在私密资料/凭据变量的引用词，应按公开文档范围复核；报告没有复制凭据值。

公开 Git 现有 ArtSource 的二进制来源完整性已登记，但素材、第三方字体/纹理/音效、Tripo来源及衍生代码的逐项公开再分发依据未形成完整清单。AGPL游戏代码许可、用户授权本地迁移、已知哈希及素材曾用于游戏，都不能替代每个原件的公开再分发证据。Lua原版保留的闭源引擎SDK不纳入新仓库。尚未完成权属核对和历史私密内容审查前，不推送。最终发布、平台上线和真机状态另外分项验收。

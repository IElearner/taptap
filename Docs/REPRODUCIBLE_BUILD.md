# 本地准备与可复现交付

本轮只迁移并保持原游戏行为。以下入口不调用 Unity、Blender、Maker 或Git推送。原IBL缺件仅从固定官方公开URL下载，严格校验预登记CRC/大小/SHA；不访问账号或凭据。当前准备通过不代表完整迁移或发布验收通过。

## 一键准备

在 `Game/` 内运行：

```sh
export PATH="$(cd ../Toolchain/bin && pwd):$PATH"
python3 Tools/delivery_prepare.py             # 只核验，不生成运行输入
python3 Tools/delivery_prepare.py --prepare --isolated  # 在当前工作文件隔离副本内执行当前42步，原Assets不变
python3 Tools/delivery_prepare.py --prepare   # 直接准备当前工程；会写本地生成资源，勿与运行中Editor并发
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
| 原引擎资源包 | 本机官方UrhoX engine-res1.36 Res.pak，SHA固定；用于原夜景preset及后处理审计 | 原SDK需合法安装，准备前预检；原包/源码不公开复制。IBL两平台纹理与XML从固定公开URL恢复到ignored staging，公开Git只保存入口/校验 |
| 原生库编译器 | Apple Command Line Tools 的 `clang` | `prepare_native_authority.py` 从跟踪的 Lua54 与 C ABI wrapper 重建 macOS dylib，无需复制现成动态库 |
| 当前采用制作源 | `ArtSource/Original`、`Editable`、`Maintained` 与引擎原件 | 首次本地 checkout 须恢复实际LFS对象；不可把指针当模型/纹理 |

运行输入生成顺序由 `delivery_inputs.py` 的明确合约统一维护：基线 → 原生权威/建筑动作bundle → 导入探针/校准 → **原目录导出与依赖审计** → 城镇（含正式施工near/boundNear及节点变换）/UI/300人展示档 → 道路着色器 → 地形/恢复/行走oracle → 矿藏Lua/XML/独立catalog输入（`prepare_deposit_recording.py --stage`）→ 原矿藏/桥/施工夹具 → 生产Object/room共享SDK + Mounted/ActorLines + 原Distant静态帧与原ReadyPose近景资源屏障准备及专项CLI → 原SourceEffects资源与PoseTransitions脚本 → Night/MoneyHouse资源与适配器 → 后处理/原IBL离线准备 → 原MeadowTufts/RiverMeadow近景草带/岸石闭包与原Night联动CLI → 对应专项CLI → 七组当前Editor正式模式源码/生成bundle对照 → 最终输入核验。原 README 的分散命令未列出的 catalog 导出和依赖审计，实际是城镇准备的前置步骤。没有回退到占位素材或跳过失败资源的路径。

当前新增原远景闭包约925MB，所有资源仅做原件核验与复制。原 Assets.Box 依赖已从本机官方UrhoX Data.pak提取并核验，与MIT上游1.7.1/1.7逐字节一致，归档于ArtSource/EngineBuiltins。它不是LegacyTransfer清单项，准备器单独校验原件/许可和UMDL→UMD2声明转换，原顶点/索引/几何尾部不变。该闭包不依赖本机SDK，原完整归档保留供审计。

## 已有证据与待完成门槛

- `validation/delivery-audit.json`：工作区预检、冻结源码/额外JSON、包锁、Unity.meta、LFS工作文件、敏感内容启发式与制作源覆盖。
- `validation/delivery-snapshot.json`：当前跟踪及未忽略文件的**隔离工作区快照**，从无生成目录/夹具开始，此前18步准备成功（尚不包含后增 production/room/mounted/lines/distant 的当前42步合约，不能据此宣称新链已通过）；记录工具哈希与生成bundle哈希。没有启动Unity。它含尚未提交改动，不能称为最终commit的干净checkout。新入口只复制当前可公开工作文件及实际LFS内容，不复制.git、config、hooks、ignored缓存或凭据；生成目录和夹具从空开始。
- `validation/delivery-ready-inputs.json`：逐份核验当前Editor测试的非Unity输入，当前合约包含33份Resources文件、生成Lua语法、所有staged源哈希、38份near/boundNear施工配置、建筑节点变换、桥梁夹具与七组正式模式检查点。
- `validation/delivery-failure-smoke.json`：隔离副本缺少必需生成器时在执行0个生成步骤前失败；缺少新建筑动作bundle时最终输入核验失败。
- `validation/delivery-current-contract-smoke.json`：当前42步/33资源合约的隔离prepared-view验证；仅将最新Tools适配器复制到一次性副本，9项包括正常输入、缺姿态过渡Resource、篡改原特效SHA、篡改原environmentLOD模型、缺NightQuality、MoneyHouse适配器篡改、原shader缺/错stagedPath与恢复检查，全部通过。没有生成真实Assets，也不代替42步从空准备。
- `validation/delivery-history.json`：本机可用历史对象的敏感内容扫描，只输出文件名/类型。部分克隆缺少1280个对象；扫描不请求下载，不能证明远端全部历史清白。

最终仍须在整体代码冻结/本地提交后，以该提交创建全新本地checkout，恢复LFS实际对象和上述独立原件，运行准备、Unity导入、完整Editor测试、Mac构建与实际Player回归。准备链不会启动Unity，Unity专用生成工作仍需执行 `PrepareTownCatalog.Run`、`PrepareOriginalUi.Run`、`PrepareDepositCatalog.Run`、`PrepareProductionObjectCatalog.Run`、`PrepareMountedCatalog.Run`、`PrepareDistantActorCatalog.Run`、`UrhoXmlAssets.PrepareCalibration`、`PrepareLegacyVisualPostProcess.Run`、`PrepareMeadowCatalog.Run`；分别生成Town/OriginalUI/Deposits/ProductionObjects/Mounted/DistantActors catalog、prefab/material及校准对象。不会把这些Unity输出登记为脚本已生成。Unity首次导入生成树后还需复核序列化GUID引用稳定性。每个非生成Assets文件和目录的 `.meta` 均应随代码提交，当前新增 `.meta` 尚需进入最终本地提交。

## 制作源独立打开与公开分发

当前正式维护包 `ArtSource/Maintained` 纳入94份有采用对应的原blend及468项输入/工具，约336.4MB，406份二进制受LFS管理。包括49份汤匙用餐循环、40份站坐转换、1份最终Serf用餐源、4栋屋顶；四屋顶为包独立性保留，与上级Original/Editable重复。原件哈希保持不变，详细清单与10条缺失原始路径在 `MAINTENANCE_MANIFEST.json`。

Blender5.1.2以CPU后台单线程打开94/94，在操作系统拒绝访问LegacyPrivate、Handoff、旧staging及网络的条件下，外链库与未解析图片均为0。独立工作副本还能在禁止读取正式包后重开，保持原几何/骨架/动作指纹。4个代表动作按原UANI关键时间和原native_rig坐标/读写器重导出，数值最大误差0.003289mm/0.000731度；其余86个角色profile与屋顶正式再导出尚未验收，编辑后的运行再导入及远景帧同步尚未完成。见维护包README与 `delivery-art-maintained-open.json`、`delivery-art-maintained-conversions.json`、`delivery-art-editable-workspace.json`。

维护包不依赖3.25GB历史备用包；自身的相对路径打开、工作副本、候选ANI转换入口在 `maintenance-tools/maintain.py`。完整游戏仍缺角色relaxed-actions六条、矿建筑四条已知源，且其他主要素材类别未形成完整可编辑源闭环。运行MDL/UANI仅为原参照，不能计作可编辑源。

工作区与已存在历史对象未发现当前高置信凭据模式，忽略规则排除了 LegacyPrivate、用户存档夹具、生成的原版Lua/素材、录屏与认证文件。该扫描不等于人工私密章节审查或资产许可审查。`MIGRATION_HANDOFF.md` 与 `requirements-ledger.json` 存在私密资料/凭据变量的引用词，应按公开文档范围复核；报告没有复制凭据值。

正式维护包按当前用户指令纳入已采用项目源，保留原权利声明与具体来源；未发现已审计清单中的具体限制证据。此记录不构成所有第三方素材的独立权属认证，也不把美术统一改授AGPL。引擎Box原件及参考源码另保留MIT许可；闭源引擎SDK不纳入仓库。最终公开推送仍按整体迁移完成后的用户指令执行，平台上线和真机状态另行验收。

ReadyPose近景链、SourceEffects与PoseTransitions均已纳入当前合约。environmentLOD按原Environment.Create的实际覆盖顺序导出，最终输入核验逐项核对22组@far:模型/材质。当前42步完整隔离准备尚未重跑；真实Assets与最新Tools可能在统一stage前存在明确差异，隔离prepared-view烟测不宣称真实工作区已同步。

后处理输出为tone-mapped linear，由现有presenter编码一次。原IBL最终目标为 `Imported/Resources/VisualEnvironment/DaySpecularHDR.asset`，Resource名 `VisualEnvironment/DaySpecularHDR`；Importer显式选择已确认的平台原件后生成，不把staging或导入成功当作原Mac shader分支已经确认。原件/生成纹理保持ignored，SDK素材公开分发权尚未核定。详见 `LEGACY_VISUAL_PIPELINE.md`。

原Godot风格.shader输入按manifest显式stagedPath存为`.shader.source.txt`，保留原键与SHA；不让Unity误编译。缺映射、绕路映射、旧原.shader残留都会失败。正式Unity移植shader另在Runtime维护。Meadow原15forms/3材质/10输入闭包与一块/九环/drag不生成/淡出/读档重发详见`ORIGINAL_MEADOW.md`。

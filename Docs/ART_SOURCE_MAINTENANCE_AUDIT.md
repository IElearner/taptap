# 正式采用制作源追溯与安全归档

本次只做文件、索引和原制作脚本的静态追溯，不运行 Blender、不修改模型/动作、不执行旧制作脚本或发布工具。现有 `ArtSource/Editable` 与所有二进制保持原样。

## 实际结果

`Tools/delivery_art_audit.py` 从已执行冻结选择逻辑的 `.local-fixtures/runtime-catalog.json`、已准备的城镇/UI资源记录、正式 `production-motion-v3/index.json` 和其中哈希匹配的选中manifest开始，追溯明确的制作源字段。不会按文件名最大版本或同名目录选稿。

- 交接资料实际存在 **632份 `.blend`**；并非632份都已采用。
- 正式索引中找到 **104条明确源路径**；**94份存在且与原交接清单哈希一致**，包括现有4份屋顶与90份就餐源。10条原件缺失，逐项保留在报告中。
- 4205个当前已准备运行文件中，246个有明确源字段关系；该数字包括角色模型/动画等关联，不能理解为246份独立制作源。其余文件没有因此被补成可编辑源。
- 正式生产索引覆盖24种建筑；其中17种找到静态导出脚本/候选场景线索。**候选线索不等于最终采用源已确认**，不会被安全归档工具自动纳入。没有证据时不以同名旧稿替代正式版本。
- 静态记录50份原导出/辅助脚本、158条资源路径字面量，其中125条未在静态候选位置解析到文件。部分可能是脚本生成物或动态根目录；需要继续分类，不能把125条全部当必需缺件，也不能宣称可独立重导出。

已明确缺失的原件是 `art-source/occupation-characters-v1/tripo/processed/` 下 utMiller、utBrineDrawer、utWorksClerk、utTanner、utTownOfficer、utVintner 六职业的 `relaxed-actions/actions.blend`，以及 `art-source/interiors-v1/architecture/` 下 htCoalMine、htGoldMine、htIronMine、htQuarry 四份场景。现有运行网格可继续运行，但不冒充这些制作原件。完整清单在机器报告中。

## 可执行入口

```sh
python3 Tools/delivery_art_audit.py
python3 Tools/delivery_art_archive.py                    # 只生成归档计划
python3 Tools/delivery_art_archive.py --apply \
  --destination .local-evidence/delivery-art-maintenance \
  --output Docs/validation/delivery-art-archive-result.json
python3 Tools/delivery_art_verify.py .local-evidence/delivery-art-maintenance
```

安全归档仅复制明确引用、原交接清单存在且SHA256匹配的原件，以及对应原制作脚本、已解析依赖和运行纹理/输入。运行输入明确标记为依赖，不能当成制作源。所有文件保留内容哈希。工具先检查全部目标；任何已有不同文件会拒绝整个操作，不覆盖Editable，也不写入现有ArtSource或UnityProject。`--source 原路径` 可重复传入以归档一个已证实子集。缺失源不伪造、不静默标成完整覆盖。

本机已在忽略的 `.local-evidence/delivery-art-maintenance/` 生成维护候选副本：94份制作源，连同依赖共461个文件，329277693字节。源、脚本和依赖哈希逐份核验；另用临时目标验证了“已存在不同文件时拒绝覆盖”。副本内有独立 `MAINTENANCE_MANIFEST.json`；`delivery_art_verify.py` 仅凭副本与自身清单已核验461文件，不读取BackupBundle。文件完整性证据在 `delivery-art-independent-files.json`。这份有界副本脱离备用包保留了这些已证实原件和所列依赖，**尚未证明可独立打开或重新导出**，不能替代整体制作源维护验收。

归档根下的 `LegacySource/docs/` 保存原件与脚本，`LegacySource/assets/` 放其明确运行输入/纹理，便于后续把原脚本相对根迁移到独立维护目录。不会自动执行脚本；原脚本可能重新构造场景、覆盖运行输出或依赖旧根目录，应在独立转换工作区适配后再运行。

## 下一步维护与证据

1. 对明确缺失的10份原件先定位历史原工程/独立源备份，不重制外观来替代。
2. 对24条正式生产索引逐条补齐“正式输出SHA256 → 对应冻结制作源SHA256 → 原导出入口”关系；报告中17条候选线索提供定位入口，未确认前保持候选状态。
3. 对已归档场景只做独立打开验证，检查内部纹理路径、外链库、字体和插件；当前脚本静态检查无法读取未打开 `.blend` 内的这些关系。现有4屋顶的旧独立打开证据单独有效，本次没有重验。
4. 原脚本的动态 `exec`、`sys.path`、环境变量和库依赖在报告中逐行登记。梳理未解析的配置/生成物，补齐必要依赖后，才对正式输出做保真再导出回归。没有把“能复制/有脚本”等同“修改后能完整重导入”。

机器报告为 `Docs/validation/delivery-art-selection.json`：每源关联索引指针、哈希、运行文件、纹理上下文、导出脚本候选，以及未覆盖运行文件和未采用/未确认的其余制作源。`delivery-art-archive-plan.json` 与 `delivery-art-archive-result.json` 是计划与本地副本清单；`delivery-art-archive-smoke.json` 是拒绝覆盖检查。

本次针对已采用源的本地维护属于现有用户授权范围。没有发现需要把所有未知资产权属一律当作禁止使用的证据，也没有授予新的公开再分发许可。每源保留具体权属证据字段；若后续找到明确第三方限制，按该素材精确登记。Git公开范围仍由最终审查决定；本次没有提交或推送。

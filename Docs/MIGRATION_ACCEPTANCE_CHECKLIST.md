# Unity 迁移最终验收清单

本清单保留历史检查及 2026-12-08 的本地运行证据。**整体验收未通过，不可据此发布或推送。** 后续构建结果必须用新报告补充；历史失败记录保留。每份报告的版本和实测范围见对应条目。

## 已通过或已完成的有限范围

| 项目 | 实际证据 | 验收边界 |
|---|---|---|
| Git/LFS 冷恢复 | [latest-clean-clone.json](validation/latest-clean-clone.json)：3616 LFS 对象实物 SHA 无误；自含冻结输入恢复、原源读取被 OS 拒绝、未复制主工程生成素材/Library。后续 Git 同步及自身重新生成见 [latest-clean-clone-ui.json](validation/latest-clean-clone-ui.json)、[latest-cold-test-checkpoint.json](validation/latest-cold-test-checkpoint.json)。 | 历史 M7 `0c78ac3` 的42步结果只适用于该版本；当前合同为44生成/校验命令加最终 verifier，共45步，不能用旧42步替代当前验收。官方工具/SDK、Unity 包注册表或缓存仍是显式前置。 |
| 冷 Editor 回归 | 初次无 Library 导入后，仅 Git 同步至当前代码。session28771 的 `04-all-editmode.xml`：92总、91过、1失败、0跳过，1095.65秒；缺 `Tools/held_tool_visibility_fixture.lua`。checkpoint `1c2be30` 补纳后 session67918 单项1/1通过，39.69秒。见 [latest-cold-suite-resolved.json](validation/latest-cold-suite-resolved.json)。 | **92项跨两轮通过**；没有一次完整92/92成功运行。原XML已逐字节归档为 [full92](validation/editor-evidence/cold-clone-full92.xml) 与 [held rerun](validation/editor-evidence/cold-clone-held-tool-rerun.xml)。修复为交付输入补纳，没有为此改运行行为。 |
| Editor 测试源输入合同 | [delivery-editor-fixture-contract.json](validation/delivery-editor-fixture-contract.json)：静态 Tool 文件读取必须声明、存在且已受 Git 跟踪；缺件、仅本机未跟踪、新未声明引用反例通过。 | 只扫描字面量 Tool 路径；动态生成 fixture 由现有 preparation manifest 管理，不宣称任意动态文件读取都能静态发现。 |
| 冻结重建输入包 | [delivery-frozen-input-plan.json](validation/delivery-frozen-input-plan.json)：42748运行素材、311冻结 Lua、必要 JSON adapter/许可证/过滤清单，共43063项、2943426304原始字节；[delivery-frozen-input-negative.json](validation/delivery-frozen-input-negative.json) 负向恢复通过。 | 重建输入不是最终 Unity 包内容；不含632历史 blend、私密设计或凭据。官方 SDK 资源仍按单独公开下载/本机校验合同处理，不冒称项目原创。 |
| 制作源维护 | [REPRODUCIBLE_BUILD.md](REPRODUCIBLE_BUILD.md)、[PRODUCTION_SOURCE_MAINTENANCE.md](PRODUCTION_SOURCE_MAINTENANCE.md)：Maintained 父包94 selected blends；独立 Production 子包另6份，不能把二者混算为父包100份。 | 不等于632历史源全部维护完毕，也不等于每个已用运行模型都追回原作者工程；缺失源/依赖继续保留精确映射。DerivedEditable 属派生维护入口，不能冒称找回原 blend。 |
| 正式300人挑战 M6B | [gameplay-formal300-final-audit.json](validation/gameplay-formal300-final-audit.json)：实际 New0→300，240平民/60民兵、零历史人类死亡、五组12人4×3、稳定203920 ticks、每人两次真实餐食、实际两代119MB存档/恢复及+250tick。 | 原始严格 raw 比较仍有原同tick拆除退款两条记录顺序差异；物理状态/RNG/actors/cargo等相等。明确是带原记录顺序非确定性说明的通过。Unity 性能/UI/平台另验。 |
| 新手征服 | [gameplay-conquest-novice-final-audit.json](validation/gameplay-conquest-novice-final-audit.json)：真实 New0血缘、391900tick NativeSave/Read续行、586070胜利、596070战后终态；source/bundle产物严格字节相同。 | 不是未间断单VM声明；原Read衍生字段差异仍保留。原确认缺陷适配器、Codec容量、仓库marker均明确登记。不能推出普通/大师胜利通过。 |
| 展示传输/数值回归 | [delivery-projection-binary-unity-regression.json](validation/delivery-projection-binary-unity-regression.json)、[delivery-presentation-binary-fast.json](validation/delivery-presentation-binary-fast.json)、[delivery-native-float32-contract.json](validation/delivery-native-float32-contract.json)。真实表逐位、MKG2、边界拒绝及正式源码哈希有证据；当前冷套件覆盖相关 Editor 测试。 | 未裁字段/降频；保存 ExactCodec 和冻结规则不改。CPU微基准不等于新 Player FPS。私测固定 hashseed 不属于生产。 |
| Mac IL2CPP 前置 | [delivery-il2cpp-preflight.json](validation/delivery-il2cpp-preflight.json)：精确版本 arm64 CLI、模板齐全；真实 C++17/IL2CPP头文件/CoreFoundation 编译链接执行通过。 | Bee 默认 locator 为空，IL2CPP自身 SDK getter能识别CLT；随后独立克隆完整ARM64 IL2CPP Release已实际成功，见 `cold-clone-il2cpp-build.json`；此行的最小C++检查仍仅是前置证据。不能把最小C++成功写成IL2CPP Player已通过。 |

## 动画与画面：实际完成量及未通过范围

| 证据 | 已实际执行/看过 | 不成立的扩大结论 |
|---|---|---|
| 实际300人 Player 职业快照 | [player-professions-sol-visual-review.json](validation/player-professions-sol-visual-review.json)：62case、5580frames，实际16role/43clip；31张原分辨率人工查看。 | 不是33角色全动作，也不是全部工作、战斗、死亡、骑乘循环通过。旧工具可见性缺口修复后须看最新实际 Player。 |
| 原动作 presentation QA matrix | [animation-matrix-complete-render.json](validation/animation-matrix-complete-render.json)：388case/3880PNG、双yaw与5phase；源定义范围33角色/35建筑/24生产bank。所有原UANI显式加载。 | fixture不建立合法权威世界；矩阵标记die时可能选择原fallback，不能当死亡覆盖。单次Editor强制骨骼刷新不能代替Player普通刷新。 |
| 完整图像人工抽查 | [base-role-sol-visual-review.json](validation/base-role-sol-visual-review.json)：42图、19平民walk对；[production-matrix-sol-visual-review.json](validation/production-matrix-sol-visual-review.json)：40图、22建筑/12角色。 | 未看完全部388case或全部phase；部分截图早于direct BRDF修复，不能据此判断最终颜色。 |
| 修正后的 source queue transfer | [transfer-source-queue-sol-visual-review.json](validation/transfer-source-queue-sol-visual-review.json)：78case/780PNG实际渲染；每case phase02/yaw150及额外视角共85原图人工查看；原NativeInterior queue、timer6/完成回调和Scene take映射。 | 未逐图查看780帧/所有端点交接。Mill等接触仍遮挡；Swine无猪；马槽交粮不证明groom。无合法物流/导航血缘声明。 |
| field actor-only | `Captures/AnimationMatrixFieldActorOnly/result.json`：5case/50PNG实际Camera.Render。 | 外壳隔离只检查人物动作，不证明原场景地面、家具、工具的完整接触。 |
| 原引擎/Unity 受控颜色对照 | [native-render-target-capture.json](validation/native-render-target-capture.json) 已有真实Butcher PNG且读到像素；[controlled-native-residual.json](validation/controlled-native-residual.json) 修正后平均linear RGB比约[.9990,.9958,.9969]；[controlled-native-rgba8-residual.json](validation/controlled-native-rgba8-residual.json) 保留边缘/量化残差。 | 不是整套原Scene/所有材质/全天候IBL/Player色彩完全通过。早期0宽读回和退出校验失败记录保留，不能全部涂成成功。 |

保留失败：首178case/1780PNG fixture漏加载动画导致147case各phase相同；旧35collectOutput未按原Scene映射take；中间78 transfer尚缺原workflowActor产品过滤。这些历史批次不是最终动作验收证据。当前78 source-queue批次纠正了展示输入，不能反向使旧图有效。

仍待：groom/Swine实际目标与完整work循环、遮挡工位手/刀口/商品接触、所有blend/端点交接、实际骑乘战斗/死亡、post-bone弓弦/钓线/粒子及餐具唯一物权的连续Player画面；不能仅凭源函数执行或PNG总数判通过。

## 当前验收范围和剩余项

用户于2026-12-08明确调整：征服模式不必先打通，和平模式达到300人即可。和平300门槛已通过，既有更强M6证据保留；普通/大师未完成状态保留，不再作为本轮验收阻塞，也不宣称已经通关。原有征服功能不删除。

- 独立克隆正式IL2CPP构建成功；随后修正QA不兼容内存查询及官方Mac平台Architecture设置，实际4个主/插件MachO均ARM64。见 [构建证据](validation/cold-clone-il2cpp-build.json)。
- 最新实际Release为25.768FPS、median32.55ms、p9554.34ms，较上一正确Mono构建提升2.095倍，仍高于初始33.3ms预算。见 [实测记录](validation/mac-il2cpp-performance-checkpoint.json)。
- 最新1280×720普通HUD两分钟录像1208帧，7房屋/12房屋切换；1600原版tick后完整world/actors/cargo独立对照一致。视频和原始数据在`Captures/PlayerIl2CppReleaseAcceptanceRerun`。
- 用户指出真实Swine画面中猪与栏杆穿模。原版Pens硬编码移动轨迹不考虑增长后的身体包围范围；正在按实际采用几何确认碰撞并修正展示避让，不改饲料/成长/领走机制。此项尚未修复验证。
- 真实工作完整循环、groom接触、骨骼后处理弓弦/钓线等仍在实录核验。图片总数或源函数已执行不能替代视觉验收。
- TapTap/微信/Steam及非Mac真机尚未实测，作为后续平台工作明确列出；本轮基础交付要求为Unity和本地Mac可玩。
- 最终仓库内容、许可证/外部SDK边界、一次性GitHub推送和初代发布仍待本地必需项收尾。


## 2026-12-08 本地复查

- 编辑器完整回归 99/99 通过，覆盖到猪与猪的避让。之后合入的工位修正通过了房间专项回归、12,000 帧 CPU 检查和 Mac 实录。独立克隆在工位修正后和显示缓存更新后重跑 45 步，已通过。更新后的无图形完整 Editor 回归有 98 项通过。需实际读像素的一项在启用 Metal 的回归中通过，同批含解码测试共 7 项通过。最新组合版本的完整图形回归仍待执行。[完整回归](validation/editmode-99-pre-worker-clearance.json) · [专项回归](validation/editmode-worker-clearance-focused.json) · [旧版克隆准备](validation/stables-clean-clone-preparation-45.json) · [本轮克隆准备与 Metal 回归](validation/mac-current-test-checkpoint.json)
- 猪栏先对照原版几何确认了木栏相交，再修正路线。实际回放发现新增工位交叉后，避让覆盖了原喂食工作区和槽边动作。更新后的 600 帧录制抽查原问题帧，完整世界与原版推进 560 步一致。两份导航输出已从原模型独立重生。[运行证据](validation/swine-worker-fixed-actual-player.json) · [生成核对](validation/swine-worker-reproduction.json)
- 马厩牵出路线的原版门板相交已在 Mac 复拍检查；120 步独立回放完整世界一致。栏内刷洗的是原年龄 0 的幼马，体型系数 0.5，外面牵出的成年马系数 1。原成年马的鼻口与牵引者后脑接触仍有单独记录。[过门实录](validation/stables-fixed-actual-player-review.json) · [体型](validation/stables-size-source-check.json) · [原接触](validation/stables-own-handler-head-contact-cpu.json)
- 冻结 SDK 的材质默认排序为 128，修正迁移排序后 Mac 已看到石路、雨线、窗灯和门灯。雾天场景的完整状态对照已过，近景雾感的画面对照仍有限。[石路和环境](validation/source-order-live-player-review.json)
- 300 人正常 HUD 的两分钟录像有 1,198 帧，涵盖 7 与 12 栋建筑两个镜头范围。完整世界与原版推进 1,602 步一致。矿点、桥和施工道路显示缓存更新后，同条件无录制测量平均从 23.97 提升至 29.68 FPS，p95 从 58.33 降至 47.38 毫秒。更新后的 Mac 版本完成 480 步独立原版世界对照。p95 仍高于 33.3 毫秒初始目标。[Mac 基线](validation/mac-local-migration-review.json) · [缓存对照](validation/deposit-transform-exact-regression.json) · [更新后实测](validation/mac-deposit-cache-review.json)
- Mac 版复拍面包娘揉面和搬运工提桶行走，两段各 180 帧。抽查画面可见面包娘站在台边和搬运工摆腿，两段合计 120 步完整世界对照通过。[实录与源对照](validation/mac-deposit-cache-review.json)

- 调度优化只对源寻路已证明双向连通的道路中心点延迟路线计算。600 步回放的完整世界、角色、货物逐字节一致，122 条延迟路线另由原寻路独立确认。300 人展示档、存档恢复及七个正式开局探针通过。四项历史机制夹具在原版和迁移版复现了相同错误。[路线与状态对照](validation/gameplay-mobile-road-deferral.json) · [正式开局和历史夹具](validation/gameplay-mobile-road-deferral-regression.json)

## 建议暂存与排除

精确文件及快照SHA见 [delivery-final-stage-candidates.json](validation/delivery-final-stage-candidates.json)。分为本轮合同/清单、稳定可复核的QA工具与证据；这是建议清单，没有执行git add/commit/push。其他代理的战役实验、生成场景与原生SDK素材由Root按各自报告另审，不使用通配符全量暂存。

**严禁纳入正式代码/素材：** 早期未证实的 `Tools/delivery_deposit_transform_recording.lua` 缓存候选、`.local-evidence/deposit-transform-staging`、私测固定hashseed wrapper、原cube/SDK私有缓存、旧Library/Imported/Resources复制品。失败证据可明确标记后保留，候选代码不能借诊断报告进入正式运行链。

# Unity 迁移最终验收清单

本清单是 2026-12-08 本地 checkpoint `1c2be30` 的证据快照。**整体验收未通过，不可据此发布或推送。** 后续构建结果必须用新报告补充；历史失败记录保留。这里没有启动 Unity、GPU 或新的性能基准。

## 已通过或已完成的有限范围

| 项目 | 实际证据 | 验收边界 |
|---|---|---|
| Git/LFS 冷恢复 | [latest-clean-clone.json](validation/latest-clean-clone.json)：3616 LFS 对象实物 SHA 无误；自含冻结输入恢复、原源读取被 OS 拒绝、未复制主工程生成素材/Library。后续 Git 同步及自身重新生成见 [latest-clean-clone-ui.json](validation/latest-clean-clone-ui.json)、[latest-cold-test-checkpoint.json](validation/latest-cold-test-checkpoint.json)。 | 历史 M7 `0c78ac3` 的42步结果只适用于该版本；当前合同为43生成/校验命令加最终 verifier，共44步，不能用旧42步替代当前验收。官方工具/SDK、Unity 包注册表或缓存仍是显式前置。 |
| 冷 Editor 回归 | 初次无 Library 导入后，仅 Git 同步至当前代码。session28771 的 `04-all-editmode.xml`：92总、91过、1失败、0跳过，1095.65秒；缺 `Tools/held_tool_visibility_fixture.lua`。checkpoint `1c2be30` 补纳后 session67918 单项1/1通过，39.69秒。见 [latest-cold-suite-resolved.json](validation/latest-cold-suite-resolved.json)。 | **92项跨两轮通过**；没有一次完整92/92成功运行。原XML已逐字节归档为 [full92](validation/editor-evidence/cold-clone-full92.xml) 与 [held rerun](validation/editor-evidence/cold-clone-held-tool-rerun.xml)。修复为交付输入补纳，没有为此改运行行为。 |
| Editor 测试源输入合同 | [delivery-editor-fixture-contract.json](validation/delivery-editor-fixture-contract.json)：静态 Tool 文件读取必须声明、存在且已受 Git 跟踪；缺件、仅本机未跟踪、新未声明引用反例通过。 | 只扫描字面量 Tool 路径；动态生成 fixture 由现有 preparation manifest 管理，不宣称任意动态文件读取都能静态发现。 |
| 冻结重建输入包 | [delivery-frozen-input-plan.json](validation/delivery-frozen-input-plan.json)：42748运行素材、311冻结 Lua、必要 JSON adapter/许可证/过滤清单，共43063项、2943426304原始字节；[delivery-frozen-input-negative.json](validation/delivery-frozen-input-negative.json) 负向恢复通过。 | 重建输入不是最终 Unity 包内容；不含632历史 blend、私密设计或凭据。官方 SDK 资源仍按单独公开下载/本机校验合同处理，不冒称项目原创。 |
| 制作源维护 | [REPRODUCIBLE_BUILD.md](REPRODUCIBLE_BUILD.md)、[PRODUCTION_SOURCE_MAINTENANCE.md](PRODUCTION_SOURCE_MAINTENANCE.md)：Maintained 父包94 selected blends；独立 Production 子包另6份，不能把二者混算为父包100份。 | 不等于632历史源全部维护完毕，也不等于每个已用运行模型都追回原作者工程；缺失源/依赖继续保留精确映射。DerivedEditable 属派生维护入口，不能冒称找回原 blend。 |
| 正式300人挑战 M6B | [gameplay-formal300-final-audit.json](validation/gameplay-formal300-final-audit.json)：实际 New0→300，240平民/60民兵、零历史人类死亡、五组12人4×3、稳定203920 ticks、每人两次真实餐食、实际两代119MB存档/恢复及+250tick。 | 原始严格 raw 比较仍有原同tick拆除退款两条记录顺序差异；物理状态/RNG/actors/cargo等相等。明确是带原记录顺序非确定性说明的通过。Unity 性能/UI/平台另验。 |
| 新手征服 | [gameplay-conquest-novice-final-audit.json](validation/gameplay-conquest-novice-final-audit.json)：真实 New0血缘、391900tick NativeSave/Read续行、586070胜利、596070战后终态；source/bundle产物严格字节相同。 | 不是未间断单VM声明；原Read衍生字段差异仍保留。原确认缺陷适配器、Codec容量、仓库marker均明确登记。不能推出普通/大师胜利通过。 |
| 展示传输/数值回归 | [delivery-projection-binary-unity-regression.json](validation/delivery-projection-binary-unity-regression.json)、[delivery-presentation-binary-fast.json](validation/delivery-presentation-binary-fast.json)、[delivery-native-float32-contract.json](validation/delivery-native-float32-contract.json)。真实表逐位、MKG2、边界拒绝及正式源码哈希有证据；当前冷套件覆盖相关 Editor 测试。 | 未裁字段/降频；保存 ExactCodec 和冻结规则不改。CPU微基准不等于新 Player FPS。私测固定 hashseed 不属于生产。 |
| Mac IL2CPP 前置 | [delivery-il2cpp-preflight.json](validation/delivery-il2cpp-preflight.json)：精确版本 arm64 CLI、模板齐全；真实 C++17/IL2CPP头文件/CoreFoundation 编译链接执行通过。 | Bee 默认 locator 为空，IL2CPP自身 SDK getter能识别CLT；**完整MacRelease仍待实际构建结果**。不能把最小C++成功写成IL2CPP Player已通过。 |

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

## 尚未通过的发布门槛

- 普通和大师当前正式任务的实际胜利未通过；历史异任务胜利、受控拆营/停用攻击的诊断不能替代。
- 性能未通过。三组实际采样分别4.085FPS/p95322.07ms、10.295FPS/p95169.14ms、最新正确打包Mono Development为12.299FPS/p95109.72ms。黑屏batch失败批次单独保留。后续direct-thoughts/native-f32虽通过回归，尚无新Release实测性能。
- Root正在独立clone运行正式 `BuildTownPlayer.MacRelease`，日志 `06-mac-release-il2cpp.log`，构建/打包原生插件/启动/真实HUD/source-state/性能结果均待报告。构建失败时按实际错误定界，不伪造Xcode版本/路径；Mono非Development对照也必须真实构建运行后才能记通过。
- TapTap mobile/PC click-to-play、微信小游戏、Steam目标设备与响应式边界未测；早期WebGL/IL2CPP规则桥通过不等于最新完整游戏这些平台通过。
- 完整源文件维护覆盖、许可证/外部SDK分发边界、最终公开仓库审查、一次性GitHub推送与初代发布未完成。

## 建议暂存与排除

精确文件及快照SHA见 [delivery-final-stage-candidates.json](validation/delivery-final-stage-candidates.json)。分为本轮合同/清单、稳定可复核的QA工具与证据；这是建议清单，没有执行git add/commit/push。其他代理的战役实验、生成场景与原生SDK素材由Root按各自报告另审，不使用通配符全量暂存。

**严禁纳入正式代码/素材：** `Tools/delivery_deposit_transform_recording.lua` 未证实world-TRS缓存候选、`.local-evidence/deposit-transform-staging`、私测固定hashseed wrapper、原cube/SDK私有缓存、旧Library/Imported/Resources复制品。失败证据可明确标记后保留，候选代码不能借诊断报告进入正式运行链。

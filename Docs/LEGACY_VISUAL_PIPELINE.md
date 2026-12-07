# 原版 HDR、后处理与 IBL 适配

本轮离线复用了已安装 UrhoX `4dc7f1758`、engine-res1.36 的真实 shader/RenderPath，输出独立 Unity helper 和可复现准备入口。没有启动 Unity、原生 GPU 或 Blender，没有改 Root 的 Assets、PlayerSettings、TownSession、SceneSurface。现有原生抓图仍未取得实际PNG；下面的源码/CPU证据不代替画面验收。

## 后处理

`python3 Tools/delivery_prepare_visual_pipeline.py` 先核验本机官方 Res.pak 与14份实际shader/XML的固定SHA，再暂存 `.local-evidence/visual-pipeline-staging`：

- `Runtime/LegacyVisualPostProcess.cs`
- `Shaders/LegacyVisualPostProcess.shader`
- `Editor/PrepareLegacyVisualPostProcess.cs`

原 GamePostProcess 顺序为FXAA2在HDR线性图上先执行，再bright extraction（阈值2.5）、5级下采样（首级宽/4高/2，后续4/8/16/32）、3级上采样，最终 `HDR + .035 * Blur4` 后调用原ACES。曲线为 `(x*(2.51*x+.03))/(x*(2.43*x+.59)+.14)` 并clamp，来自实际 `toAcesFilmic_HalfSafe` 同系公式；不套Unity默认ACES、曝光或颜色分级。

Root复制三份对应文件，执行 `MerchantKnights.Editor.PrepareLegacyVisualPostProcess.Run` 生成 `Resources/LegacyVisualPostProcess.mat`，将其副本赋给 sceneCamera 的 `LegacyVisualPostProcess.Material`。组件 `OnRenderImage` 输出tone-mapped linear；现有ARGBHalf SceneSurface/presenter仅在最后做一次显示编码。禁用额外Unity tone mapping。原代码的SceneSurface另Append GammaCorrection，原直接Framebuffer日志中的GAMMA_IN_SHADERING不能证明offscreen也要再编码。

中间bloom目标保留原 `rg11b10`，不支持时明确失败。FXAA参数为`.4/.5/.75`，保留原黑像素分母分支行为。CPU oracle直接抽取原shader函数体，16,385个标量样本与适配公式float位级相同。4份C#（含IBL importer/binding）通过本机Unity2022.3.62f1c1实际managed引用的离线Roslyn编译。尚未做Unity shader编译/GPU采样；原注入hfloat在Metal的实际精度仍未确认。

## 真实 IBL 原件

`python3 Tools/delivery_prepare_visual_ibl.py --download` 可从固定官方公开URL恢复精确缺件，核验manifest、CRC32、大小、SHA。无账号流程。它保留原容器，不造DDS或另烘焙图像。

| 原manifest平台 | 字节/压缩 | SHA256 |
| --- | --- | --- |
| default | 16841 / ASTC6x6 | `c4c278ce51d5b1aec45e6a329ff98fb97ea4e21ee80585e698d776079f5c8472` |
| windows | 33161 / BC7 | `fc99f570b9a6c28cf9d91a367f6a69f4de898a119375a69d23740ec785266526` |

两者原路径都是 `Cube/Day/DaySpecularHDR_QualityLow.dds`，实际内容是engine KTX1，64×64、六面、七mip、sRGB=false，每级合并六面payload；工具逐面/mip记录哈希。默认原件为官方公开URL下载；Windows原件另在本机官方缓存。三个原Autoload包不含它，早前native missing日志是真实缺件。SDK素材分发权尚未核定，原纹理和生成cube全部保持ignored；公开Git只收入口、来源和校验。

Importer及hook暂存 `.local-evidence/visual-ibl-staging`。`PrepareLegacyVisualIbl.Import(sourcePath,destinationPath)` 按原face/mip直接SetPixelData导入UNorm压缩数据，不压缩重做。最终采用路径由Root定为 `Assets/Game/Imported/Resources/VisualEnvironment/DaySpecularHDR.asset`，Resources名 `VisualEnvironment/DaySpecularHDR`；可保留带平台后缀的独立诊断asset。文件导入不等于原引擎解码、GPU方向或像素一致性已验证。

## 原 IBL shader 胶水

对原有LegacyPbr/Alpha，先include `UnityPBSLighting.cginc`，将surface lighting model从`StandardSpecular`改为`LegacySource`（保留alpha/addshadow等，限定原Forward路径），在原surf include后加入 `LegacyVisualIbl.cginc`。没有调用绑定时仍走当前StandardSpecular；绑定后仅替换原间接项，避免叠加Unity默认反射。

```csharp
var cube = Resources.Load<Cubemap>("VisualEnvironment/DaySpecularHDR");
// 每帧在实际Night.lighting.ambient已得到后执行。该颜色传raw vector。
LegacyVisualEnvironment.Apply(cube, false, sourceAmbient);
```

原 `GI.sh` 先以 `r*(1.7-.7*r)*6` 选择原prefilter mip，以反射方向在Y-up的zx平面旋转，没有自造轴交换。原 `DisneyBRDF.glsl` 的 `UNITY_ENV_BRDF=0` 使用Karis EnvBRDFApprox；hook按原公式相乘，不能仅给Unity StandardSpecular分配反射cube就称完成。V5的`.45`spec强度和原ambient进入原间接高光，再乘AO。

`delivery_visual_native_audit.py` 对本机固定原生二进制进行MachO/ARM64只读校验，保存地址范围SHA和解码事实，不公开复制SDK代码。它确认：

- 实际ShaderVariation.Create选平台1；Compile只在平台2/3拼入URHO3D_MOBILE，平台1/5为desktop，因此当前Mac不乘alpha×6。压缩格式不能作为宏分支证据，后续其它平台须独立核实。
- `AMBIENT_COLOR=2`；V5实际启用此分支，Batch清零全部SH。Daytime继承diffuse intensity `.3`需要保留，但此分支不使用它，不能因此重启天空SH。
- `envCubeAngle=290`、`envCubeFollowAngle=63.9666`来自Daytime序列化字段；原游戏Lua没有写followAngle，native上传读取两字段之和，不取camera方向。当前合计353.9666度；后续若原字段改变需传真实值，不能固定某个相机测值。
- AMBIENT_COLOR将Zone ambient原浮点数直接交Graphics，Color重载直接向bgfx::setUniform上传，无gamma转换。因此每帧传Night的真实ambient，使用SetGlobalVector，不调用`.linear`。

## 尚待原画面确认

`legacy_reference_visual_sandbox.py --variant default` 或windows仅准备隔离参考场景，直接复用原VisualQuality.Create，绑定真实资源；不自动启动。Root协调GPU窗口后才能运行。原Mac是否成功解码各平台压缩块、实际采样方向、hfloat精度、SceneSurface最后显示编码和完整画面均须用实际PNG/pixel验证。目前未通过这些GPU验收。

离线复核入口：`delivery_visual_cpu_compile.py`、`delivery_visual_numeric_check.py`、`delivery_visual_native_audit.py`、`delivery_visual_failure_check.py`，均不启动Editor/GPU。

证据：`delivery-visual-pipeline.json`、`delivery-visual-ibl.json`、`delivery-visual-native-binary.json`、`delivery-visual-numeric.json`、`delivery-visual-cpu-compile.json`、`delivery-visual-failure-smoke.json`。负向检查会拒绝原bloom源码改动、IBL任意字节变化和不同runtime，无真实Assets修改。

# 原生 UrhoX 参考抓图诊断

本轮限时诊断未取得实际 PNG，不能宣称原GPU视觉参考已通过。已执行的原生进程均已退出，不再占用GPU。

## 已确认

- 原生程序位于 `~/.taptap-maker/runtime/runtime-86a0ccb4-9484-40dc-981f-28218dd82eee/UrhoXRuntime`，版本 `urhox-runtime-macos-20261102-4dc7f17`。
- 原生 direct-script 参数由本机官方CLI实现与程序内帮助交叉核对：`scripts/main.lua -tapcode_dir=<isolated-root> -skip_login -p=Res -w -nosound -validate ...`。未走Maker云构建或账号流程。
- 隔离目录 `assets` 链接到只读使用的冻结素材，直接加载实际屠夫 MDL、`portion_meat.ani` 和原材质XML，固定原动画时间0.58秒。场景使用固定white direct + ambient .25，IBL强度0、HDR开、tonemap none。它是最小rig/material校准场景，未宣称完整原场景的家具、工具挂点和人物后处理。
- 90帧及120帧原生运行均无Lua错误，原生Metal初始化且组件统计包含 AnimatedModel、AnimationController、SkinTextureBuffer、Zone、Light、Camera；PBR/SKIN_MATRIX_TEXTURE shader已加载。这些只证明初始化与加载，不等于截图像素或视觉一致性。
- 默认 `Cube/Day/DaySpecularHDR_QualityLow.dds` 警告仍存在，已确认该名字不在三个原Autoload包及本机单独缓存shader包索引中。没有替造DDS或修改原包；本轮场景明确禁用IBL。

## 两次实际探针

1. CLI `-screenshot=legacy-native-butcher.png -screenshot-frame=60`，90帧退出，2.55秒。日志报captured，隔离目录和Spotlight均未找到实际PNG，不能以该日志判成功。
2. 持久Image跨帧poll，120帧退出，2.51秒。入口只定义了Update，遗漏原截图脚本的事件订阅，因此poll回调没有执行；这是适配遗漏，不能据此断言原GPU异步读回不受支持。

原 `Scheme1V4ReviewCapture.Start` 使用 `SubscribeToEvent('EndRendering','V4ReviewFrame')`，回调保持Image存活、width==0时请求TakeScreenShot、待后续width>0才SavePNG。新 `Tools/legacy_reference_scene.lua` 已采用同一事件订阅与持久对象模式，修正版尚未运行。

## 可重复入口

```sh
# 默认只准备，绝不启动GPU。
python3 Tools/legacy_reference_capture.py --sample butcher
# 仅在与主进程协调好GPU窗口后执行；检测到Unity进程会拒绝。
python3 Tools/legacy_reference_capture.py --sample butcher --run
```

可准备 `butcher`、`farmer`、`dine` 三个实际已采用rig/clip参考。每次新建隔离目录，校验选中源SHA，不改源素材。程序运行最多10秒，读回若成功必须有真实PNG，工具会解码PNG滤波与像素、拒绝空文件和纯色文件。即便capture文件通过，完整原游戏场景、色彩空间、水色、坐姿/握点仍需逐项对照和实际图像检查。

本轮实际原始日志、命令与validate JSON在 `.local-evidence/legacy-reference-probe/`；修正后准备入口在独立 `legacy-reference-butcher-*` 目录。证据摘要见 `validation/legacy-reference-diagnosis.json`。未启动Unity、未读认证文件内容、未发布或上传。

## 后续离线资源追回

主线后续持久Image复验仍报告0宽，未取得PNG，不能把初始化或宽高日志当GPU视觉通过。本轮仅做CPU准备，没有再运行原生GPU。

已从官方engine-res1.36.12精确manifest追回 `DaySpecularHDR_QualityLow` 默认ASTC6x6与Windows BC7原件；扩展名.dds的实际原容器为KTX1，6面7mip，所有平台CRC/大小/SHA固定，未造缺图。原三个Autoload包仍无此资源，真实cache/public URL补齐位于ignored staging，不改原包。

`python3 Tools/legacy_reference_visual_sandbox.py --variant default`（或windows）仅准备直接复用原VisualQuality.Create的隔离参考场景，与固定白光/tonemap-none的旧探针分开。它不会启动runtime。须协调主线GPU窗口，再确认本Mac原引擎能解码所选原件、实际URHO3D_MOBILE分支、原ACES与末端编码，最后必须得到实际PNG及像素。详见 `LEGACY_VISUAL_PIPELINE.md`。

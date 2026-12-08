# Mac 构建架构边界

精确官方 Unity 2022.3.62f1c1 的枚举为 `x64=0`、`ARM64=1`、`x64ARM64=2`。Apple silicon 是1；把1改成2会选择 Universal。安装程序集 SHA、反射结果与真实产物切片见 [delivery-mac-architecture.json](validation/delivery-mac-architecture.json)。

实际 Mac GUI 和后处理读取 `UnityEditor.OSXStandalone.UserBuildSettings.architecture`。官方 getter 从 `EditorUserBuildSettings.GetPlatformSettings(BuildPipeline.GetBuildTargetName(BuildTarget.StandaloneOSX), "Architecture")` 读取字符串，识别 x64/arm64/x64arm64；未识别或空值在安装版 Editor 默认 Universal。官方 setter 写入同一平台字段，而当前旧 builder 只写 `PlayerSettings.SetArchitecture(...,1)`，两者不是同一设置入口。

最小正确设置为：

```csharp
string platform = BuildPipeline.GetBuildTargetName(BuildTarget.StandaloneOSX);
string previous = EditorUserBuildSettings.GetPlatformSettings(platform, "Architecture");
try
{
    EditorUserBuildSettings.SetPlatformSettings(platform, "Architecture", "ARM64");
    // Existing build, with original backend/compiler choices.
}
finally
{
    EditorUserBuildSettings.SetPlatformSettings(platform, "Architecture", previous);
}
```

Root负责实现；本次审阅没有改主 builder。正式完成的首个 IL2CPP Release 构建已实际验证 CLT 可工作，不再把此前空 locator 当作阻塞。但该首包 launcher、UnityPlayer 和 GameAssembly 均含 x86_64+arm64，必需的 `libmk_lua54.dylib` 只有 arm64，故不承诺 Intel 支持。下轮显式 ARM64 设置后的包必须重新核四项 Mach-O 切片，不能沿用本报告的包 SHA。

本机 IL2CPP Player 的真实验收另在运行；QA使用的 `Process.WorkingSet64` 在IL2CPP不支持，需要记录为nullable并由外部ps测量。构建成功或修QA异常都不能替代最新HUD、source-state和性能实测通过。

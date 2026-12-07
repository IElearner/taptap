// SPDX-License-Identifier: AGPL-3.0-only
using UnityEditor;

namespace MerchantKnights.Editor
{
    public sealed class NativePluginSettings : AssetPostprocessor
    {
        private void OnPreprocessAsset()
        {
            if (!(assetImporter is PluginImporter plugin)) return;
            if (assetPath.StartsWith("Assets/Game/Plugins/WebGL/") && assetPath.EndsWith(".c"))
            {
                plugin.SetCompatibleWithAnyPlatform(false);
                plugin.SetCompatibleWithEditor(false);
                plugin.SetCompatibleWithPlatform(BuildTarget.WebGL, true);
            }
            if (assetPath == "Assets/Game/Plugins/macOS/libmk_lua54.dylib")
            {
                plugin.SetCompatibleWithAnyPlatform(false);
                plugin.SetCompatibleWithEditor(true);
                plugin.SetEditorData("OS", "OSX");
                plugin.SetEditorData("CPU", "ARM64");
                plugin.SetCompatibleWithPlatform(BuildTarget.StandaloneOSX, true);
                // Unity 2022 OSXUniversal importer expects AnyCPU; the Player architecture
                // is selected by PlayerSettings and the dylib itself is verified arm64.
                plugin.SetPlatformData(BuildTarget.StandaloneOSX, "CPU", "AnyCPU");
            }
        }
    }
}

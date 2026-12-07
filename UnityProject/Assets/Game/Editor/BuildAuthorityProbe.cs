// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using MerchantKnights.Runtime;
using UnityEditor;
using UnityEditor.Build.Reporting;
using UnityEditor.SceneManagement;
using UnityEngine;

namespace MerchantKnights.Editor
{
    public static class BuildAuthorityProbe
    {
        public static void Mac() => Build(BuildTarget.StandaloneOSX, "MacAuthorityProbe.app");
        public static void WebGL() => Build(BuildTarget.WebGL, "WebGLAuthorityProbe");
        private static void Build(BuildTarget target, string name)
        {
            if (!BuildPipeline.IsBuildTargetSupported(BuildPipeline.GetBuildTargetGroup(target), target))
                throw new InvalidOperationException("Build support is not available for " + target);
            const string scene = "Assets/Game/Proof/AuthorityProbe.unity";
            Directory.CreateDirectory("Assets/Game/Proof");
            var created = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
            new GameObject("OriginalAuthorityCompatibilityProof").AddComponent<AuthorityProbe>();
            EditorSceneManager.SaveScene(created, scene);
            string root = Path.GetFullPath(Path.Combine(Application.dataPath, "../../../Builds"));
            Directory.CreateDirectory(root);
            string previousCompany = PlayerSettings.companyName, previousProduct = PlayerSettings.productName;
            string previousId = PlayerSettings.GetApplicationIdentifier(BuildTargetGroup.Standalone);
            int previousArchitecture = PlayerSettings.GetArchitecture(BuildTargetGroup.Standalone);
            var previousCompression = PlayerSettings.WebGL.compressionFormat;
            var previousBackend = PlayerSettings.GetScriptingBackend(BuildTargetGroup.WebGL);
            try
            {
            PlayerSettings.companyName = "MerchantKnights";
            PlayerSettings.productName = "MerchantKnightsAuthorityProbe";
            PlayerSettings.SetApplicationIdentifier(BuildTargetGroup.Standalone, "com.merchantknights.authorityprobe");
            if (target == BuildTarget.WebGL)
            {
                PlayerSettings.WebGL.compressionFormat = WebGLCompressionFormat.Disabled;
                PlayerSettings.SetScriptingBackend(BuildTargetGroup.WebGL, ScriptingImplementation.IL2CPP);
            }
            else PlayerSettings.SetArchitecture(BuildTargetGroup.Standalone, 1); // Apple Silicon
            var report = BuildPipeline.BuildPlayer(new BuildPlayerOptions {
                scenes = new[] { scene }, locationPathName = Path.Combine(root, name),
                target = target, options = BuildOptions.Development
            });
            if (report.summary.result != BuildResult.Succeeded)
                throw new InvalidOperationException("Authority proof build failed: " + report.summary.result);
            Debug.Log("AUTHORITY_PROOF_BUILD_PASS " + target + " " + report.summary.outputPath);
            }
            finally
            {
                PlayerSettings.companyName = previousCompany; PlayerSettings.productName = previousProduct;
                PlayerSettings.SetApplicationIdentifier(BuildTargetGroup.Standalone, previousId);
                PlayerSettings.SetArchitecture(BuildTargetGroup.Standalone, previousArchitecture);
                PlayerSettings.WebGL.compressionFormat = previousCompression;
                PlayerSettings.SetScriptingBackend(BuildTargetGroup.WebGL, previousBackend);
            }
        }
    }
}

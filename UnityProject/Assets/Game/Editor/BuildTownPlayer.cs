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
    public static class BuildTownPlayer
    {
        private static void EnsureNativePluginImport()
        {
            const string path="Assets/Game/Plugins/macOS/libmk_lua54.dylib";
            var plugin=AssetImporter.GetAtPath(path)as PluginImporter;
            if(!plugin)throw new InvalidOperationException("Prepare the Mac native Lua bridge before building.");
            if(!plugin.GetCompatibleWithPlatform(BuildTarget.StandaloneOSX)||plugin.GetPlatformData(BuildTarget.StandaloneOSX,"CPU")!="AnyCPU")
            {
                plugin.SetCompatibleWithPlatform(BuildTarget.StandaloneOSX,true);
                plugin.SetPlatformData(BuildTarget.StandaloneOSX,"CPU","AnyCPU");plugin.SaveAndReimport();
            }
        }
        private static void VerifyNativePlugin(string app)
        {
            string source=Path.Combine(Application.dataPath,"Game/Plugins/macOS/libmk_lua54.dylib");
            string bundled=Path.Combine(app,"Contents/Plugins/libmk_lua54.dylib");
            if(!File.Exists(bundled))throw new InvalidOperationException("Mac Player omitted the required Lua native plugin: "+bundled);
            using(var sha=System.Security.Cryptography.SHA256.Create())
                if(!System.Linq.Enumerable.SequenceEqual(sha.ComputeHash(File.ReadAllBytes(source)),sha.ComputeHash(File.ReadAllBytes(bundled))))
                    throw new InvalidOperationException("Mac Player contains a different Lua native plugin.");
        }
        private static void CopyLegal(string app)
        {
            string root=Path.GetFullPath(Path.Combine(Application.dataPath,"../.."));string target=Path.Combine(app,"Contents/Resources/Legal");Directory.CreateDirectory(target);
            foreach(string name in new[]{"LICENSE","Docs/LEGACY_THIRD_PARTY_NOTICES.md","Docs/licenses/FusionPixel-OFL.txt"})File.Copy(Path.Combine(root,name),Path.Combine(target,Path.GetFileName(name)),true);
        }
        private static string MacPlatform=>BuildPipeline.GetBuildTargetName(BuildTarget.StandaloneOSX);
        public static void MacScripts()=>BuildMacScripts(false);
        public static void MacReleaseScripts()=>BuildMacScripts(true);
        private static void BuildMacScripts(bool release)
        {
            EnsureNativePluginImport();
            string path=Path.GetFullPath(Path.Combine(Application.dataPath,release?"../../../Builds/MacTownRelease.app":"../../../Builds/MacTownIntegration.app"));
            if(!Directory.Exists(path))throw new InvalidOperationException("Build the complete Mac data first.");
            int architecture=PlayerSettings.GetArchitecture(BuildTargetGroup.Standalone);
            string macArchitecture=EditorUserBuildSettings.GetPlatformSettings(MacPlatform,"Architecture");
            var backend=PlayerSettings.GetScriptingBackend(BuildTargetGroup.Standalone);
            var compiler=PlayerSettings.GetIl2CppCompilerConfiguration(BuildTargetGroup.Standalone);
            try
            {
                PlayerSettings.SetArchitecture(BuildTargetGroup.Standalone,1);
                EditorUserBuildSettings.SetPlatformSettings(MacPlatform,"Architecture","ARM64");
                if(release){PlayerSettings.SetScriptingBackend(BuildTargetGroup.Standalone,ScriptingImplementation.IL2CPP);PlayerSettings.SetIl2CppCompilerConfiguration(BuildTargetGroup.Standalone,Il2CppCompilerConfiguration.Release);}
                var result=BuildPipeline.BuildPlayer(new BuildPlayerOptions{scenes=new[]{"Assets/Game/Scenes/Boot.unity","Assets/Game/Scenes/Town.unity"},locationPathName=path,target=BuildTarget.StandaloneOSX,options=BuildOptions.CompressWithLz4HC|BuildOptions.BuildScriptsOnly|(release?BuildOptions.None:BuildOptions.Development)});
                if(result.summary.result!=BuildResult.Succeeded)throw new InvalidOperationException("Mac script update failed: "+result.summary.result);
                VerifyNativePlugin(path);CopyLegal(path);Debug.Log("TOWN_MAC_SCRIPTS_BUILD_PASS "+path);
            }
            finally{PlayerSettings.SetArchitecture(BuildTargetGroup.Standalone,architecture);EditorUserBuildSettings.SetPlatformSettings(MacPlatform,"Architecture",macArchitecture);PlayerSettings.SetScriptingBackend(BuildTargetGroup.Standalone,backend);PlayerSettings.SetIl2CppCompilerConfiguration(BuildTargetGroup.Standalone,compiler);}
        }
        public static void Mac()=>BuildMac(false);
        public static void MacRelease()=>BuildMac(true);
        public static void MacReleaseMono()=>BuildMac(true,false);
        private static void BuildMac(bool release,bool il2cpp=true)
        {
            EnsureNativePluginImport();
            PlayerSettings.colorSpace=ColorSpace.Linear;
            PrepareTownCatalog.Run();PrepareOriginalUi.Run();
            const string scene="Assets/Game/Scenes/Town.unity";
            var created=EditorSceneManager.NewScene(NewSceneSetup.EmptyScene,NewSceneMode.Single);
            var camera=new GameObject("TownCamera").AddComponent<Camera>();camera.clearFlags=CameraClearFlags.SolidColor;camera.backgroundColor=new Color(.36f,.40f,.30f);camera.allowHDR=true;
            var rig=camera.gameObject.AddComponent<TownCameraRig>();rig.Camera=camera;
            var session=new GameObject("TownSession").AddComponent<TownSession>();session.CameraRig=rig;session.EnableOriginalInterface=true;
            var input=session.gameObject.AddComponent<TownInput>();input.Session=session;input.Rig=rig;
            session.gameObject.AddComponent<TownPlayerCheck>();
            session.gameObject.AddComponent<TownVisualPlayerCheck>();
            session.gameObject.AddComponent<TownAcceptancePlayerCheck>();
            Directory.CreateDirectory(Path.GetDirectoryName(scene));EditorSceneManager.SaveScene(created,scene);
            const string boot="Assets/Game/Scenes/Boot.unity";
            var entry=EditorSceneManager.NewScene(NewSceneSetup.EmptyScene,NewSceneMode.Single);
            var entryCamera=new GameObject("MenuCamera").AddComponent<Camera>();entryCamera.tag="MainCamera";entryCamera.clearFlags=CameraClearFlags.SolidColor;entryCamera.backgroundColor=Color.black;
            new GameObject("MerchantKnights").AddComponent<TownBoot>();EditorSceneManager.SaveScene(entry,boot);
            string path=Path.GetFullPath(Path.Combine(Application.dataPath,release?(il2cpp?"../../../Builds/MacTownRelease.app":"../../../Builds/MacTownReleaseMono.app"):"../../../Builds/MacTownIntegration.app"));
            int architecture=PlayerSettings.GetArchitecture(BuildTargetGroup.Standalone);
            string macArchitecture=EditorUserBuildSettings.GetPlatformSettings(MacPlatform,"Architecture");
            var backend=PlayerSettings.GetScriptingBackend(BuildTargetGroup.Standalone);
            var compiler=PlayerSettings.GetIl2CppCompilerConfiguration(BuildTargetGroup.Standalone);
            try
            {
                PlayerSettings.SetArchitecture(BuildTargetGroup.Standalone,1);
                EditorUserBuildSettings.SetPlatformSettings(MacPlatform,"Architecture","ARM64");
                if(release){PlayerSettings.SetScriptingBackend(BuildTargetGroup.Standalone,il2cpp?ScriptingImplementation.IL2CPP:ScriptingImplementation.Mono2x);if(il2cpp)PlayerSettings.SetIl2CppCompilerConfiguration(BuildTargetGroup.Standalone,Il2CppCompilerConfiguration.Release);}
                var result=BuildPipeline.BuildPlayer(new BuildPlayerOptions{scenes=new[]{boot,scene},locationPathName=path,target=BuildTarget.StandaloneOSX,options=BuildOptions.CompressWithLz4HC|(release?BuildOptions.None:BuildOptions.Development)});
                if(result.summary.result!=BuildResult.Succeeded)throw new InvalidOperationException("Town integration build failed: "+result.summary.result);
                VerifyNativePlugin(path);CopyLegal(path);Debug.Log((release?"TOWN_MAC_RELEASE_BUILD_PASS ":"TOWN_MAC_BUILD_PASS ")+path);
            }
            finally{PlayerSettings.SetArchitecture(BuildTargetGroup.Standalone,architecture);EditorUserBuildSettings.SetPlatformSettings(MacPlatform,"Architecture",macArchitecture);PlayerSettings.SetScriptingBackend(BuildTargetGroup.Standalone,backend);PlayerSettings.SetIl2CppCompilerConfiguration(BuildTargetGroup.Standalone,compiler);}
        }
    }
}

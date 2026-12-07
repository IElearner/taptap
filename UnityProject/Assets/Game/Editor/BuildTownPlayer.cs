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
        public static void Mac()
        {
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
            Directory.CreateDirectory(Path.GetDirectoryName(scene));EditorSceneManager.SaveScene(created,scene);
            const string boot="Assets/Game/Scenes/Boot.unity";
            var entry=EditorSceneManager.NewScene(NewSceneSetup.EmptyScene,NewSceneMode.Single);
            var entryCamera=new GameObject("MenuCamera").AddComponent<Camera>();entryCamera.tag="MainCamera";entryCamera.clearFlags=CameraClearFlags.SolidColor;entryCamera.backgroundColor=Color.black;
            new GameObject("MerchantKnights").AddComponent<TownBoot>();EditorSceneManager.SaveScene(entry,boot);
            string path=Path.GetFullPath(Path.Combine(Application.dataPath,"../../../Builds/MacTownIntegration.app"));
            int architecture=PlayerSettings.GetArchitecture(BuildTargetGroup.Standalone);
            try
            {
                PlayerSettings.SetArchitecture(BuildTargetGroup.Standalone,1);
                var result=BuildPipeline.BuildPlayer(new BuildPlayerOptions{scenes=new[]{boot,scene},locationPathName=path,target=BuildTarget.StandaloneOSX,options=BuildOptions.Development});
                if(result.summary.result!=BuildResult.Succeeded)throw new InvalidOperationException("Town integration build failed: "+result.summary.result);
                Debug.Log("TOWN_MAC_BUILD_PASS "+path);
            }
            finally{PlayerSettings.SetArchitecture(BuildTargetGroup.Standalone,architecture);}
        }
    }
}

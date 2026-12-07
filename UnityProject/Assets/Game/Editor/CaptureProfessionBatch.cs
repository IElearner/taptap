// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using Newtonsoft.Json;
using UnityEditor.SceneManagement;
using UnityEngine;

namespace MerchantKnights.Editor
{
    public static class CaptureProfessionBatch
    {
        public static void Run()
        {
            PrepareTownCatalog.Run();EditorSceneManager.NewScene(NewSceneSetup.EmptyScene,NewSceneMode.Single);
            var camera=new GameObject("ProfessionCamera").AddComponent<Camera>();camera.clearFlags=CameraClearFlags.SolidColor;camera.backgroundColor=new Color(.36f,.40f,.30f);camera.allowHDR=false;
            var rig=camera.gameObject.AddComponent<TownCameraRig>();rig.Camera=camera;rig.Span=3.5f;rig.Pitch=60;rig.Yaw=30;
            var session=new GameObject("ProfessionBatch").AddComponent<TownSession>();session.AutoStart=false;session.BundledReview=true;session.CameraRig=rig;
            string output=Path.GetFullPath(Path.Combine(Application.dataPath,"../../../Captures/ProfessionsClose"));Directory.CreateDirectory(output);
            var records=new List<object>();var target=RenderTexture.GetTemporary(640,640,24,RenderTextureFormat.ARGB32,RenderTextureReadWrite.sRGB);var previous=RenderTexture.active;var image=new Texture2D(640,640,TextureFormat.RGB24,false);
            try
            {
                session.InitializeSynchronously();var catalog=Resources.Load<TownAssetCatalog>("Town/catalog");
                var cases=session.PoseFrame.Table("units").GroupBy(entry=>
                {
                    var row=(LuaTable)entry.Value;var animation=row.Table("animation");return row.Get("role")+"|"+row.Get("buildingKind")+"|"+row.Get("mode")+"|"+animation.Get("model")+"|"+animation.Get("clip");
                }).OrderBy(x=>x.Key,StringComparer.Ordinal).Select(x=>new{Key=x.Key,Id=(long)x.First().Key}).ToArray();
                camera.targetTexture=target;camera.aspect=1;
                for(int index=0;index<cases.Length;index++)
                {
                    var item=cases[index];var world=((LuaTable)ExactSaveCodec.Decode(session.Authority.Snapshot()).Data).Table("world");
                    if(!session.PoseFrame.Table("units").TryGetValue(item.Id,out var value)){records.Add(new{item.Id,item.Key,skipped="Actor no longer alive in this continuous original simulation."});continue;}
                    var unit=(LuaTable)world.Table("units")[item.Id];long workplace=unit.Get("inBuildingId")is long inside?inside:unit.Get("workplaceId")is long assigned?assigned:0;if(workplace>0)session.InspectBuilding(workplace);
                    var row=(LuaTable)value;var layers=row.Table("animation").Table("layers");var first=(LuaTable)layers.Values.First();
                    float duration=Resources.Load<UrhoAnimationAsset>(catalog.Animation((string)first.Get("file"))).Duration;
                    string directory=Path.Combine(output,index.ToString("D3"));Directory.CreateDirectory(directory);var samples=new List<object>();
                    for(int phase=0;phase<8;phase++)
                    {
                        if(phase>0){double left=duration/8;while(left>1e-9){double step=Math.Min(left,1d/30);session.Advance(step);left-=step;}}
                        if(!session.PoseFrame.Table("units").TryGetValue(item.Id,out value))break;row=(LuaTable)value;
                        rig.Span=3.5f;rig.Pitch=60;rig.Yaw=30;rig.Focus=TownValues.Vector(row.Table("position"))+Vector3.up*.85f;rig.Apply();
                        foreach(var skin in session.GetComponentsInChildren<SkinnedMeshRenderer>())skin.forceMatrixRecalculationPerRender=true;
                        camera.Render();RenderTexture.active=target;image.ReadPixels(new Rect(0,0,640,640),0,0);image.Apply();File.WriteAllBytes(Path.Combine(directory,phase.ToString("D2")+".png"),image.EncodeToPNG());
                        samples.Add(new{phase,tick=session.Tick,role=row.Get("role"),buildingKind=row.Get("buildingKind"),mode=row.Get("mode"),clip=row.Table("animation").Get("clip")});
                    }
                    records.Add(new{item.Id,item.Key,workplace,duration,samples});
                    File.WriteAllText(Path.Combine(output,"index.json"),JsonConvert.SerializeObject(new{scope="Continuous original 300-person review; eight source-timed samples per initially distinct role/building/mode/model/clip. This is visual evidence, not complete action coverage or acceptance.",cases=records},Formatting.Indented));
                }
                session.Authority.Check();Debug.Log("PROFESSION_BATCH_CAPTURE_PASS cases="+records.Count+" "+output);
            }
            finally{camera.targetTexture=null;RenderTexture.active=previous;RenderTexture.ReleaseTemporary(target);UnityEngine.Object.DestroyImmediate(image);UnityEngine.Object.DestroyImmediate(session.gameObject);}
        }
    }
}

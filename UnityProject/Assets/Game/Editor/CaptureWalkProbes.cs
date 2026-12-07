// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using System.Linq;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using Newtonsoft.Json.Linq;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;

namespace MerchantKnights.Editor
{
    public static class CaptureWalkProbes
    {
        public static void Run()
        {
            PrepareTownCatalog.Run();EditorSceneManager.NewScene(NewSceneSetup.EmptyScene,NewSceneMode.Single);
            var cases=(LuaTable)ExactSaveCodec.Decode(File.ReadAllText(Path.GetFullPath(Path.Combine(Application.dataPath,"../../.local-fixtures/walk-probes.exact2.json")))).Data;
            var catalog=Resources.Load<TownAssetCatalog>("Town/catalog");var store=new TownAssetStore();
            var sun=new GameObject("ProbeLight").AddComponent<Light>();sun.type=LightType.Directional;sun.transform.rotation=Quaternion.LookRotation(new Vector3(.35f,-1,-.45f));RenderSettings.ambientLight=new Color(.35f,.35f,.35f);
            var camera=new GameObject("ProbeCamera").AddComponent<Camera>();camera.orthographic=true;camera.orthographicSize=1.3f;camera.backgroundColor=new Color(.18f,.18f,.18f);camera.clearFlags=CameraClearFlags.SolidColor;camera.transform.position=new Vector3(3,1.8f,4);camera.transform.LookAt(new Vector3(0,.8f,0));
            string output=Path.GetFullPath(Path.Combine(Application.dataPath,"../../../Captures/WalkProbes"));Directory.CreateDirectory(output);
            var target=RenderTexture.GetTemporary(640,640,24);var image=new Texture2D(640,640,TextureFormat.RGB24,false);var report=new JArray();
            try
            {
                camera.targetTexture=target;
                foreach(LuaTable item in cases.Values)
                {
                    string label=(string)item.Get("label");var samples=item.Table("samples");var first=(LuaTable)samples[1L];var asset=catalog.Model((string)first.Table("animation").Get("model"));
                    var actor=UnityEngine.Object.Instantiate(store.Load<GameObject>(asset.Resource));var view=actor.AddComponent<TownRigView>();view.Bind(asset.Model);
                    var model=actor.GetComponent<UrhoImportedModel>();var skins=actor.GetComponentsInChildren<SkinnedMeshRenderer>();foreach(var skin in skins)skin.forceMatrixRecalculationPerRender=true;
                    bool sameBones=skins.All(s=>s.bones.Length==model.Bones.Length&&s.bones.Select((b,i)=>b==model.Bones[i]).All(x=>x));if(!sameBones)throw new InvalidOperationException("Sampled/rendered bones differ.");
                    var frames=new JArray();Directory.CreateDirectory(Path.Combine(output,label));
                    foreach(var sample in samples.OrderBy(x=>(long)x.Key))
                    {
                        var row=(LuaTable)sample.Value;foreach(LuaTable layer in row.Table("animation").Table("layers").Values)store.Load<UrhoAnimationAsset>(catalog.Animation((string)layer.Get("file")));
                        foreach(LuaTable prop in row.Table("animation").Table("attachments").Values)store.Load<GameObject>(catalog.Prop((string)prop.Get("prop")));
                        view.Apply(row,catalog,store);camera.Render();RenderTexture.active=target;image.ReadPixels(new Rect(0,0,640,640),0,0);image.Apply();File.WriteAllBytes(Path.Combine(output,label,(((long)sample.Key)-1).ToString("D2")+".png"),image.EncodeToPNG());
                        var matrices=new JObject();foreach(string name in new[]{"mixamorig:Hips","mixamorig:LeftUpLeg","mixamorig:LeftFoot","mixamorig:RightUpLeg","mixamorig:RightFoot","mixamorig:LeftHand","mixamorig:RightHand","CargoSocket","ToolSocketR"})
                        {
                            var bone=model.Bones.FirstOrDefault(x=>x.name==name);if(!bone)continue;var p=bone.localPosition;var q=bone.localRotation;var w=bone.position;
                            matrices[name]=new JObject{["localPosition"]=new JArray(p.x,p.y,p.z),["localRotationXYZW"]=new JArray(q.x,q.y,q.z,q.w),["worldPosition"]=new JArray(w.x,w.y,w.z)};
                        }
                        frames.Add(new JObject{["phase"]=TownValues.Number(row.Get("walkPhase")),["bones"]=matrices});
                    }
                    report.Add(new JObject{["case"]=label,["stride"]=TownValues.Number(item.Get("stride")),["sameSampledAndRenderedBones"]=sameBones,["frames"]=frames});UnityEngine.Object.DestroyImmediate(actor);
                }
                File.WriteAllText(Path.Combine(output,"matrices.json"),report.ToString());Debug.Log("WALK_PROBE_CAPTURE_PASS cases="+report.Count+" phases=8; visual acceptance remains separate");
            }
            finally{camera.targetTexture=null;RenderTexture.active=null;RenderTexture.ReleaseTemporary(target);UnityEngine.Object.DestroyImmediate(image);}
        }
    }
}

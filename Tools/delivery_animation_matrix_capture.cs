// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using Newtonsoft.Json.Linq;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.Rendering;
namespace MerchantKnights.Editor
{
 // Explicit fixture renderer. Never creates a TownSession or authority VM.
 public static class CaptureOriginalAnimationMatrix
 {
  static string Option(string key,string fallback=null)=>Environment.GetCommandLineArgs().FirstOrDefault(x=>x.StartsWith(key+"=",StringComparison.Ordinal))?.Substring(key.Length+1)??fallback;
  static string SHA(byte[] bytes){using(var sha=System.Security.Cryptography.SHA256.Create())return BitConverter.ToString(sha.ComputeHash(bytes)).Replace("-","").ToLowerInvariant();}
  public static void Run()
  {
   string input=Path.GetFullPath(Option("--animation-matrix-root",Path.Combine(Application.dataPath,"../../.local-fixtures/animation-matrix")));
   string output=Path.GetFullPath(Option("--animation-matrix-output",Path.Combine(Application.dataPath,"../../../Captures/OriginalAnimationMatrix")));Directory.CreateDirectory(output);
   var index=JObject.Parse(File.ReadAllText(Path.Combine(input,"index.json")));if(index["failures"]?.HasValues==true)throw new InvalidDataException("Source matrix contains generation failures");
   string select=Option("--animation-matrix-select");var selected=((JArray)index["cases"]).Where(x=>select==null||select.Split(';').Any(s=>((string)x["id"]).IndexOf(s,StringComparison.OrdinalIgnoreCase)>=0)).ToArray();
   if(selected.Length==0)throw new InvalidDataException("No original matrix cases selected");
   EditorSceneManager.NewScene(NewSceneSetup.EmptyScene,NewSceneMode.Single);GraphicsSettings.lightsUseLinearIntensity=true;
   var catalog=Resources.Load<TownAssetCatalog>("Town/catalog");var objects=Resources.Load<TownProductionObjectCatalog>("ProductionObjects/catalog");var store=new TownAssetStore();if(!catalog||!objects)throw new InvalidOperationException("Prepare original catalogs first");
   var camera=new GameObject("MatrixCamera").AddComponent<Camera>();camera.orthographic=true;camera.allowHDR=true;camera.nearClipPlane=.01f;camera.farClipPlane=250;camera.clearFlags=CameraClearFlags.SolidColor;camera.backgroundColor=new Color(.13f,.17f,.23f);camera.aspect=16f/9;
   var post=camera.gameObject.AddComponent<LegacyVisualPostProcess>();post.Material=new Material(Resources.Load<Material>("LegacyVisualPostProcess"));
   var sun=new GameObject("OriginalSourceSun").AddComponent<Light>();sun.type=LightType.Directional;sun.transform.rotation=Quaternion.LookRotation(new Vector3(.35f,-1,-.45f));RenderSettings.ambientMode=AmbientMode.Flat;
   var yaws=Option("--animation-matrix-yaws","30,150").Split(',').Select(x=>float.Parse(x,System.Globalization.CultureInfo.InvariantCulture)).ToArray();float pitch=float.Parse(Option("--animation-matrix-pitch","30"),System.Globalization.CultureInfo.InvariantCulture);
   var target=new RenderTexture(960,540,24,RenderTextureFormat.ARGB32,RenderTextureReadWrite.sRGB);target.Create();camera.targetTexture=target;var image=new Texture2D(960,540,TextureFormat.RGB24,false);var results=new JArray();int frames=0;
   try
   {
    foreach(var item in selected)
    {
     string id=(string)item["id"];var samples=new JArray();int sampleNumber=0;
     foreach(var token in (JArray)item["samples"])
     {
      var inputBytes=File.ReadAllBytes(Path.Combine(input,(string)token["file"]));var frame=(LuaTable)ExactSaveCodec.Decode(System.Text.Encoding.UTF8.GetString(inputBytes)).Data;var geometry=File.ReadAllBytes(Path.Combine(input,(string)token["geometry"]));var root=new GameObject("OriginalPresentationQA-"+id);
      try
      {
       var buildingViews=new Dictionary<long,TownBuildingView>();var actorViews=new Dictionary<long,TownRigView>();var workpieces=root.AddComponent<TownWorkpieces>();var props=new GameObject("OriginalObjectGraphs").AddComponent<TownProductionObjectView>();props.transform.SetParent(root.transform,false);props.Bind(objects,store);props.BeginFrame();
       foreach(var pair in frame.Table("buildings"))
       {
        long building=(long)pair.Key;var row=(LuaTable)pair.Value;var definition=catalog.Building((string)row.Get("kind"));store.Load<GameObject>(definition.Exterior);store.Load<GameObject>(definition.InteriorFor(row.Integer("recipeIndex")).Resource);
        var view=new GameObject("OriginalBuilding-"+building).AddComponent<TownBuildingView>();view.transform.SetParent(root.transform,false);view.Bind(definition);view.transform.localPosition=TownValues.Vector(row.Table("position"));view.Apply(row,true,store);buildingViews.Add(building,view);
       }
       foreach(var pair in frame.Table("units"))
       {
        long unit=(long)pair.Key;var row=(LuaTable)pair.Value;var animation=row.Table("animation");foreach(LuaTable layer in animation.Table("layers").Values)store.Load<UrhoAnimationAsset>(catalog.Animation((string)layer.Get("file")));var asset=catalog.Model((string)animation.Get("model"));var prefab=store.Load<GameObject>(asset.Resource);
        if(animation.Get("attachments")is LuaTable attachments)foreach(LuaTable attachment in attachments.Values)store.Load<GameObject>(catalog.Prop((string)attachment.Get("prop")));
        var anchor=new GameObject("Unit-"+unit);anchor.transform.SetParent(root.transform,false);var body=UnityEngine.Object.Instantiate(prefab,anchor.transform);var view=body.AddComponent<TownRigView>();view.UnitRoot=anchor.transform;view.Bind(asset.Model);view.Apply(row,catalog,store);foreach(var skin in body.GetComponentsInChildren<SkinnedMeshRenderer>(true))skin.forceMatrixRecalculationPerRender=true;actorViews.Add(unit,view);
        if(animation.Get("objectGraphs")is LuaTable graphs)foreach(var graphPair in graphs){var graph=(LuaTable)graphPair.Value;props.ApplyGraph("attachment:"+unit+":"+graphPair.Key,graph.Table("graph"),(string)graph.Get("nodeKey"),view.AttachmentNode((string)graphPair.Key));}
       }
       if(frame.Get("workpieces")is LuaTable work)foreach(LuaTable row in work.Values)store.Load<GameObject>(catalog.Prop((string)row.Get("prop")));
       workpieces.Apply(frame.Get("workpieces")as LuaTable,catalog,store,n=>buildingViews.TryGetValue(n,out var v)?v:null);
       var objectFrame=frame.Table("productionObjects");foreach(var pair in objectFrame.Table("workpieces")){var row=(LuaTable)pair.Value;props.ApplyGraph("workpiece:"+pair.Key,row.Table("graph"),(string)row.Get("nodeKey"),workpieces.Node((string)pair.Key));}
       foreach(var pair in objectFrame.Table("extras")){var row=(LuaTable)pair.Value;var view=buildingViews[row.Integer("building")];props.ApplyGraph("extra:"+pair.Key,row.Table("graph"),(string)row.Get("nodeKey"),view.DetailRoot,false,false);}
       props.ApplyGeometry(geometry);props.EndFrame();
       var rooms=new GameObject("OriginalRooms").AddComponent<TownRoomView>();rooms.transform.SetParent(root.transform,false);rooms.Bind(objects,store);var held=new List<string>();foreach(LuaTable row in frame.Table("units").Values)if(row.Table("animation").Get("attachments")is LuaTable attachments)foreach(LuaTable attachment in attachments.Values)if(attachment.Get("SourceNodeKey")is string key)held.Add(key);rooms.Apply(frame.Table("rooms"),geometry,held);
       var mounted=new GameObject("OriginalMounted").AddComponent<TownMountedView>();mounted.transform.SetParent(root.transform,false);mounted.Bind(objects,Resources.Load<TownMountedCatalog>("Mounted/catalog"),store);mounted.Apply(frame.Table("mounted"),n=>actorViews.TryGetValue(n,out var actor)?actor.UnitRoot:null);
       var atmosphere=frame.Table("atmosphere");Color ColorOf(LuaTable t)=>new Color(TownValues.Number(t[1L]),TownValues.Number(t[2L]),TownValues.Number(t[3L]),1);var rawSun=ColorOf(atmosphere.Table("sun"));var rawAmbient=ColorOf(atmosphere.Table("ambient"));sun.color=rawSun.gamma;sun.intensity=TownValues.Number(atmosphere.Get("power"));RenderSettings.ambientLight=rawAmbient.gamma;
       var cube=Resources.Load<Cubemap>("VisualEnvironment/DaySpecularHDR");if(cube){LegacyVisualEnvironment.Apply(cube,false,new Vector3(rawAmbient.r,rawAmbient.g,rawAmbient.b));}
       if(Option("--animation-matrix-actor-only")=="true")
       {
        // Inspection camera only: preserve all original actor transforms and
        // attachments, while excluding unrelated canonical building shells.
        foreach(var actorView in actorViews.Values)foreach(var t in actorView.UnitRoot.GetComponentsInChildren<Transform>(true))t.gameObject.layer=31;
        camera.cullingMask=1<<31;
       }
       var actorRoot=actorViews.Values.First().UnitRoot;var focus=actorRoot.position+Vector3.up*.85f;camera.orthographicSize=1.9f;int phaseIndex=sampleNumber++;foreach(float yaw in yaws){camera.transform.position=focus+Quaternion.Euler(pitch,yaw,0)*new Vector3(0,0,-20);camera.transform.LookAt(focus);
       string filename=id+"-"+phaseIndex.ToString("D2")+"-yaw"+yaw.ToString("0.##",System.Globalization.CultureInfo.InvariantCulture)+".png";camera.Render();var old=RenderTexture.active;try{RenderTexture.active=target;image.ReadPixels(new Rect(0,0,960,540),0,0);image.Apply();}finally{RenderTexture.active=old;}var png=image.EncodeToPNG();File.WriteAllBytes(Path.Combine(output,filename),png);frames++;
       samples.Add(new JObject{{"image",filename},{"imageSHA256",SHA(png)},{"inputSHA256",SHA(inputBytes)},{"geometrySHA256",SHA(geometry)},{"actorOnlyInspection",Option("--animation-matrix-actor-only")=="true"},{"input",(string)token["file"]},{"meta",token["meta"].DeepClone()},{"skinnedMeshes",root.GetComponentsInChildren<SkinnedMeshRenderer>(true).Length},{"actualCameraRender",true},{"animationAssetsExplicitlyLoaded",true},{"yaw",yaw},{"pitch",pitch}});}
      }
      finally{UnityEngine.Object.DestroyImmediate(root);}
     }
     results.Add(new JObject{{"id",id},{"samples",samples},{"presentationQA",true},{"authorityWorldCreated",false}});File.WriteAllText(Path.Combine(output,"index.json"),results.ToString());
    }
    File.WriteAllText(Path.Combine(output,"result.json"),new JObject{{"renderCapturePassed",true},{"presentationQA",true},{"authorityWorldCreated",false},{"cases",results.Count},{"frames",frames},{"visualAcceptance",false},{"fullMigrationAccepted",false},{"postBoneLinesAndEffectsIncluded",false},{"editorOnlyForceMatrixRefresh",true},{"playerSkinRefreshVerified",false},{"lightingSourceRawLinearToPublicColorGamma",true}}.ToString());Debug.Log("ORIGINAL_ANIMATION_MATRIX_CAPTURED cases="+results.Count+" frames="+frames);
   }
   finally{camera.targetTexture=null;target.Release();UnityEngine.Object.DestroyImmediate(image);UnityEngine.Object.DestroyImmediate(target);UnityEngine.Object.DestroyImmediate(camera.gameObject);UnityEngine.Object.DestroyImmediate(sun.gameObject);}
  }
 }
}

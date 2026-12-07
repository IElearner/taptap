// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.Linq;
using MerchantKnights.Core;
using UnityEngine;
using UnityEngine.Rendering;
namespace MerchantKnights.Runtime
{
 // Original Lua owns all temporal response, lamp selection, colors and index ranges.
 // This view applies those descriptors to existing source building nodes/materials.
 public sealed class TownNightLighting:MonoBehaviour
 {
  private sealed class Replacement{public GameObject Root;public Renderer[] Original;public bool[] Enabled;}
  private TownProductionObjectView rain;private TownProductionObjectCatalog catalog;private TownAssetStore store;
  private readonly Dictionary<string,string> materialPaths=new Dictionary<string,string>();
  private readonly Dictionary<Renderer,Material> materials=new Dictionary<Renderer,Material>();
  private readonly Dictionary<Renderer,string> identities=new Dictionary<Renderer,string>();
  private readonly Dictionary<Transform,Replacement> replacements=new Dictionary<Transform,Replacement>();
  private LuaTable rainParameters;private string rainRoot;
  private static void Delete(UnityEngine.Object o){if(!o)return;if(Application.isPlaying)Destroy(o);else DestroyImmediate(o);}
  private static Vector4 V(LuaTable a)=>new Vector4(TownValues.Number(a[1L]),TownValues.Number(a[2L]),a.TryGetValue(3L,out var z)?TownValues.Number(z):0,a.TryGetValue(4L,out var w)?TownValues.Number(w):0);
  // Native public Color is uploaded raw. Unity Linear converts public Light /
  // RenderSettings colors to linear, so encode them once at this API boundary.
  private static Color C(LuaTable a)=>new Color(TownValues.Number(a[1L]),TownValues.Number(a[2L]),TownValues.Number(a[3L])).gamma;
  public void Bind(TownProductionObjectCatalog night,TownProductionObjectCatalog sourceObjects,TownAssetStore assets)
  {
   catalog=night;store=assets;foreach(var entry in sourceObjects.Materials.Concat(night.Materials))materialPaths[entry.LegacyPath]=entry.Resource;
   rain=gameObject.AddComponent<TownProductionObjectView>();rain.Bind(night,assets);
  }
  private Material Material(Renderer renderer,LuaTable descriptor)
  {
   string path=(string)descriptor.Get("path"),technique=descriptor.Get("technique")as string;string identity=path+"\n"+technique;
   if(!materials.TryGetValue(renderer,out var material)||identities[renderer]!=identity)
   {
    if(material)Delete(material);if(!materialPaths.TryGetValue(path,out var resource))throw new InvalidOperationException("Missing original night material "+path);
    material=new Material(store.Load<Material>(resource));if(technique=="Techniques/PBR/PBRDiffNormalAlpha.xml")material.shader=Shader.Find("MerchantKnights/LegacyPbrAlpha");
    materials[renderer]=material;identities[renderer]=identity;renderer.sharedMaterial=material;
   }
   if(descriptor.Get("parameters")is LuaTable parameters)foreach(var entry in parameters)
   {
    string name="_"+(string)entry.Key;if(entry.Value is LuaTable vector)material.SetVector(name,V(vector));else if(entry.Value is long||entry.Value is double)material.SetFloat(name,TownValues.Number(entry.Value));
   }
   return material;
  }
  private void Apply(UrhoImportedModel model,LuaTable descriptors)
  {
   foreach(var renderer in model.SourceLodRenderers)
   {
    string label=renderer.name;int end=label.IndexOf("_LOD",StringComparison.Ordinal);if(!label.StartsWith("Geometry",StringComparison.Ordinal)||end<8)throw new InvalidOperationException("Original geometry labels changed "+label);
    int slot=int.Parse(label.Substring(8,end-8),System.Globalization.CultureInfo.InvariantCulture);if(slot<descriptors.Count)Material(renderer,(LuaTable)descriptors[(long)slot+1]);
   }
  }
  private static Transform Node(Transform root,string path)=>string.IsNullOrEmpty(path)?root:root.Find(path);
  private static IEnumerable<UrhoImportedModel> Models(Transform node)=>node.GetComponentsInChildren<UrhoImportedModel>(true).Where(m=>m.transform.parent==node);
  private void Restore(Transform node,Replacement replacement)
  {
   for(int i=0;i<replacement.Original.Length;i++)if(replacement.Original[i])replacement.Original[i].enabled=replacement.Enabled[i];Delete(replacement.Root);replacements.Remove(node);
  }
  public void Apply(LuaTable frame,Light sun,Func<long,TownBuildingView> building,Action<LuaTable> terrainParameters=null)
  {
   var light=frame.Table("lighting");sun.transform.rotation=Quaternion.LookRotation(TownValues.Vector(light.Table("sunDirection")));sun.color=C(light.Table("sunColor"));sun.intensity=TownValues.Number(light.Get("sunBrightness"));
   RenderSettings.ambientMode=AmbientMode.Flat;RenderSettings.ambientLight=C(light.Table("ambient"));RenderSettings.fogColor=C(light.Table("fog"));
   if(light.Get("fogEnabled")is bool fog)RenderSettings.fog=fog;RenderSettings.fogMode=FogMode.Linear;RenderSettings.fogStartDistance=TownValues.Number(light.Get("fogStart"));RenderSettings.fogEndDistance=TownValues.Number(light.Get("fogEnd"));
   var live=new HashSet<Transform>();
   foreach(var entry in frame.Table("materials"))
   {
    long id=long.Parse((string)entry.Key,System.Globalization.CultureInfo.InvariantCulture);var view=building(id);if(!view)continue;var row=(LuaTable)entry.Value;
    if(view.Detailed&&view.DetailRoot)
    {
     foreach(var value in row.Table("near").Values)
     {
      var part=(LuaTable)value;var node=Node(view.DetailRoot,(string)part.Get("path"));if(!node)throw new InvalidOperationException("Original night node missing "+part.Get("path"));
      string model=(string)part.Get("model");
      if(model=="@OriginalNight/InnLantern")
      {
       live.Add(node);if(!replacements.TryGetValue(node,out var replacement))
       {
        var originals=Models(node).SelectMany(m=>m.SourceLodRenderers).ToArray();replacement=new Replacement{Original=originals,Enabled=originals.Select(r=>r.enabled).ToArray(),Root=Instantiate(store.Load<GameObject>(catalog.Model(model)),node)};
        replacement.Root.name="OriginalInnLanternRanges";foreach(var renderer in originals)renderer.enabled=false;replacements.Add(node,replacement);
       }
       Apply(replacement.Root.GetComponent<UrhoImportedModel>(),part.Table("materials"));
      }
      else foreach(var imported in Models(node))Apply(imported,part.Table("materials"));
     }
     if(row.Get("fire")is LuaTable fire){var node=Node(view.DetailRoot,(string)fire.Get("path"));if(node)node.gameObject.SetActive((bool)fire.Get("enabled"));}
    }
    else
    {
     var descriptors=row.Table("far");if(descriptors.Count>0)foreach(var model in view.GetComponentsInChildren<UrhoImportedModel>(false))Apply(model,descriptors);
    }
   }
   foreach(var entry in replacements.ToArray())if(!entry.Key||!live.Contains(entry.Key))Restore(entry.Key,entry.Value);
   foreach(var renderer in materials.Keys.Where(r=>!r).ToArray()){Delete(materials[renderer]);materials.Remove(renderer);identities.Remove(renderer);}
   terrainParameters?.Invoke(frame.Table("terrainMaterials"));
   var rf=frame.Table("rain");rainRoot=(string)rf.Get("nodeKey");rainParameters=rf.Table("parameters");rain.BeginFrame();rain.ApplyGraph("night-rain",rf.Table("graph"),rainRoot,transform,false,false);rain.EndFrame();ApplyRain();
  }
  private void ApplyRain()
  {
   if(rainParameters==null)return;var node=rain.FindNode("night-rain",rainRoot);if(!node)return;
   foreach(var renderer in node.GetComponentsInChildren<MeshRenderer>(true))foreach(var material in renderer.sharedMaterials)if(material.shader.name=="MerchantKnights/ValleyRain")foreach(var entry in rainParameters)
   {
    if(entry.Value is LuaTable vector)material.SetVector("_"+(string)entry.Key,V(vector));else material.SetFloat("_"+(string)entry.Key,TownValues.Number(entry.Value));
   }
  }
  public void ApplyGeometry(byte[] sharedGeometry){rain.ApplyGeometry(sharedGeometry);ApplyRain();}
  private void OnDestroy(){foreach(var entry in replacements.ToArray())Restore(entry.Key,entry.Value);foreach(var material in materials.Values)Delete(material);materials.Clear();}
 }
}

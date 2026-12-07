// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.Linq;
using System.IO;
using System.Text;
using MerchantKnights.Core;
using UnityEngine;
using UnityEngine.Rendering;
namespace MerchantKnights.Runtime
{
 // Render exported original SDK node graphs under an existing attachment,
 // workpiece or room anchor. Existing anchor transforms/animation stay in charge.
 public sealed class TownProductionObjectView:MonoBehaviour
 {
  private sealed class Part{public string Model,MaterialIdentity;public GameObject Root;public Material[] Materials;}
  private sealed class Node{public GameObject Root;public Dictionary<int,Part> Parts=new Dictionary<int,Part>();public TownTerrainView Geometry;public HashSet<string> AppliedGeometry=new HashSet<string>();public Dictionary<int,Light> Lights=new Dictionary<int,Light>();}
  private sealed class Binding{public Transform Anchor;public Dictionary<Renderer,bool> Base=new Dictionary<Renderer,bool>();public Dictionary<string,Node> Nodes=new Dictionary<string,Node>();}
  private TownProductionObjectCatalog catalog;private TownAssetStore store;
  private TownAssetCatalog geometryCatalog;private readonly Dictionary<string,byte[]> geometryCache=new Dictionary<string,byte[]>();private readonly Dictionary<string,List<Node>> geometryOwners=new Dictionary<string,List<Node>>();
  private readonly Dictionary<string,Binding> bindings=new Dictionary<string,Binding>();private readonly HashSet<string> live=new HashSet<string>();
  public int BindingCount=>bindings.Count;
  public Transform FindNode(string bindingKey,string nodeKey)=>bindings.TryGetValue(bindingKey,out var binding)&&binding.Nodes.TryGetValue(nodeKey,out var node)?node.Root.transform:null;
  public IEnumerable<UrhoImportedModel> FindModels(string bindingKey,string nodeKey)
  {
   if(!bindings.TryGetValue(bindingKey,out var binding)||!binding.Nodes.TryGetValue(nodeKey,out var node))yield break;
   foreach(var part in node.Parts.Values)if(part.Root){var model=part.Root.GetComponent<UrhoImportedModel>();if(model)yield return model;}
  }


  public void Bind(TownProductionObjectCatalog source,TownAssetStore assets){catalog=source;store=assets;geometryCatalog=ScriptableObject.CreateInstance<TownAssetCatalog>();geometryCatalog.Materials=source.GeometryMaterials??source.Materials;}
  public void BeginFrame(){live.Clear();geometryOwners.Clear();}
  private static void Delete(UnityEngine.Object value){if(!value)return;if(Application.isPlaying)Destroy(value);else DestroyImmediate(value);}
  private static Vector4 V(LuaTable t)=>new Vector4(TownValues.Number(t[1L]),TownValues.Number(t[2L]),t.ContainsKey(3L)?TownValues.Number(t[3L]):0,t.ContainsKey(4L)?TownValues.Number(t[4L]):0);
  private static Quaternion Q(LuaTable t)=>new Quaternion(TownValues.Number(t[1L]),TownValues.Number(t[2L]),TownValues.Number(t[3L]),TownValues.Number(t[4L]));
  private static void Clear(Part part){foreach(var material in part.Materials??Array.Empty<Material>())Delete(material);Delete(part.Root);}
  private static void Clear(Binding binding){foreach(var row in binding.Base)if(row.Key)row.Key.enabled=row.Value;foreach(var node in binding.Nodes.Values){foreach(var part in node.Parts.Values)Clear(part);Delete(node.Root);}}
  private Material Material(LuaTable row)
  {
   string path=(string)row.Get("path"),technique=row.Get("technique")as string;
   string key=string.IsNullOrEmpty(path)?(technique!=null&&technique.Contains("NoTextureUnlit")?"@NoTextureUnlit":technique!=null&&technique.Contains("PBR/")?"@PbrNoTexture":"@NoTexture"):path;
   var result=new Material(store.Load<Material>(catalog.Material(key)));
   if(technique=="Techniques/DiffNormal.xml")result.shader=Shader.Find("MerchantKnights/LegacyConstructionNormal");
   return result;
  }
  private static void Parameters(Material material,LuaTable descriptor)
  {
   if(descriptor.Get("cullMode")is long cull&&cull==0)material.SetInt("_Cull",0);
   if(descriptor.Get("vertexColor")is bool use)material.SetFloat("_UseVertexColor",use?1:0);
   if(descriptor.Get("parameters")is LuaTable parameters)foreach(var row in parameters)
   {
    string name="_"+(string)row.Key;
    if(row.Value is LuaTable vector)material.SetVector(name,V(vector));else if(row.Value is double||row.Value is long)material.SetFloat(name,TownValues.Number(row.Value));
    if(name=="_MatSpecColor"&&row.Value is LuaTable spec)material.SetVector("_SpecColor",V(spec));
   }
  }
  // rootKey is the SDK graph root. Anchored roots ignore its duplicate local
  // transform because the existing socket/workpiece has already applied it.
  public void ApplyGraph(string key,LuaTable graph,string rootKey,Transform anchor,bool anchoredRoot=true,bool replaceAnchorRenderers=true)
  {
   if(!anchor)return;live.Add(key);
   if(bindings.TryGetValue(key,out var binding)&&binding.Anchor!=anchor){Clear(binding);bindings.Remove(key);binding=null;}
   if(binding==null)
   {
    binding=new Binding{Anchor=anchor};
    if(replaceAnchorRenderers)foreach(var renderer in anchor.GetComponentsInChildren<Renderer>(true)){binding.Base.Add(renderer,renderer.enabled);renderer.enabled=false;}
    bindings.Add(key,binding);
   }
   foreach(var pair in graph)
   {
    string nodeKey=(string)pair.Key;
    if(!binding.Nodes.ContainsKey(nodeKey)){var root=new GameObject("OriginalSDK-"+nodeKey);binding.Nodes.Add(nodeKey,new Node{Root=root});}
   }
   foreach(var pair in graph)
   {
    string nodeKey=(string)pair.Key;var row=(LuaTable)pair.Value;var node=binding.Nodes[nodeKey];var transform=node.Root.transform;
    string parent=row.Get("parentKey")as string;Transform parentTransform=parent!=null&&binding.Nodes.TryGetValue(parent,out var parentNode)?parentNode.Root.transform:anchor;
    transform.SetParent(parentTransform,false);
    if(anchoredRoot&&nodeKey==rootKey){transform.localPosition=Vector3.zero;transform.localRotation=Quaternion.identity;transform.localScale=Vector3.one;}
    else{transform.localPosition=TownValues.Vector(row.Table("position"));transform.localRotation=Q(row.Table("rotationXYZW"));transform.localScale=TownValues.Vector(row.Table("scale"));}
    node.Root.SetActive(!(row.Get("enabled")is bool enabled)||enabled);
    if(row.Get("geometryKeys")is LuaTable geometryKeys)foreach(string id in geometryKeys.Values)
    {
     if(!node.Geometry){var surface=new GameObject("OriginalProgramGeometry");surface.transform.SetParent(transform,false);node.Geometry=surface.AddComponent<TownTerrainView>();node.Geometry.Bind(geometryCatalog,store);}
     if(!geometryOwners.TryGetValue(id,out var owners)){owners=new List<Node>();geometryOwners.Add(id,owners);}if(!owners.Contains(node))owners.Add(node);
     if(!node.AppliedGeometry.Contains(id)&&geometryCache.TryGetValue(id,out var initial)){node.Geometry.Apply(initial);node.AppliedGeometry.Add(id);}
    }
    if(row.Get("lights")is LuaTable lights)
    {
     for(int i=1;i<=lights.Count;i++)
     {
      var lightRow=(LuaTable)lights[(long)i];if(!node.Lights.TryGetValue(i,out var light)){var holder=new GameObject("OriginalLight-"+i);holder.transform.SetParent(transform,false);light=holder.AddComponent<Light>();node.Lights.Add(i,light);}
      int type=(int)(long)lightRow.Get("type");light.type=type==0?LightType.Directional:type==1?LightType.Spot:LightType.Point;
      var color=lightRow.Table("color");light.color=new Color(TownValues.Number(color[1L]),TownValues.Number(color[2L]),TownValues.Number(color[3L])).gamma;light.range=TownValues.Number(lightRow.Get("range"));light.intensity=TownValues.Number(lightRow.Get("brightness"));light.shadows=lightRow.Get("castShadows")is bool castLight&&castLight?LightShadows.Soft:LightShadows.None;light.enabled=!(lightRow.Get("enabled")is bool showLight)||showLight;
     }
     foreach(int i in node.Lights.Keys.Where(i=>i>lights.Count).ToArray()){Delete(node.Lights[i].gameObject);node.Lights.Remove(i);}
    }
    var parts=row.Table("models");
    for(int index=1;index<=parts.Count;index++)
    {
     var model=(LuaTable)parts[(long)index];string path=(string)model.Get("model");var materialRows=model.Table("materials");
     string identity=string.Join("\n",Enumerable.Range(1,materialRows.Count).Select(i=>(string)((LuaTable)materialRows[(long)i]).Get("path")));
     if(node.Parts.TryGetValue(index,out var part)&&(part.Model!=path||part.MaterialIdentity!=identity)){Clear(part);node.Parts.Remove(index);part=null;}
     if(part==null)
     {
      var root=Instantiate(store.Load<GameObject>(catalog.Model(path)),transform);root.name="OriginalModel-"+path;
      var materials=Enumerable.Range(1,materialRows.Count).Select(i=>Material((LuaTable)materialRows[(long)i])).ToArray();
      part=new Part{Model=path,MaterialIdentity=identity,Root=root,Materials=materials};node.Parts.Add(index,part);
      foreach(var renderer in root.GetComponentsInChildren<Renderer>(true))
      {
       string label=renderer.gameObject.name;int end=label.IndexOf("_LOD",StringComparison.Ordinal);
       if(!label.StartsWith("Geometry",StringComparison.Ordinal)||end<=8)throw new InvalidOperationException("Original model geometry label changed "+label);
       int slot=int.Parse(label.Substring(8,end-8),System.Globalization.CultureInfo.InvariantCulture);
       if(slot>=materials.Length)throw new InvalidOperationException("Original model material slot missing "+path+" g"+slot);
       renderer.sharedMaterial=materials[slot];
      }
     }
     for(int i=0;i<part.Materials.Length;i++)Parameters(part.Materials[i],(LuaTable)materialRows[(long)i+1]);
     bool shadows=model.Get("castShadows")is bool cast&&cast;foreach(var renderer in part.Root.GetComponentsInChildren<Renderer>(true))renderer.shadowCastingMode=shadows?ShadowCastingMode.On:ShadowCastingMode.Off;
    }
    foreach(int index in node.Parts.Keys.Where(i=>i>parts.Count).ToArray()){Clear(node.Parts[index]);node.Parts.Remove(index);}
   }
   foreach(string nodeKey in binding.Nodes.Keys.Where(k=>!graph.ContainsKey(k)).ToArray()){foreach(var part in binding.Nodes[nodeKey].Parts.Values)Clear(part);Delete(binding.Nodes[nodeKey].Root);binding.Nodes.Remove(nodeKey);}
  }
  private static byte[] Encode(RecordedGeometryChunk chunk)
  {
   using var stream=new MemoryStream();using var writer=new BinaryWriter(stream,Encoding.UTF8);
   void Text(string value){var bytes=Encoding.UTF8.GetBytes(value);writer.Write((uint)bytes.Length);writer.Write(bytes);}
   writer.Write(Encoding.ASCII.GetBytes("MKG2"));writer.Write(1u);Text(chunk.Name);writer.Write((uint)((chunk.Enabled?1:0)+(chunk.CastShadows?2:0)));writer.Write((uint)chunk.Groups.Length);
   foreach(var group in chunk.Groups){Text(group.MaterialJson);writer.Write((uint)group.Count);foreach(float value in group.Vertices)writer.Write(value);}return stream.ToArray();
  }
  public void ApplyGeometry(byte[] delta)
  {
   foreach(var chunk in RecordedGeometry.Decode(delta))
   {
    if(!chunk.Name.StartsWith("/OriginalSDK/",StringComparison.Ordinal))throw new InvalidOperationException("SDK geometry namespace changed.");
    var bytes=Encode(chunk);geometryCache[chunk.Name]=bytes;
    if(geometryOwners.TryGetValue(chunk.Name,out var owners))foreach(var node in owners){node.Geometry.Apply(bytes);node.AppliedGeometry.Add(chunk.Name);}
   }
  }
  public void EndFrame(){foreach(string key in bindings.Keys.Where(k=>!live.Contains(k)).ToArray()){Clear(bindings[key]);bindings.Remove(key);}}
  private void OnDestroy(){foreach(var binding in bindings.Values)Clear(binding);bindings.Clear();if(geometryCatalog)Delete(geometryCatalog);}
 }
}

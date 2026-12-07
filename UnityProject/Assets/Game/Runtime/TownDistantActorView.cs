// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using MerchantKnights.Core;
using UnityEngine;
using UnityEngine.Rendering;
namespace MerchantKnights.Runtime
{
 // Original pre-baked static meshes only. No skeletons, BakeMesh or new poses.
 public sealed class TownDistantActorView:MonoBehaviour
 {
  private sealed class Part{public Mesh Mesh;public int Slot;public Matrix4x4 Local;}
  private sealed class Batch{public Part[] Parts;public Material[] Materials;public Matrix4x4[] Matrices;public bool Shadows;}
  private TownDistantActorCatalog catalog;private TownAssetStore store;
  private readonly Dictionary<string,Part[]> parts=new Dictionary<string,Part[]>();
  private readonly Dictionary<string,Material> materials=new Dictionary<string,Material>();
  private List<Batch> batches=new List<Batch>();private readonly Matrix4x4[] draw=new Matrix4x4[1023];
  public int InstanceCount{get;private set;}public int GroupCount=>batches.Count;
  public int DrawCallsLastCamera{get;private set;}
  public bool UsesSynchronousLocalResources=>true;
  public void Bind(TownDistantActorCatalog source,TownAssetStore assets){catalog=source;store=assets;}
  private static Quaternion Q(LuaTable t)=>new Quaternion(TownValues.Number(t[1L]),TownValues.Number(t[2L]),TownValues.Number(t[3L]),TownValues.Number(t[4L]));
  private Part[] Model(string path)
  {
   if(parts.TryGetValue(path,out var known))return known;
   var source=store.Load<GameObject>(catalog.Model(path));
   if(source.GetComponentsInChildren<SkinnedMeshRenderer>(true).Length!=0)throw new InvalidOperationException("Distant source must be an original static model "+path);
   var list=new List<Part>();
   foreach(var filter in source.GetComponentsInChildren<MeshFilter>(true))
   {
    string name=filter.name;int end=name.IndexOf("_LOD",StringComparison.Ordinal);
    if(!name.StartsWith("Geometry",StringComparison.Ordinal)||end<=8)throw new InvalidOperationException("Original static geometry label changed "+path+"/"+name);
    if(!filter.gameObject.activeSelf)continue; // Preserve the original importer-selected mesh LOD; all raw variants remain in the prefab.
    if(filter.sharedMesh.subMeshCount!=1)throw new InvalidOperationException("Original imported geometry must retain one submesh "+path);
    list.Add(new Part{Mesh=filter.sharedMesh,Slot=int.Parse(name.Substring(8,end-8),System.Globalization.CultureInfo.InvariantCulture),Local=source.transform.worldToLocalMatrix*filter.transform.localToWorldMatrix});
   }
   if(list.Count==0)throw new InvalidOperationException("Original distant mesh has no geometry "+path);
   return parts[path]=list.ToArray();
  }
  private Material Material(string path)
  {
   if(materials.TryGetValue(path,out var known))return known;
   var result=new Material(store.Load<Material>(catalog.Material(path))){enableInstancing=true};materials.Add(path,result);return result;
  }
  // Full frame is prepared before replacing displayed batches. The current
  // offline integration is synchronous; future async loading must preserve this
  // all-body/socket/prop transaction before the near rig is hidden.
  public void Apply(LuaTable frame)
  {
   var next=new List<Batch>();int count=0;
   foreach(var pair in frame.Table("groups"))
   {
    var row=(LuaTable)pair.Value;var model=Model((string)row.Get("model"));var descriptors=row.Table("materials");var mats=new Material[descriptors.Count];
    for(int i=0;i<mats.Length;i++){var descriptor=(LuaTable)descriptors[(long)i+1];if(descriptor.Get("parameters")is LuaTable parameters&&parameters.Count!=0)throw new InvalidOperationException("Unmapped distant material overrides");mats[i]=Material((string)descriptor.Get("path"));}
    foreach(var part in model)if(part.Slot>=mats.Length)throw new InvalidOperationException("Original distant material slot missing");
    var instances=new List<Matrix4x4>();foreach(var instance in row.Table("instances").Values)
    {
     var pose=(LuaTable)instance;if(pose.Get("enabled")is bool enabled&&!enabled)continue;
     var scale=TownValues.Vector(pose.Table("scale"));if(scale==Vector3.zero)continue;
     instances.Add(Matrix4x4.TRS(TownValues.Vector(pose.Table("position")),Q(pose.Table("rotationXYZW")),scale));
    }
    if(instances.Count>0){count+=instances.Count;next.Add(new Batch{Parts=model,Materials=mats,Matrices=instances.ToArray(),Shadows=row.Get("castShadows")is bool shadows&&shadows});}
   }
   batches=next;InstanceCount=count;
  }
  private void LateUpdate()=>DrawForCamera(null);
  public void DrawForCamera(Camera camera)
  {
   DrawCallsLastCamera=0;
   if(InstanceCount>0&&!SystemInfo.supportsInstancing)throw new NotSupportedException("Original distant static rendering requires GPU instancing support");
   foreach(var batch in batches)foreach(var part in batch.Parts)for(int offset=0;offset<batch.Matrices.Length;offset+=1023)
   {
    int count=Math.Min(1023,batch.Matrices.Length-offset);for(int i=0;i<count;i++)draw[i]=transform.localToWorldMatrix*batch.Matrices[offset+i]*part.Local;
    var material=batch.Materials[part.Slot];if(!material.enableInstancing||!material.shader.isSupported)throw new InvalidOperationException("Original distant material instancing is unavailable "+material.name);
    Graphics.DrawMeshInstanced(part.Mesh,0,material,draw,count,null,batch.Shadows?ShadowCastingMode.On:ShadowCastingMode.Off,true,gameObject.layer,camera,LightProbeUsage.BlendProbes,null);DrawCallsLastCamera++;
   }
  }
  private void OnDestroy(){foreach(var material in materials.Values)if(material){if(Application.isPlaying)Destroy(material);else DestroyImmediate(material);}materials.Clear();}
 }
}

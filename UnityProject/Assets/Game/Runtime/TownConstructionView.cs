// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.Linq;
using MerchantKnights.Core;
using Newtonsoft.Json.Linq;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    // ConstructionView chooses all visible content. This class executes its
    // prefab/range commands against the imported original meshes, without new stages.
    public sealed class TownConstructionView:MonoBehaviour
    {
        private sealed class Range{public MeshFilter Filter;public Renderer Renderer;public Mesh Mesh;public int[] Source,Counts;public int Count=-1;}
        private sealed class Assembly{public string Prefab;public GameObject Node;public readonly List<Range> Ranges=new List<Range>();}
        private sealed class Prop{public string Kind;public GameObject Node;}
        private readonly Dictionary<string,Assembly> assemblies=new Dictionary<string,Assembly>();
        private readonly Dictionary<string,Prop> props=new Dictionary<string,Prop>();
        private TownAssetCatalog catalog;private TownAssetStore store;private Func<string,string> prefabResource,rangeJson;
        private TownTerrainView geometry;
        public int AssemblyCount=>assemblies.Count;public int PropCount=>props.Count;
        public void Bind(TownAssetCatalog source,TownAssetStore assets,Func<string,string> resolvePrefab,Func<string,string> resolveRanges)
        {
            catalog=source;store=assets;prefabResource=resolvePrefab;rangeJson=resolveRanges;
            geometry=new GameObject("OriginalConstructionGeometry").AddComponent<TownTerrainView>();geometry.transform.SetParent(transform,false);geometry.RemoveDisabledChunks=true;geometry.Bind(catalog,store);
        }
        public IEnumerable<string> RequiredModels(LuaTable frame)
        {
            foreach(LuaTable row in frame.Table("assemblies").Values)yield return prefabResource((string)row.Get("prefab"));
            foreach(LuaTable row in frame.Table("props").Values)yield return catalog.Prop((string)row.Get("prop"));
        }
        private static int? WholeInstallation(JObject ranges,int stages)
        {
            int? installed=null;
            foreach(var entry in ranges)foreach(JArray levels in (JArray)entry.Value)foreach(JArray counts in levels)
            {
                if(counts.Count!=stages)return null;int full=(int)counts[stages-1];int? first=null;
                for(int stage=0;stage<stages;stage++)
                {int count=(int)counts[stage];if(count!=0){if(count!=full)return null;if(first==null)first=stage+1;}else if(first!=null)return null;}
                if(first!=null){if(installed!=null&&installed!=first)return null;installed=first;}
            }
            return installed;
        }
        private Assembly Create(LuaTable row,GameObject prefab)
        {
            string path=(string)row.Get("prefab");int stages=(int)row.Integer("stageCount");var profile=JObject.Parse(rangeJson(path));var ranges=(JObject)profile["ranges"];
            if(ranges==null)throw new FormatException("Missing original construction ranges: "+path);
            var item=new Assembly{Prefab=path,Node=Instantiate(prefab,transform)};var root=item.Node.transform;
            try
            {
                foreach(var imported in item.Node.GetComponentsInChildren<UrhoImportedModel>(true))
                {
                    var originalNode=imported.transform.parent;string name=originalNode==root?"$":originalNode.name;
                    var indices=ranges[name]as JArray??throw new FormatException("Missing construction node ranges: "+name);
                    var temporaryNodes=profile["temporaryNodes"]as JObject;bool temporary=temporaryNodes!=null&&(bool?)temporaryNodes[name]==true;
                    // Same whole-model late-installation accommodation as ConstructionRanges.Bind.
                    int? whole=null;
                    if(!temporary)whole=WholeInstallation(new JObject{{name,indices.DeepClone()}},stages);
                    foreach(var renderer in imported.SourceLodRenderers)
                    {
                        renderer.enabled=false;var filter=renderer.GetComponent<MeshFilter>();if(!filter)throw new FormatException("Construction requires original static model: "+name);
                        string label=renderer.gameObject.name;int separator=label.IndexOf("_LOD",StringComparison.Ordinal);
                        int g=int.Parse(label.Substring(8,separator-8),System.Globalization.CultureInfo.InvariantCulture),lod=int.Parse(label.Substring(separator+4),System.Globalization.CultureInfo.InvariantCulture);
                        var counts=indices[g]?[lod]as JArray??throw new FormatException("Construction geometry/LOD range missing: "+name+"/"+label);
                        if(counts.Count!=stages)throw new FormatException("Construction stage count mismatch: "+name);
                        var source=filter.sharedMesh.triangles;var chosen=counts.Select(x=>(int)x).ToArray();
                        if(whole!=null&&chosen[stages-1]!=source.Length)for(int stage=0;stage<stages;stage++)chosen[stage]=stage+1>=whole.Value?source.Length:0;
                        if(chosen[stages-1]!=(temporary?0:source.Length))throw new FormatException("Construction final range differs from source mesh: "+name+"/"+label);
                        foreach(int count in chosen)if(count<0||count>source.Length||count%3!=0)throw new FormatException("Invalid construction triangle prefix: "+name);
                        var mesh=Instantiate(filter.sharedMesh);mesh.name="OriginalConstruction-"+name+"-"+label;filter.sharedMesh=mesh;
                        item.Ranges.Add(new Range{Filter=filter,Renderer=renderer,Mesh=mesh,Source=source,Counts=chosen});
                    }
                }
                item.Node.name="Building-"+row.Integer("buildingId");return item;
            }
            catch{Remove(item);throw;}
        }
        public void Apply(LuaTable frame,byte[] geometryDelta)
        {
            var live=new HashSet<string>();
            foreach(var entry in frame.Table("assemblies"))
            {
                string key=(string)entry.Key;var row=(LuaTable)entry.Value;live.Add(key);string path=(string)row.Get("prefab");
                if(!assemblies.TryGetValue(key,out var item)||item.Prefab!=path)
                {
                    var prefab=store.Get<GameObject>(prefabResource(path));if(!prefab)continue;
                    if(item!=null)Remove(item);item=Create(row,prefab);assemblies[key]=item;
                }
                int level=(int)row.Integer("stage");if(level<0||level>row.Integer("stageCount"))throw new FormatException("Invalid original construction stage.");
                item.Node.transform.localPosition=TownValues.Vector(row.Table("position"));
                foreach(var range in item.Ranges)
                {
                    int count=level>0?range.Counts[level-1]:0;
                    if(count!=range.Count){var indices=new int[count];Array.Copy(range.Source,indices,count);var bounds=range.Mesh.bounds;range.Mesh.SetIndices(indices,MeshTopology.Triangles,0,false);range.Mesh.bounds=bounds;range.Count=count;}
                    range.Renderer.enabled=count>0;
                }
            }
            foreach(string key in assemblies.Keys.Where(x=>!live.Contains(x)).ToArray()){Remove(assemblies[key]);assemblies.Remove(key);}
            live.Clear();
            foreach(var entry in frame.Table("props"))
            {
                string key=(string)entry.Key;var row=(LuaTable)entry.Value;live.Add(key);string kind=(string)row.Get("prop");
                if(!props.TryGetValue(key,out var item)||item.Kind!=kind)
                {
                    var prefab=store.Get<GameObject>(catalog.Prop(kind));if(!prefab)continue;
                    if(item!=null)Remove(item.Node);item=new Prop{Kind=kind,Node=Instantiate(prefab,transform)};props[key]=item;item.Node.name="Building-"+row.Integer("buildingId");
                }
                item.Node.transform.localPosition=TownValues.Vector(row.Table("position"));item.Node.transform.localScale=TownValues.Vector(row.Table("scale"));
                var q=row.Table("rotation");item.Node.transform.localRotation=new Quaternion(TownValues.Number(q[1L]),TownValues.Number(q[2L]),TownValues.Number(q[3L]),TownValues.Number(q[4L]));
            }
            foreach(string key in props.Keys.Where(x=>!live.Contains(x)).ToArray()){Remove(props[key].Node);props.Remove(key);}
            geometry.Apply(geometryDelta);
        }
        private static void Remove(GameObject node){if(!node)return;if(Application.isPlaying)Destroy(node);else DestroyImmediate(node);}
        private static void Remove(Assembly item){foreach(var range in item.Ranges)if(range.Mesh){if(Application.isPlaying)Destroy(range.Mesh);else DestroyImmediate(range.Mesh);}Remove(item.Node);}
        private void OnDestroy(){foreach(var item in assemblies.Values)foreach(var range in item.Ranges)if(range.Mesh){if(Application.isPlaying)Destroy(range.Mesh);else DestroyImmediate(range.Mesh);}}
    }
}

// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.Linq;
using MerchantKnights.Core;
using UnityEngine;
using UnityEngine.Rendering;
namespace MerchantKnights.Runtime
{
    // Original procedural buffers go through the same MKG2 renderer as terrain;
    // imported static source meshes are separate, with original transforms/tints.
    public sealed class TownDepositView:MonoBehaviour
    {
        [Serializable]private sealed class Parameters{public float[] MatDiffColor,MatSpecColor,MatEmissiveColor;}
        [Serializable]private sealed class Descriptor{public string path,technique;public bool vertexColor;public Parameters parameters;}
        private sealed class Entry{public string Model;public GameObject Root;public Renderer[] Renderers;public Material[] Materials;public string[] Paths;}
        private readonly Dictionary<string,Entry> instances=new Dictionary<string,Entry>();
        private readonly TownPickIndex pickIndex=new TownPickIndex();
        private TownDepositCatalog catalog;private TownAssetStore store;private TownTerrainView geometry;private TownAssetCatalog geometryCatalog;
        public int ModelCount=>instances.Count;
        public int GeometryVertexCount=>geometry?geometry.VertexCount:0;
        internal void CollectPickMeshes(Ray ray,List<MeshFilter> result)=>pickIndex.Collect(transform,ray,result);
        public void Bind(TownDepositCatalog source,TownAssetStore assets)
        {
            if(geometry)throw new InvalidOperationException("Deposit view already bound.");catalog=source;store=assets;
            geometryCatalog=ScriptableObject.CreateInstance<TownAssetCatalog>();geometryCatalog.Materials=source.Materials;
            var child=new GameObject("OriginalDepositAndRoadworkGeometry");child.transform.SetParent(transform,false);
            geometry=child.AddComponent<TownTerrainView>();geometry.Bind(geometryCatalog,store);
        }
        public IEnumerable<string> RequiredModels(LuaTable frame)
        {
            foreach(LuaTable row in frame.Table("models").Values)yield return catalog.Model((string)row.Get("model"));
        }
        private static Vector4 Vector(float[] a)=>new Vector4(a[0],a[1],a[2],a.Length>3?a[3]:0);
        private static void SetParameters(Material material,Descriptor d)
        {
            if(d.vertexColor)material.SetFloat("_UseVertexColor",1);
            if(d.parameters?.MatDiffColor!=null)material.SetVector("_MatDiffColor",Vector(d.parameters.MatDiffColor));
            if(d.parameters?.MatSpecColor!=null){material.SetVector("_MatSpecColor",Vector(d.parameters.MatSpecColor));material.SetVector("_SpecColor",Vector(d.parameters.MatSpecColor));}
            if(d.parameters?.MatEmissiveColor!=null)material.SetVector("_MatEmissiveColor",Vector(d.parameters.MatEmissiveColor));
        }
        private static void Delete(UnityEngine.Object value){if(Application.isPlaying)Destroy(value);else DestroyImmediate(value);}
        private static void Delete(Entry entry){foreach(var material in entry.Materials??Array.Empty<Material>())if(material)Delete(material);Delete(entry.Root);}
        public void Apply(LuaTable frame,byte[] recordedGeometry)
        {
            if(!geometry)throw new InvalidOperationException("Bind original deposit catalog before applying a frame.");
            if(geometry.Apply(recordedGeometry))pickIndex.Invalidate();
            var live=new HashSet<string>();
            foreach(var pair in frame.Table("models"))
            {
                string key=(string)pair.Key;var row=(LuaTable)pair.Value;string model=(string)row.Get("model");live.Add(key);
                if(instances.TryGetValue(key,out var entry)&&entry.Model!=model){Remove(entry);instances.Remove(key);entry=null;}
                if(entry==null)
                {
                    var source=store.Load<GameObject>(catalog.Model(model));var root=Instantiate(source,transform);root.name=key;
                    entry=new Entry{Model=model,Root=root,Renderers=root.GetComponentsInChildren<Renderer>(true)};instances.Add(key,entry);
                }
                var q=row.Table("rotation");var rotation=new Quaternion(TownValues.Number(q[1L]),TownValues.Number(q[2L]),TownValues.Number(q[3L]),TownValues.Number(q[4L]));
                pickIndex.SetPose(entry.Root.transform,TownValues.Vector(row.Table("position")),rotation,TownValues.Vector(row.Table("scale")));
                var materialRows=row.Table("materials");var descriptors=Enumerable.Range(1,materialRows.Count).Select(i=>JsonUtility.FromJson<Descriptor>((string)materialRows[(long)i])).ToArray();
                if(descriptors.Length==0)throw new InvalidOperationException("Original geological model has no material: "+model);
                var paths=descriptors.Select(x=>x.path).ToArray();
                if(entry.Paths==null||!entry.Paths.SequenceEqual(paths))
                {
                    foreach(var old in entry.Materials??Array.Empty<Material>())if(old)Delete(old);
                    entry.Materials=descriptors.Select(d=>new Material(store.Load<Material>(catalog.Material(d.path)))).ToArray();entry.Paths=paths;
                    // The importer preserves each original geometry index in GeometryN_LODM.
                    foreach(var renderer in entry.Renderers)
                    {
                        string name=renderer.gameObject.name;int end=name.IndexOf("_LOD",StringComparison.Ordinal);
                        if(!name.StartsWith("Geometry",StringComparison.Ordinal)||end<=8)throw new InvalidOperationException("Original model geometry label changed: "+name);
                        int slot=int.Parse(name.Substring(8,end-8),System.Globalization.CultureInfo.InvariantCulture);
                        if(slot>=entry.Materials.Length)throw new InvalidOperationException("Original geological material slot missing: "+model+" g"+slot);
                        renderer.sharedMaterial=entry.Materials[slot];
                    }
                }
                for(int i=0;i<entry.Materials.Length;i++)SetParameters(entry.Materials[i],descriptors[i]);
                bool shadow=row.Get("castShadows")is bool cast&&cast;
                foreach(var renderer in entry.Renderers)renderer.shadowCastingMode=shadow?ShadowCastingMode.On:ShadowCastingMode.Off;
            }
            foreach(string key in instances.Keys.Where(x=>!live.Contains(x)).ToArray()){Remove(instances[key]);instances.Remove(key);}
        }
        private void Remove(Entry entry){pickIndex.RemovePose(entry.Root.transform);Delete(entry);}
        private void OnDestroy(){foreach(var entry in instances.Values)foreach(var material in entry.Materials??Array.Empty<Material>())if(material)Delete(material);if(geometryCatalog)Delete(geometryCatalog);}
    }
}

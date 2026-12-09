// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.Linq;
using MerchantKnights.Core;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    public sealed class TownBuildingView:MonoBehaviour
    {
        private TownBuildingAsset definition;private GameObject exterior,interior;private string exteriorPath,interiorPath;
        private readonly Dictionary<string,Transform[]> names=new Dictionary<string,Transform[]>();
        private Bounds exteriorBounds;
        private bool hasExteriorBounds;
        public bool Detailed=>interior&&interior.activeSelf;
        public Transform DetailRoot=>interior?interior.transform:null;
        public void Bind(TownBuildingAsset asset){definition=asset;}
        public string RequiredInterior(long recipe)=>definition.InteriorFor(recipe).Resource;
        public void Apply(LuaTable row,bool detailed,TownAssetStore store)
        {
            bool bound=row.Get("boundDeposit")is bool hasDeposit&&hasDeposit;
            string shellPath=definition.ExteriorFor(bound);
            if(!exterior||exteriorPath!=shellPath)
            {
                var prefab=store.Get<GameObject>(shellPath);
                if(prefab)
                {
                    if(exterior)Remove(exterior);
                    exterior=Instantiate(prefab,transform);exteriorPath=shellPath;
                    hasExteriorBounds=false;
                    var inverse=exterior.transform.worldToLocalMatrix;
                    foreach(var filter in exterior.GetComponentsInChildren<MeshFilter>(true))
                    {
                        if(!filter.sharedMesh)continue;
                        var meshBounds=TownPickIndex.TransformBounds(filter.sharedMesh.bounds,inverse*filter.transform.localToWorldMatrix);
                        if(hasExteriorBounds)exteriorBounds.Encapsulate(meshBounds);
                        else{exteriorBounds=meshBounds;hasExteriorBounds=true;}
                    }
                }
            }
            var variant=definition.InteriorFor(row.Integer("recipeIndex"),bound);
            if(detailed&&(!interior||interiorPath!=variant.Resource))
            {
                var prefab=store.Get<GameObject>(variant.Resource);
                if(prefab)
                {
                    if(interior)Remove(interior);interior=Instantiate(prefab,transform);interiorPath=variant.Resource;names.Clear();
                    foreach(var group in interior.GetComponentsInChildren<Transform>(true).GroupBy(x=>x.name))names.Add(group.Key,group.ToArray());
                }
            }
            bool ready=detailed&&interior&&interiorPath==variant.Resource;
            if(exterior)exterior.SetActive(!ready);if(interior)interior.SetActive(ready);
            if(ready&&row.Get("roofVisibility")is LuaTable roofs)
                foreach(var entry in roofs)if(names.TryGetValue((string)entry.Key,out var nodes))foreach(var node in nodes)node.gameObject.SetActive((bool)entry.Value);
            if(ready&&row.Get("nodes")is LuaTable motion)
                foreach(var entry in motion)if(names.TryGetValue((string)entry.Key,out var nodes))
                {
                    var value=(LuaTable)entry.Value;var node=nodes[0];node.localPosition=TownValues.Vector(value.Table("position"));node.localScale=TownValues.Vector(value.Table("scale"));
                    if(value.Get("enabled")is bool enabled)node.gameObject.SetActive(enabled);
                    var q=value.Table("rotation");node.localRotation=new Quaternion(TownValues.Number(q[1L]),TownValues.Number(q[2L]),TownValues.Number(q[3L]),TownValues.Number(q[4L]));
                }
        }
        public Transform Parent(string name)
        {
            if(string.IsNullOrEmpty(name))return DetailRoot;
            return names.TryGetValue(name,out var nodes)?nodes.FirstOrDefault():null;
        }
        internal bool MayHitExterior(Transform child,Ray ray)
        {
            // Recorded doors, rooms and workpieces use the live interior.
            return !exterior||child!=exterior.transform||!hasExteriorBounds||exteriorBounds.IntersectRay(TownPickIndex.LocalRay(child,ray));
        }
        private static void Remove(GameObject value){if(Application.isPlaying)Destroy(value);else DestroyImmediate(value);}
    }
}

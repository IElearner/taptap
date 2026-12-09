// SPDX-License-Identifier: AGPL-3.0-only
using System.Collections.Generic;
using System.Linq;
using MerchantKnights.Core;
using UnityEngine;
using UnityEngine.Rendering;

namespace MerchantKnights.Runtime
{
    public sealed class TownEnvironmentView:MonoBehaviour
    {
        private readonly Dictionary<long,GameObject> instances=new Dictionary<long,GameObject>();
        private readonly Dictionary<long,string> kinds=new Dictionary<long,string>();
        private readonly TownPickIndex pickIndex=new TownPickIndex();
        public int InstanceCount=>instances.Count;
        internal void CollectPickMeshes(Ray ray,List<MeshFilter> result)=>pickIndex.Collect(transform,ray,result);
        public IEnumerable<string> RequiredModels(LuaTable frame,TownAssetCatalog catalog)
        {
            foreach(LuaTable row in frame.Table("instances").Values)yield return catalog.EnvironmentProp((string)row.Get("kind"));
        }
        public void Apply(LuaTable frame,TownAssetCatalog catalog,TownAssetStore store)
        {
            var live=new HashSet<long>();
            foreach(var entry in frame.Table("instances"))
            {
                long id=(long)entry.Key;live.Add(id);var row=(LuaTable)entry.Value;
                string kind=(string)row.Get("kind");
                if(instances.TryGetValue(id,out var previous)&&kinds[id]!=kind)
                {
                    Remove(id,previous);
                }
                if(!instances.TryGetValue(id,out var instance))
                {
                    var prefab=store.Get<GameObject>(catalog.EnvironmentProp((string)row.Get("kind")));if(!prefab)continue;
                    instance=Instantiate(prefab,transform);instance.name="OriginalEnvironment-"+row.Get("kind")+"-"+id;instances.Add(id,instance);
                    kinds.Add(id,kind);
                    bool shadow=row.Get("castShadows")is bool cast&&cast;
                    foreach(var renderer in instance.GetComponentsInChildren<Renderer>())renderer.shadowCastingMode=shadow?ShadowCastingMode.On:ShadowCastingMode.Off;
                }
                var rotation=row.Table("rotation");var orientation=new Quaternion(TownValues.Number(rotation[1L]),TownValues.Number(rotation[2L]),TownValues.Number(rotation[3L]),TownValues.Number(rotation[4L]));
                pickIndex.SetPose(instance.transform,TownValues.Vector(row.Table("position")),orientation,TownValues.Vector(row.Table("scale")));
            }
            foreach(long id in instances.Keys.Where(x=>!live.Contains(x)).ToArray())Remove(id,instances[id]);
        }
        private void Remove(long id,GameObject instance)
        {
            pickIndex.RemovePose(instance.transform);
            instance.SetActive(false);if(Application.isPlaying)Destroy(instance);else DestroyImmediate(instance);
            instances.Remove(id);kinds.Remove(id);
        }
    }
}

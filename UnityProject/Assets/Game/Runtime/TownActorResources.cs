// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections;
using System.Collections.Generic;
using MerchantKnights.Core;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    // Original Request/Pump chooses dependencies. Unity completion alone unlocks them.
    public sealed class TownActorResources
    {
        private readonly Dictionary<string,string> models=new Dictionary<string,string>(),materials=new Dictionary<string,string>(),animations=new Dictionary<string,string>();
        private readonly HashSet<string> pending=new HashSet<string>();private readonly TownAssetStore store;private readonly LuaAuthority authority;
        private static void Index(Dictionary<string,string> map,TownResource[] rows){foreach(var row in rows??Array.Empty<TownResource>())if(!map.ContainsKey(row.LegacyPath))map.Add(row.LegacyPath,row.Resource);}
        public TownActorResources(TownAssetCatalog town,TownProductionObjectCatalog objects,TownDistantActorCatalog distant,TownMountedCatalog mounted,TownAssetStore assets,LuaAuthority source)
        {
            store=assets;authority=source;foreach(var actor in town.Actors)if(!models.ContainsKey(actor.Model))models.Add(actor.Model,actor.Resource);
            foreach(var actor in town.AlternateActors)if(!models.ContainsKey(actor.Model))models.Add(actor.Model,actor.Resource);
            Index(models,objects.Models);Index(models,distant.Models);Index(materials,town.ReadinessMaterials);Index(materials,town.Materials);Index(materials,objects.Materials);Index(materials,distant.Materials);Index(animations,town.Animations);Index(animations,mounted.Animations);
        }
        public static IEnumerable<LuaTable> Requests(LuaTable frame)
        {
            var source=frame.Get("actorReadiness")as LuaTable??frame.Get("distantActors")as LuaTable;
            if(source?.Get("requests")is LuaTable rows)foreach(LuaTable row in rows.Values)yield return row;
        }
        private string Resolve(string kind,string path)
        {
            var map=kind=="Model"?models:kind=="Animation"?animations:kind=="Material"?materials:null;
            if(map==null||!map.TryGetValue(path,out string resource))throw new InvalidOperationException("Unmapped original actor resource "+kind+":"+path);
            return resource;
        }
        public bool Begin(LuaTable row)=>pending.Add((string)row.Get("key"));
        private void Complete(string key)=>authority.ActorResourcesReady(new LuaTable{[1L]=key});
        public IEnumerator Load(LuaTable row)
        {
            string key=(string)row.Get("key");
            try
            {
                string kind=(string)row.Get("kind"),path=Resolve(kind,(string)row.Get("path"));
                if(kind=="Model")yield return store.LoadAsync<GameObject>(path);else if(kind=="Animation")yield return store.LoadAsync<UrhoAnimationAsset>(path);else yield return store.LoadAsync<Material>(path);
                Complete(key);
            }
            finally{pending.Remove(key);}
        }
        public void LoadSynchronously(LuaTable row)
        {
            string key=(string)row.Get("key");
            try
            {
                string kind=(string)row.Get("kind"),path=Resolve(kind,(string)row.Get("path"));
                if(kind=="Model")store.Load<GameObject>(path);else if(kind=="Animation")store.Load<UrhoAnimationAsset>(path);else store.Load<Material>(path);
                Complete(key);
            }
            finally{pending.Remove(key);}
        }
        public static bool EntryReady(LuaTable frame)
        {
            if(frame.Get("actorReadiness")is LuaTable ready)foreach(LuaTable row in ready.Table("actors").Values)if(!(row.Get("ready")is bool value)||!value)return false;
            if(frame.Get("distantActors")is LuaTable distant)
            {
                if(distant.Get("carrierEntryReady")is bool carrierReady&&!carrierReady)return false;
                foreach(LuaTable row in distant.Table("actors").Values)
                    if(row.Get("handled")is bool handled&&handled&&!(row.Get("ready")is bool visible&&visible))return false;
            }
            return true;
        }
    }
}

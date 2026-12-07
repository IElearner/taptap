// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    [Serializable] public sealed class TownBuildingAsset { public string Kind, Exterior, Interior; public string[] RoofNodes; }
    [Serializable] public sealed class TownActorAsset { public string Key, Role, SimulationRole, Model, Resource; }
    [Serializable] public sealed class TownResource { public string LegacyPath, Resource; }
    public sealed class TownAssetCatalog : ScriptableObject
    {
        public TownBuildingAsset[] Buildings;
        public TownActorAsset[] Actors, AlternateActors;
        public TownResource[] Animations, Materials, Props;
        [TextArea] public string SkeletonMetadata;
        public string SourceManifestSha256;
        private Dictionary<string,TownBuildingAsset> buildings;
        private Dictionary<string,TownActorAsset> actors;
        private Dictionary<string,string> animations, materials, props;
        public TownBuildingAsset Building(string kind)
        {
            if(buildings==null){buildings=new Dictionary<string,TownBuildingAsset>();foreach(var row in Buildings)buildings.Add(row.Kind,row);}
            if(!buildings.TryGetValue(kind,out var entry))throw new InvalidOperationException("Missing adopted building: "+kind);
            return entry;
        }
        public TownActorAsset Actor(string role,string buildingKind)
        {
            if(actors==null){actors=new Dictionary<string,TownActorAsset>();foreach(var row in Actors)actors.Add(row.Key,row);}
            if(buildingKind!=null&&actors.TryGetValue("@"+buildingKind,out var specialized)&&specialized.SimulationRole==role)return specialized;
            if(!actors.TryGetValue(role,out var entry))throw new InvalidOperationException("Missing adopted actor: "+role);
            return entry;
        }
        public TownActorAsset Model(string path)
        {
            foreach(var row in Actors)if(row.Model==path)return row;
            foreach(var row in AlternateActors)if(row.Model==path)return row;
            throw new InvalidOperationException("Missing original actor model: "+path);
        }
        public string Prop(string kind)
        {
            if(props==null){props=new Dictionary<string,string>();foreach(var row in Props)props.Add(row.LegacyPath,row.Resource);}
            if(!props.TryGetValue(kind,out var resource))throw new InvalidOperationException("Missing original environment prop: "+kind);
            return resource;
        }
        public string Animation(string path)
        {
            if(animations==null){animations=new Dictionary<string,string>();foreach(var row in Animations)animations.Add(row.LegacyPath,row.Resource);}
            if(!animations.TryGetValue(path,out var resource))throw new InvalidOperationException("Missing adopted animation: "+path);
            return resource;
        }
        public string Material(string path)
        {
            if(materials==null){materials=new Dictionary<string,string>();foreach(var row in Materials)materials.Add(row.LegacyPath,row.Resource);}
            if(!materials.TryGetValue(path,out var resource))throw new InvalidOperationException("Missing adopted material: "+path);
            return resource;
        }
    }
}

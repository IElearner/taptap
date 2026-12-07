// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.Linq;
using MerchantKnights.Core;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    // Same final-socket frame, correction, scaled grip and cargo rotation as SkinnedActors.Attach.
    public sealed class TownAttachments:MonoBehaviour
    {
        private sealed class Item{public string Prop;public GameObject Node;}
        private readonly Dictionary<string,Transform> sockets=new Dictionary<string,Transform>();
        private readonly Dictionary<string,Item> items=new Dictionary<string,Item>();
        public int Count=>items.Count;
        public Transform Node(string key)=>items.TryGetValue(key,out var item)&&item.Node?item.Node.transform:null;
        public void Bind(UrhoImportedModel source){sockets.Clear();foreach(var bone in source.Bones)sockets.Add(bone.name,bone);}
        private static Quaternion Q(LuaTable value)=>new Quaternion(TownValues.Number(value[1L]),TownValues.Number(value[2L]),TownValues.Number(value[3L]),TownValues.Number(value[4L]));
        public void Apply(LuaTable records,TownAssetCatalog catalog,TownAssetStore store)
        {
            var live=new HashSet<string>();
            if(records!=null)foreach(var entry in records)
            {
                string key=(string)entry.Key;live.Add(key);var row=(LuaTable)entry.Value;string prop=(string)row.Get("prop");
                if(!items.TryGetValue(key,out var item)||item.Prop!=prop)
                {
                    var prefab=store.Get<GameObject>(catalog.Prop(prop));if(!prefab)continue;
                    if(item!=null)Remove(item.Node);
                    item=new Item{Prop=prop,Node=Instantiate(prefab,transform)};item.Node.name="OriginalAttachment-"+key+"-"+prop;items[key]=item;
                }
                Vector3 scale=TownValues.Vector(row.Table("scale"));var node=item.Node.transform;
                if(row.Get("world")is bool world&&world)
                {
                    node.position=TownValues.Vector(row.Table("position"));node.rotation=Q(row.Table("rotation"));node.localScale=scale;continue;
                }
                string name=(string)row.Get("socket");if(!sockets.TryGetValue(name,out var socket))throw new InvalidOperationException("Missing original attachment socket "+name);
                Quaternion rotation=socket.rotation*Q(row.Table("correction"));bool authored=row.Get("authored")is bool own&&own;
                if(!authored)
                {
                    if(row.Get("localRotation")is LuaTable local)rotation*=Q(local);
                    if(key=="cargo")rotation=Quaternion.Slerp(rotation,transform.rotation,TownValues.Number(row.Get("rootBlend")));
                }
                node.rotation=rotation;node.position=socket.position-rotation*Vector3.Scale(TownValues.Vector(row.Table("grip")),scale);node.localScale=scale;
            }
            foreach(string key in items.Keys.Where(x=>!live.Contains(x)).ToArray()){Remove(items[key].Node);items.Remove(key);}
        }
        private static void Remove(GameObject value){if(Application.isPlaying)Destroy(value);else DestroyImmediate(value);}
    }
}

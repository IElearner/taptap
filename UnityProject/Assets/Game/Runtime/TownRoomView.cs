// SPDX-License-Identifier: AGPL-3.0-only
using System.Collections.Generic;
using MerchantKnights.Core;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    // Original SDK graphs carry the actual fixture, dish, utensil and animal nodes.
    // Architecture and production workpieces are excluded by the Lua room recorder.
    public sealed class TownRoomView:MonoBehaviour
    {
        private TownProductionObjectView objects;
        public void Bind(TownProductionObjectCatalog catalog,TownAssetStore store)
        {
            objects=gameObject.AddComponent<TownProductionObjectView>();objects.Bind(catalog,store);
        }
        public void Apply(LuaTable frame,byte[] geometry,IEnumerable<string> attachmentSourceNodes=null)
        {
            var held=new HashSet<string>();
            if(attachmentSourceNodes!=null)foreach(string key in attachmentSourceNodes)held.Add(key);
            if(frame.Get("heldSourceNodes")is LuaTable owners)foreach(var entry in owners)held.Add((string)entry.Key);
            objects.BeginFrame();
            foreach(var entry in frame.Table("rooms"))
            {
                var room=(LuaTable)entry.Value;if(room.Get("visible")is bool visible&&!visible)continue;
                var graph=room.Table("graph");var shown=new LuaTable();
                foreach(var part in graph)
                {
                    var row=(LuaTable)part.Value;
                    if(held.Contains((string)part.Key)){var hidden=new LuaTable();foreach(var field in row)hidden[field.Key]=field.Value;hidden["enabled"]=false;shown[part.Key]=hidden;}
                    else shown[part.Key]=row;
                }
                objects.ApplyGraph("room:"+entry.Key,shown,(string)room.Get("nodeKey"),transform,false,false);
            }
            objects.ApplyGeometry(geometry);objects.EndFrame();
        }
    }
}

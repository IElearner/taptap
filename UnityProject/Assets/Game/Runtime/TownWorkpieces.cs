// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.Linq;
using MerchantKnights.Core;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    public sealed class TownWorkpieces:MonoBehaviour
    {
        private sealed class Item{public string Prop;public GameObject Node;}
        private readonly Dictionary<string,Item> items=new Dictionary<string,Item>();
        public int VisibleCount=>items.Values.Count(x=>x.Node&&x.Node.activeInHierarchy);
        public Transform Node(string key)=>items.TryGetValue(key,out var item)&&item.Node?item.Node.transform:null;
        public void Apply(LuaTable records,TownAssetCatalog catalog,TownAssetStore store,Func<long,TownBuildingView> building)
        {
            var live=new HashSet<string>();
            if(records!=null)foreach(var entry in records)
            {
                string key=(string)entry.Key;var row=(LuaTable)entry.Value;var view=building(row.Integer("building"));live.Add(key);
                items.TryGetValue(key,out var item);
                if(!view||!view.Detailed){if(item!=null&&item.Node)item.Node.SetActive(false);continue;}
                var parent=view.Parent(row.Get("parentNode")as string);if(!parent)throw new InvalidOperationException("Original workpiece parent node missing.");
                string prop=(string)row.Get("prop");
                if(item==null||!item.Node||item.Prop!=prop)
                {
                    if(item?.Node)
                    {
                        item.Node.SetActive(false);Remove(item.Node);items.Remove(key);
                    }
                    var prefab=store.Get<GameObject>(catalog.Prop(prop));if(!prefab)continue;
                    item=new Item{Prop=prop,Node=Instantiate(prefab,parent)};item.Node.name="OriginalWorkpiece-"+prop+"-"+key;items[key]=item;
                }
                item.Node.SetActive(true);var node=item.Node.transform;node.SetParent(parent,false);node.localPosition=TownValues.Vector(row.Table("position"));node.localScale=TownValues.Vector(row.Table("scale"));
                var q=row.Table("rotation");node.localRotation=new Quaternion(TownValues.Number(q[1L]),TownValues.Number(q[2L]),TownValues.Number(q[3L]),TownValues.Number(q[4L]));
            }
            foreach(string key in items.Keys.Where(x=>!live.Contains(x)).ToArray()){Remove(items[key].Node);items.Remove(key);}
        }
        private static void Remove(GameObject value){if(Application.isPlaying)Destroy(value);else DestroyImmediate(value);}
    }
}

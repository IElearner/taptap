// SPDX-License-Identifier: AGPL-3.0-only
using System.Collections.Generic;
using MerchantKnights.Core;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    public sealed class TownRigView:MonoBehaviour
    {
        private UrhoPoseSampler sampler;private UrhoImportedModel model;private TownAttachments attachments;
        public int AttachmentCount=>attachments?attachments.Count:0;
        public string ModelPath;
        public void Bind(string source){ModelPath=source;model=GetComponent<UrhoImportedModel>();sampler=gameObject.AddComponent<UrhoPoseSampler>();sampler.Bind(model);attachments=gameObject.AddComponent<TownAttachments>();attachments.Bind(model);}
        public void Apply(LuaTable row,TownAssetCatalog catalog,TownAssetStore store)
        {
            transform.localPosition=TownValues.Vector(row.Table("position"));transform.localRotation=Quaternion.Euler(0,TownValues.Heading(row),0);
            gameObject.SetActive(!(row.Get("visible")is bool visible)||visible);
            var animation=row.Table("animation");
            if(animation.Get("stance")is LuaTable stance && row.Get("mode")as string!="walk")transform.localPosition+=transform.localRotation*TownValues.Vector(stance);
            transform.localPosition+=Vector3.up*TownValues.Number(animation.Get("supportOffset"));
            sampler.ResetBindPose();
            foreach(var value in animation.Table("layers").Values)
            {
                var layer=(LuaTable)value;string path=catalog.Animation((string)layer.Get("file"));
                var clip=store.Get<UrhoAnimationAsset>(path);if(!clip)continue;
                var excluded=new HashSet<string>();foreach(var entry in layer.Table("excluded"))if(entry.Value is bool excludedBone&&excludedBone)excluded.Add((string)entry.Key);
                sampler.SetLayerAnimation(clip);sampler.SampleLayer(TownValues.Number(layer.Get("time")),1,excluded);
            }
            attachments.Apply(animation.Get("attachments")as LuaTable,catalog,store);
        }
    }
}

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
        public Transform AttachmentNode(string key)=>attachments?attachments.Node(key):null;
        public string ModelPath;
        public Transform UnitRoot;
        public void Bind(string source){ModelPath=source;model=GetComponent<UrhoImportedModel>();sampler=gameObject.AddComponent<UrhoPoseSampler>();sampler.Bind(model);attachments=gameObject.AddComponent<TownAttachments>();attachments.Bind(model);}
        public void Apply(LuaTable row,TownAssetCatalog catalog,TownAssetStore store)
        {
            var root=UnitRoot?UnitRoot:transform;root.localPosition=TownValues.Vector(row.Table("position"));root.localRotation=Quaternion.Euler(0,TownValues.Heading(row),0);
            if(UnitRoot){transform.localPosition=row.Get("riderRootOffset")is LuaTable rider?TownValues.Vector(rider):Vector3.zero;transform.localRotation=Quaternion.identity;}
            root.gameObject.SetActive(!(row.Get("visible")is bool visible)||visible);
            var animation=row.Table("animation");
            if(animation.Get("stance")is LuaTable stance && row.Get("mode")as string!="walk")transform.localPosition+=(UnitRoot?Quaternion.identity:transform.localRotation)*TownValues.Vector(stance);
            transform.localPosition+=Vector3.up*TownValues.Number(animation.Get("supportOffset"));
            OriginalPoseTransition.Sample(sampler,animation.Table("layers"),catalog,store);
            attachments.Apply(animation.Get("attachments")as LuaTable,catalog,store);
        }
    }
}

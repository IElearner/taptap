// SPDX-License-Identifier: AGPL-3.0-only
using System.Linq;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;

namespace MerchantKnights.Tests
{
    public sealed class ProductionAttachmentTests
    {
        [OneTimeSetUp]public void Prepare()=>MerchantKnights.Editor.PrepareTownCatalog.Run();
        [Test]public void ToolAndCargoPresentationRuns1000TicksWithoutChangingAnyAuthorityState()
        {
            var root=new GameObject("ProductionAttachmentsTest");var game=root.AddComponent<TownSession>();game.AutoStart=false;
            using var reference=new LuaAuthority(Resources.Load<TextAsset>("LegacyAuthority.lua").text,true);reference.NewGame("peace","normal",17);reference.SetDisplaySpeed(1);
            try
            {
                game.InitializeSynchronously();Assert.That(root.GetComponentsInChildren<TownRigView>().Sum(x=>x.AttachmentCount),Is.EqualTo(3),"Original opening builders hold their shovels.");
                bool cargoSeen=false;
                for(int i=0;i<1000;i++)
                {
                    game.Advance(.1);
                    foreach(LuaTable unit in game.PoseFrame.Table("units").Values)
                        if(unit.Table("animation").Get("attachments")is LuaTable attachments&&attachments.ContainsKey("cargo"))cargoSeen=true;
                }
                reference.Step(1000);game.Authority.Check();Assert.That(cargoSeen,Is.True,"The existing formal opening must exercise an actual cargo transfer.");
                Assert.That(game.Authority.Snapshot(),Is.EqualTo(reference.Snapshot()),"Rendering tools and cargo must not change production, inventory, actor or cargo ownership.");
            }
            finally{Object.DestroyImmediate(root);}
        }
    }
}

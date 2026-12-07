// SPDX-License-Identifier: AGPL-3.0-only
using System.Linq;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;
namespace MerchantKnights.Tests
{
 public sealed class MilitaryAttachmentTests
 {
  [Test]public void ActualInitialMasterArmyRendersSelectedOriginalWeaponsWithoutAuthorityEdits()
  {
   var root=new GameObject("ActualMasterArmyWeaponRegression");var game=root.AddComponent<TownSession>();game.AutoStart=false;game.Mode="conquest";game.Difficulty="master";game.Seed=17;
   using var reference=new LuaAuthority(Resources.Load<TextAsset>("LegacyAuthority.lua").text,true);reference.NewGame("conquest","master",17);reference.SetDisplaySpeed(1);
   try
   {
    game.InitializeSynchronously();int soldiers=0,nearSoldiers=0,visibleWeapons=0;
    foreach(var entry in game.PoseFrame.Table("units"))
    {
     var row=(LuaTable)entry.Value;if(!(row.Get("military")is bool military)||!military||(row.Get("team")as string??"player")!="player")continue;soldiers++;
     if(!(row.Get("nearVisible")is bool near)||!near)continue;nearSoldiers++;
     var records=row.Table("animation").Get("attachments")as LuaTable;Assert.That(records,Is.Not.Null,"Actual master soldier has no recorded original attachments.");
     var weapons=records.Where(x=>((string)x.Key).StartsWith("weapon")).ToArray();Assert.That(weapons.Length,Is.GreaterThan(0),"Original military equipment add selection must run before the worker/cargo segment.");
     var unit=root.transform.Find("Unit-"+entry.Key);Assert.That(unit,Is.Not.Null);var rig=unit.GetComponentInChildren<TownRigView>(true);Assert.That(rig,Is.Not.Null,"This test exercises actual near Generic rigs, not manually created weapons.");
     foreach(var weapon in weapons)
     {
      var node=rig.AttachmentNode((string)weapon.Key);Assert.That(node,Is.Not.Null,"Selected original weapon must reach TownAttachments.");Assert.That(node.gameObject.activeInHierarchy,Is.True);
      Assert.That(node.GetComponentsInChildren<Renderer>(false).Any(x=>x.enabled),Is.True,"Selected original weapon must have actual enabled imported mesh draws.");visibleWeapons++;
     }
    }
    Assert.That(soldiers,Is.GreaterThan(0));Assert.That(nearSoldiers,Is.GreaterThan(0),"The real default initial master view must exercise at least one selected near soldier; no test visibility override is applied.");Assert.That(visibleWeapons,Is.GreaterThanOrEqualTo(nearSoldiers));
    Assert.That(game.Authority.Snapshot(),Is.EqualTo(reference.Snapshot()),"Rendering the actual master army cannot change world, actors or cargo.");
    var snapshot=game.Authority.Snapshot();game.Advance(0);Assert.That(game.Authority.Snapshot(),Is.EqualTo(snapshot));game.Authority.Check();
   }
   finally{Object.DestroyImmediate(root);}
  }
 }
}

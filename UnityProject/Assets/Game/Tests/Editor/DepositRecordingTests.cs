// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using System.Linq;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;
namespace MerchantKnights.Tests
{
    public sealed class DepositRecordingTests
    {
        [OneTimeSetUp]public void Prepare()=>MerchantKnights.Editor.PrepareDepositCatalog.Run();
        private static string Quote(string value)=>"[====["+value+"]====]";
        [Test]public void OriginalReviewGeologyRendersWithoutChangingAuthorityAndDoesNotResendUnchangedGeometry()
        {
            using var vm=new NativeLuaState();vm.Execute(Resources.Load<TextAsset>("LegacyAuthority.lua").text);
            vm.Execute("d=(function()\n"+Resources.Load<TextAsset>("LegacyDeposits.lua").text+"\nend)();d.Configure(cjson.decode("+Quote(Resources.Load<TextAsset>("LegacyDepositsData").text)+"));return ''");
            vm.Execute("__mk_files['saves/peace-population-300.json']="+Quote(Resources.Load<TextAsset>("Reviews/peace300").text)+";s=assert(require('game.Persistence').ReadPeace300Review());function saved()return require('platform.Codec').Encode({world=require('sim.Game').Snapshot(s.authority),actors=s.actors,cargo=s.cargo},7)end;return ''");
            string before=vm.Execute("return saved()");var frame=(LuaTable)ExactSaveCodec.Decode(vm.Execute("return d.Frame(s.view)")).Data;
            Assert.That(frame.Table("audit").Table("deposits").Count,Is.EqualTo(56));Assert.That(vm.Execute("return saved()"),Is.EqualTo(before));
            var bytes=vm.ExecuteBytes("return d.Geometry()");Assert.That(RecordedGeometry.Decode(bytes).All(x=>x.Name.StartsWith("/OriginalDeposits/",StringComparison.Ordinal)),Is.True);
            var root=new GameObject("OriginalDepositTest");
            try
            {
                var view=root.AddComponent<TownDepositView>();var store=new TownAssetStore();view.Bind(Resources.Load<TownDepositCatalog>("Deposits/catalog"),store);
                foreach(string path in view.RequiredModels(frame))Assert.That(store.Load<GameObject>(path).GetComponent<UrhoImportedModel>(),Is.Not.Null);
                view.Apply(frame,bytes);Assert.That(view.ModelCount,Is.EqualTo(36));Assert.That(view.GeometryVertexCount,Is.GreaterThan(1000));
                var repeat=(LuaTable)ExactSaveCodec.Decode(vm.Execute("return d.Frame(s.view)")).Data;var delta=vm.ExecuteBytes("return d.Geometry()");
                Assert.That(delta.Length,Is.EqualTo(8));view.Apply(repeat,delta);Assert.That(view.ModelCount,Is.EqualTo(36));
                UnityEngine.Object.DestroyImmediate(root);root=new GameObject("OriginalDepositRebuiltTest");
                vm.Execute("d.Reset();return ''");var rebuilt=(LuaTable)ExactSaveCodec.Decode(vm.Execute("return d.Frame(s.view)")).Data;
                var full=vm.ExecuteBytes("return d.Geometry()");
                Assert.That(RecordedGeometry.Decode(full).Length,Is.GreaterThan(0),"A replacement renderer for the same world needs all original geometry again.");
                view=root.AddComponent<TownDepositView>();view.Bind(Resources.Load<TownDepositCatalog>("Deposits/catalog"),store);view.Apply(rebuilt,full);Assert.That(view.ModelCount,Is.EqualTo(36));
                Assert.That(vm.Execute("return saved()"),Is.EqualTo(before));
            }
            finally{UnityEngine.Object.DestroyImmediate(root);}
        }
        [Test]public void OriginalBridgeAndRoadworkFixtureRetainsSourceCoordinatesAndDeliveredPropModels()
        {
            string game=Path.GetFullPath(Path.Combine(Application.dataPath,"../.."));
            var frame=(LuaTable)ExactSaveCodec.Decode(File.ReadAllText(Path.Combine(game,".local-fixtures/bridge-roadwork.exact2.json"))).Data;
            Assert.That(frame.Table("models").Count,Is.EqualTo(2));Assert.That(frame.Table("audit").Table("roads").Count,Is.EqualTo(6));
            var chunks=RecordedGeometry.Decode(File.ReadAllBytes(Path.Combine(game,".local-fixtures/bridge-roadwork.mkg")));
            Assert.That(chunks.Count(x=>x.Enabled&&x.Name.Contains("Roadwork_")),Is.GreaterThanOrEqualTo(6));
            Assert.That(chunks.Where(x=>x.Enabled).SelectMany(x=>x.Groups).All(x=>x.Count%3==0),Is.True);
        }
    }
}

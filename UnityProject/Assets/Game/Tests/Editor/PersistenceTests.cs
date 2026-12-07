// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using System.Text.RegularExpressions;
using MerchantKnights.Core;
using NUnit.Framework;
using UnityEngine;

namespace MerchantKnights.Tests
{
    public sealed class PersistenceTests
    {
        private string directory;
        [SetUp]public void Create(){directory=Path.Combine(Path.GetTempPath(),"merchant-knights-save-test-"+Guid.NewGuid().ToString("N"));}
        [TearDown]public void Remove(){if(Directory.Exists(directory))Directory.Delete(directory,true);}
        [Test]public void AlternatingGenerationsRecoverTheLastGoodFileAfterTruncation()
        {
            var files=new DiskSaveFiles(directory);var store=new GenerationSaveStore(files);
            Assert.That(store.Read("save-1").Missing,Is.True);
            store.Write("save-1",new LuaTable{["tick"]=10L});store.Write("save-1",new LuaTable{["tick"]=20L});
            Assert.That(store.Read("save-1").Envelope.Generation,Is.EqualTo(2));
            File.WriteAllText(Path.Combine(directory,GenerationSaveStore.Filename("save-1",2)),"truncated");
            Assert.That(((LuaTable)store.Read("save-1").Envelope.Data).Integer("tick"),Is.EqualTo(10));
            store.Write("save-1",new LuaTable{["tick"]=30L});
            Assert.That(((LuaTable)store.Read("save-1").Envelope.Data).Integer("tick"),Is.EqualTo(30));
        }
        [Test]public void BothCorruptFilesAreRetainedAndCannotBeSilentlyOverwritten()
        {
            var files=new DiskSaveFiles(directory);var store=new GenerationSaveStore(files);
            for(int i=1;i<=2;i++)File.WriteAllText(Path.Combine(directory,GenerationSaveStore.Filename("profile",i)),"original damaged "+i);
            Assert.Throws<InvalidOperationException>(()=>store.Write("profile",new LuaTable()));
            for(int i=1;i<=2;i++)Assert.That(File.ReadAllText(Path.Combine(directory,GenerationSaveStore.Filename("profile",i))),Is.EqualTo("original damaged "+i));
            Assert.Throws<ArgumentException>(()=>store.Read("../profile"));
        }
        [Test]public void RestoredNativeSessionContinuesToTheSameWorldActorsAndCargo()
        {
            string source=Resources.Load<TextAsset>("LegacyAuthority.lua").text;
            using var uninterrupted=new LuaAuthority(source,true);uninterrupted.NewGame("peace","normal",17);uninterrupted.Step(100);
            var files=new DiskSaveFiles(directory);var store=new GenerationSaveStore(files);
            store.Write("save-quick",ExactSaveCodec.Decode(uninterrupted.Snapshot()).Data);
            using var restored=new LuaAuthority(source,true);
            restored.RestoreSnapshot(ExactSaveCodec.Encode(store.Read("save-quick").Envelope.Data));restored.Check();
            uninterrupted.Step(100);restored.Step(100);
            var resumed=(LuaTable)ExactSaveCodec.Decode(restored.Snapshot()).Data;
            string fixture=Path.GetFullPath(Path.Combine(Application.dataPath,"../../.local-fixtures/formal-native-peace-seed17-restored-tick200.exact2.json"));
            Assert.That(ExactSaveCodec.Exact(ExactSaveCodec.Decode(File.ReadAllText(fixture)).Data,resumed),Is.True,"Full session must match the original Persistence.Write/Read oracle.");
            var continuous=(LuaTable)ExactSaveCodec.Decode(uninterrupted.Snapshot()).Data;
            NormalizeNavigationCacheRevision(continuous.Table("world"));NormalizeNavigationCacheRevision(resumed.Table("world"));
            Assert.That(ExactSaveCodec.Exact(continuous,resumed),Is.True,"All gameplay and actor/cargo fields must remain equal across restore.");
        }
        private static void NormalizeNavigationCacheRevision(LuaTable world)
        {
            // Original Roads.Normalize invalidates navigation on every restore.
            // Preserve route coordinates/policy; normalize only its cache-generation token.
            world["navigationRevision"]=0L;
            foreach(LuaTable unit in world.Table("units").Values)
                foreach(string key in new[]{"_pathTarget","_sourceRouteToken"})
                    if(unit.Get(key)is string token)unit[key]=Regex.Replace(token,":\\d+:obstacles:",":revision:obstacles:");
        }
        [Test]public void InvalidRestoreKeepsTheExistingSessionAndPublicSpeedHasOnlyTwoChoices()
        {
            using var authority=new LuaAuthority(Resources.Load<TextAsset>("LegacyAuthority.lua").text,true);
            authority.NewGame("peace","normal",17);authority.Step(10);string before=authority.Snapshot();
            Assert.Throws<InvalidOperationException>(()=>authority.RestoreSnapshot(ExactSaveCodec.Encode(new LuaTable{["world"]=new LuaTable()})));
            Assert.That(authority.Snapshot(),Is.EqualTo(before));
            authority.SetDisplaySpeed(2);var saved=(LuaTable)ExactSaveCodec.Decode(authority.Snapshot()).Data;Assert.That(saved.Table("world").Integer("speed"),Is.EqualTo(4));
            Assert.Throws<ArgumentOutOfRangeException>(()=>authority.SetDisplaySpeed(4));authority.Check();
        }
    }
}

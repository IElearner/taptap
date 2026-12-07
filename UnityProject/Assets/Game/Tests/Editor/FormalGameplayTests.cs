// SPDX-License-Identifier: AGPL-3.0-only
using System.IO;
using MerchantKnights.Core;
using NUnit.Framework;
using UnityEngine;

namespace MerchantKnights.Tests
{
    // Pure authority tests. Generate independent frozen-source checkpoints with
    // python3 Tools/gameplay_regression.py before running the Editor suite.
    public sealed class FormalGameplayTests
    {
        private static LuaTable Data(string payload)=>(LuaTable)ExactSaveCodec.Decode(payload).Data;
        private static string Fixture(string scenario,string name)=>Path.GetFullPath(Path.Combine(
            Application.dataPath,"../../.local-fixtures/gameplay-regression",scenario,"source",name+".json"));
        private static void Match(LuaAuthority authority,string scenario,string name)
        {
            string path=Fixture(scenario,name);Assert.That(File.Exists(path),Is.True,"Run Tools/gameplay_regression.py: "+path);
            Assert.That(ExactSaveCodec.Exact(Data(authority.Snapshot()),Data(File.ReadAllText(path))),Is.True,
                scenario+" differs from frozen original at "+name);authority.Check();
        }
        [TestCase("peace","normal")]
        [TestCase("conquest","novice")]
        [TestCase("conquest","normal")]
        [TestCase("conquest","master")]
        [TestCase("tutorial","novice")]
        [TestCase("invasion","normal")]
        [TestCase("invasion","master")]
        public void FormalOpeningCommandsAndBothCodecFormatsContinueExactly(string mode,string difficulty)
        {
            string scenario=mode+"-"+difficulty;
            using var authority=new LuaAuthority(Resources.Load<TextAsset>("LegacyAuthority.lua").text,true);
            authority.NewGame(mode,difficulty,17);Match(authority,scenario,"tick0");
            long school=0,bank=0;
            foreach(LuaTable building in Data(authority.Snapshot()).Table("world").Table("buildings").Values)
            {
                if(building.Get("team")is string team&&team!="player")continue;
                if(building.Get("type")as string=="htSchool")school=building.Integer("id");
                if(building.Get("type")as string=="htMoneyHouse")bank=building.Integer("id");
            }
            Assert.That(school,Is.GreaterThan(0));Assert.That(bank,Is.GreaterThan(0));
            Assert.That(authority.Command(new LuaTable{{"kind","queueUnit"},{"buildingId",school},{"unitType","utCarpenter"}}),Is.True);
            Assert.That(authority.Command(new LuaTable{{"kind","sellResource"},{"buildingId",bank},{"ware","wtStone"},{"count",1L}}),Is.True);
            Assert.That(authority.Command(new LuaTable{{"kind","madeUpCommand"}}),Is.False);
            Assert.That(authority.Command(new LuaTable{{"kind","planBuilding"},{"houseType","htMarket"},{"x",1L},{"y",1L}}),Is.False);
            authority.Step(25);Match(authority,scenario,"tick25");
            var saved=Data(authority.Snapshot());
            foreach(bool legacyFormat in new[]{true,false})
            {
                using var restored=new LuaAuthority(Resources.Load<TextAsset>("LegacyAuthority.lua").text,true);
                string payload=legacyFormat?ExactSaveCodec.Encode(saved,7,true):ExactSaveCodec.Encode(saved,7);
                restored.RestoreSnapshot(payload);restored.Step(5);
                Match(restored,scenario,"continued-exact"+(legacyFormat?"1":"2"));
            }
        }
    }
}

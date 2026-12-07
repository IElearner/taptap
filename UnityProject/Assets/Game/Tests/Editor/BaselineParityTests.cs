// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using MerchantKnights.Core;
using Newtonsoft.Json.Linq;
using NUnit.Framework;
using UnityEngine;

namespace MerchantKnights.Tests
{
    public class BaselineParityTests
    {
        private static string Fixtures => Path.GetFullPath(Path.Combine(Application.dataPath, "../..", ".local-fixtures"));
        private static JObject Oracle()
        {
            string path = Path.Combine(Fixtures, "oracle-cases.json");
            Assert.That(File.Exists(path), "Run python3 Tools/prepare_baseline.py before the parity suite.");
            return JObject.Parse(File.ReadAllText(path));
        }

        [Test]
        public void FrozenLuaSavesPreserveEveryTypeKeyAndDoubleBit()
        {
            string output = Path.Combine(Fixtures, "csharp-roundtrip");
            Directory.CreateDirectory(output);
            foreach (var row in (JArray)Oracle()["cases"])
            {
                string name = (string)row["name"];
                var compact = ExactSaveCodec.Decode(File.ReadAllText(Path.Combine(Fixtures, (string)row["compactPath"])));
                Assert.That(compact.Generation, Is.EqualTo(7), name);
                if (row["legacyPath"] != null)
                {
                    var legacy = ExactSaveCodec.Decode(File.ReadAllText(Path.Combine(Fixtures, (string)row["legacyPath"])));
                    Assert.That(ExactSaveCodec.Exact(compact.Data, legacy.Data), name + " exact-1/exact-2");
                    string old = ExactSaveCodec.Encode(compact.Data, compact.Generation, true);
                    Assert.That(ExactSaveCodec.Exact(compact.Data, ExactSaveCodec.Decode(old).Data), name + " legacy round-trip");
                }
                string encoded = ExactSaveCodec.Encode(compact.Data, compact.Generation);
                Assert.That(ExactSaveCodec.Exact(compact.Data, ExactSaveCodec.Decode(encoded).Data), name + " compact round-trip");
                File.WriteAllText(Path.Combine(output, name + ".json"), encoded);
                if (name == "edge-values")
                {
                    var t = (LuaTable)compact.Data;
                    Assert.That(t[1L], Is.EqualTo("numeric-key"));
                    Assert.That(t["1"], Is.EqualTo("string-key"));
                    Assert.That(t["max"], Is.EqualTo(long.MaxValue));
                    Assert.That(t["exactLarge"], Is.EqualTo(9007199254740993L));
                    Assert.That(t["floatOne"], Is.TypeOf<double>());
                    Assert.That(BitConverter.DoubleToInt64Bits((double)t["negativeZero"]), Is.EqualTo(long.MinValue));
                }
                if (name == "peace-population-300")
                {
                    var world = ((LuaTable)compact.Data).Table("world");
                    Assert.That(world.Integer("tick"), Is.EqualTo(577000));
                    int population = 0;
                    foreach (var value in world.Table("units").Values)
                    {
                        var unit = (LuaTable)value;
                        if (Equals(unit.Get("alive"), true) && (unit.Get("team") == null || Equals(unit.Get("team"), "player"))) population++;
                    }
                    Assert.That(population, Is.GreaterThanOrEqualTo(300));
                }
            }
        }

        [Test]
        public void ClockMatches7200LuaFrameCheckpoints()
        {
            var clock = new SimulationClock();
            foreach (var row in (JArray)Oracle()["clockFrames"])
            {
                clock.SetSpeed((int)row["displaySpeed"]);
                clock.Advance((double)row["dt"], () => { });
                Assert.That(clock.Steps, Is.EqualTo((long)row["steps"]));
            }
        }

        [TestCase("[\"t\",\"i1\",true,\"f3ff0000000000000\",false]")]
        [TestCase("\"f7ff0000000000000\"")]
        [TestCase("\"f7ff8000000000000\"")]
        [TestCase("\"i9223372036854775808\"")]
        [TestCase("[\"t\",true,\"sbad-key\"]")]
        public void RejectMalformedOrLossyPayloads(string data)
        {
            Assert.Throws<FormatException>(() => ExactSaveCodec.Decode("{\"schema\":\"kam-lua-exact-2\",\"generation\":1,\"data\":" + data + "}"));
        }

        [Test]
        public void CyclesUnsupportedValuesAndPublic4xAreRejected()
        {
            var table = new LuaTable(); table["self"] = table;
            Assert.Throws<FormatException>(() => ExactSaveCodec.Encode(table));
            Assert.Throws<FormatException>(() => ExactSaveCodec.Encode(1f));
            var clock = new SimulationClock();
            Assert.Throws<ArgumentOutOfRangeException>(() => clock.SetSpeed(4));
            clock.Advance(.05, () => { }); clock.SetPaused(true);
            Assert.That(clock.Accumulator, Is.Zero);
            Assert.That(clock.Advance(10, () => Assert.Fail("Paused simulation advanced")), Is.Zero);
        }
    }
}

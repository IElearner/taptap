// SPDX-License-Identifier: AGPL-3.0-only
using System.IO;
using MerchantKnights.Core;
using NUnit.Framework;
using UnityEngine;

namespace MerchantKnights.Tests
{
    public class NativeAuthorityTests
    {
        [Test]
        public void NativeInterpreterIsActualLua54With64BitIntegers()
        {
            using var vm = new NativeLuaState();
            Assert.That(vm.Execute("return _VERSION .. ':' .. math.type(9007199254740993) .. ':' .. tostring(9007199254740993)"),
                Is.EqualTo("Lua 5.4:integer:9007199254740993"));
            Assert.That(vm.Execute("return string.pack('>d',-0.0):gsub('.',function(c)return string.format('%02x',c:byte())end)"),
                Is.EqualTo("8000000000000000"));
        }

        [Test]
        public void UnityNativeAuthorityMatchesUnmodifiedLuaAtTick0And100()
        {
            var source = Resources.Load<TextAsset>("LegacyAuthority.lua");
            Assert.That(source, Is.Not.Null, "Run Tools/prepare_native_authority.py first.");
            using var authority = new LuaAuthority(source.text);
            authority.NewGame("peace", "normal", 17);
            var fixtures = Path.GetFullPath(Path.Combine(Application.dataPath, "../..", ".local-fixtures"));
            foreach (int tick in new[] { 0, 100 })
            {
                if (tick > 0) authority.Step(tick);
                authority.Check();
                var actual = ExactSaveCodec.Decode(authority.Snapshot());
                var expected = ExactSaveCodec.Decode(File.ReadAllText(Path.Combine(fixtures, "formal-peace-seed17-tick" + tick + ".exact2.json")));
                Assert.That(ExactSaveCodec.Exact(actual.Data, expected.Data), "authority diverged at tick " + tick);
            }
        }

        [Test]
        public void InstalledNativeFloat32MatchesOriginalPackUnpackBits()
        {
            using var vm=new NativeLuaState();
            string proof="assert(type(__mk_float32)=='function','Native rounding helper was not installed');local function old(x)return(string.unpack('<f',string.pack('<f',x)))end;math.randomseed(17);for i=1,10000 do local x=(math.random()*2-1)*2^math.random(-1074,1023);assert(string.pack('<d',old(x))==string.pack('<d',__mk_float32(x)))end;return 'same-bits'";
            Assert.That(vm.Execute(proof),Is.EqualTo("same-bits"));
        }

        [Test]
        public void CompleteNativeSessionPreservesWorldActorsAndCargo()
        {
            var source = Resources.Load<TextAsset>("LegacyAuthority.lua");
            Assert.That(source, Is.Not.Null);
            using var authority = new LuaAuthority(source.text, true);
            authority.NewGame("peace", "normal", 17);
            var fixtures = Path.GetFullPath(Path.Combine(Application.dataPath, "../..", ".local-fixtures"));
            foreach (int tick in new[] { 0, 100 })
            {
                if (tick > 0) authority.Step(tick);
                authority.Check();
                var actual = ExactSaveCodec.Decode(authority.Snapshot());
                var expected = ExactSaveCodec.Decode(File.ReadAllText(Path.Combine(fixtures, "formal-native-peace-seed17-tick" + tick + ".exact2.json")));
                Assert.That(ExactSaveCodec.Exact(actual.Data, expected.Data), "native session diverged at tick " + tick);
                Assert.That(((LuaTable)actual.Data).Table("world").Integer("nativeGeometryVersion"), Is.EqualTo(3));
            }
        }
    }
}

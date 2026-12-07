// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using MerchantKnights.Core;
using NUnit.Framework;
using UnityEngine;

namespace MerchantKnights.Tests
{
    public sealed class PresentationFrameTests
    {
        private static string Adapter => File.ReadAllText(Path.GetFullPath(Path.Combine(Application.dataPath,"../../Tools/presentation_adapter.lua")));
        private static LuaTable Frame(LuaAuthority authority,double alpha=0,bool paused=false) => (LuaTable)ExactSaveCodec.Decode(authority.PresentationFrame(alpha,paused)).Data;
        private static double Number(object value) => Convert.ToDouble(value);
        [Test] public void OriginalPosesMatchTheFormalOpeningAndReadbackDoesNotChangeAuthority()
        {
            using var authority=new LuaAuthority(Resources.Load<TextAsset>("LegacyAuthority.lua").text,true);
            authority.EnablePresentation(Adapter);authority.NewGame("peace","normal",17);
            string before=authority.Snapshot();var frame=Frame(authority);
            Assert.That(frame.Integer("tick"),Is.EqualTo(0));Assert.That(frame.Table("units").Count,Is.EqualTo(9));Assert.That(frame.Table("buildings").Count,Is.EqualTo(4));
            var unit=(LuaTable)frame.Table("units")[5L];var point=unit.Table("position");
            Assert.That(Number(point[1L]),Is.EqualTo(22.4).Within(1e-10));Assert.That(Number(point[2L]),Is.EqualTo(.845).Within(1e-10));Assert.That(Number(point[3L]),Is.EqualTo(44.8).Within(1e-10));
            Assert.That(unit.Get("mode"),Is.EqualTo("idle"));
            Assert.That(authority.Snapshot(),Is.EqualTo(before));
            authority.Step(100);before=authority.Snapshot();frame=Frame(authority);
            unit=(LuaTable)frame.Table("units")[5L];point=unit.Table("position");
            Assert.That(frame.Integer("tick"),Is.EqualTo(100));Assert.That(unit.Get("mode"),Is.EqualTo("walk"));
            Assert.That(Number(point[1L]),Is.EqualTo(24.0352).Within(1e-8));Assert.That(Number(point[3L]),Is.EqualTo(28.20608).Within(1e-8));
            Frame(authority,.5);Frame(authority,1);Frame(authority,0,true);
            Assert.That(authority.Snapshot(),Is.EqualTo(before),"Reading interpolated/paused poses must not alter world, actors or cargo.");
            authority.Check();
        }
        [Test] public void PresentationRequiresNativeSessionAndRejectsInvalidInterpolation()
        {
            using(var ordinary=new LuaAuthority(Resources.Load<TextAsset>("LegacyAuthority.lua").text))
                Assert.Throws<InvalidOperationException>(()=>ordinary.EnablePresentation(Adapter));
            using var authority=new LuaAuthority(Resources.Load<TextAsset>("LegacyAuthority.lua").text,true);
            authority.EnablePresentation(Adapter);authority.NewGame("peace","normal",17);
            Assert.Throws<ArgumentOutOfRangeException>(()=>authority.PresentationFrame(double.NaN));
            Assert.Throws<ArgumentOutOfRangeException>(()=>authority.PresentationFrame(1.1));
            Assert.Throws<ArgumentOutOfRangeException>(()=>authority.PresentationFrame(-.1));
        }
    }
}

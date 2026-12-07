// SPDX-License-Identifier: AGPL-3.0-only
using System.Collections.Generic;
using MerchantKnights.Core;
using NUnit.Framework;
using UnityEngine;

namespace MerchantKnights.Tests
{
    public sealed class InterfaceTests
    {
        private sealed class Files:ISaveFiles
        {
            public bool DenyWrites;
            private readonly Dictionary<string,string> values=new Dictionary<string,string>();
            public bool Exists(string name)=>values.ContainsKey(name);public string Read(string name)=>values[name];public void Write(string name,string value){if(DenyWrites)throw new System.IO.IOException("test write denial");values[name]=value;}
        }
        private static LuaTable Find(LuaTable node,string id)
        {
            if(node.Table("props").Get("id")as string==id)return node;
            foreach(LuaTable child in node.Table("children").Values){var found=Find(child,id);if(found!=null)return found;}return null;
        }
        private static LuaTable Click(LuaFrontend host,LuaTable state,string id)=>host.Event(Find(state.Table("root"),id).Integer("uid"),"onClick");
        [TestCase(false)][TestCase(true)]public void OriginalTownInterfaceSharesAuthorityAndWritesExactActorsAndCargo(bool binary)
        {
            using var authority=new LuaAuthority(Resources.Load<TextAsset>("LegacyAuthority.lua").text,true);var storage=new GenerationSaveStore(new Files());
            using var widgets=authority.CreateInterface(Resources.Load<TextAsset>("LegacyFrontend.lua").text,Resources.Load<TextAsset>("LegacyInterface.lua").text,storage);
            if(binary)widgets.EnablePresentationBinary(Resources.Load<TextAsset>("LegacyPresentationBinary.lua").text);
            authority.EnablePresentation(Resources.Load<TextAsset>("LegacyPresentation.lua").text);authority.NewGame("peace","normal",17);authority.SetDisplaySpeed(1);authority.PresentationFrame(0);authority.EnableGeometryRecording(Resources.Load<TextAsset>("LegacyGraphics.lua").text);
            string before=authority.Snapshot();var state=widgets.StartTown(1280,960);Assert.That(Find(state.Table("root"),"resource-bar"),Is.Not.Null);Assert.That(authority.Snapshot(),Is.EqualTo(before));
            state=Click(widgets,state,"game-pause");Assert.That(state.Table("extra").Get("paused"),Is.True);
            state=Click(widgets,state,"game-pause");Assert.That(state.Table("extra").Get("paused"),Is.False);
            state=Click(widgets,state,"game-speed");Assert.That(state.Table("extra").Integer("displaySpeed"),Is.EqualTo(2));
            var source=(LuaTable)ExactSaveCodec.Decode(authority.Snapshot()).Data;Assert.That(source.Table("world").Integer("speed"),Is.EqualTo(4));
            state=Click(widgets,state,"tab-build");Assert.That(Find(state.Table("root"),"build-stone"),Is.Not.Null);
            state=Click(widgets,state,"category-materials");Assert.That(Find(state.Table("root"),"plan-htWoodcutters"),Is.Not.Null);
            authority.Step(100);widgets.RefreshTown();state=widgets.SaveTown("quick");var saved=(LuaTable)storage.Read("save-quick").Envelope.Data;source=(LuaTable)ExactSaveCodec.Decode(authority.Snapshot()).Data;
            foreach(string key in new[]{"world","actors","cargo"})Assert.That(ExactSaveCodec.Exact(saved[key],source[key]),Is.True,key);
            Assert.That(((LuaTable)storage.Read("slots").Envelope.Data).Table("slots").Get("latest"),Is.EqualTo("quick"));authority.Check();
        }
        [TestCase(false)][TestCase(true)]public void FailedSaveUsesOriginalErrorDialogAndDoesNotWriteIndex(bool binary)
        {
            var files=new Files();var store=new GenerationSaveStore(files);
            using var authority=new LuaAuthority(Resources.Load<TextAsset>("LegacyAuthority.lua").text,true);
            using var widgets=authority.CreateInterface(Resources.Load<TextAsset>("LegacyFrontend.lua").text,Resources.Load<TextAsset>("LegacyInterface.lua").text,store);
            if(binary)widgets.EnablePresentationBinary(Resources.Load<TextAsset>("LegacyPresentationBinary.lua").text);
            authority.EnablePresentation(Resources.Load<TextAsset>("LegacyPresentation.lua").text);authority.NewGame("peace","normal",17);
            authority.EnableGeometryRecording(Resources.Load<TextAsset>("LegacyGraphics.lua").text);authority.PresentationFrame(0);widgets.StartTown(1280,960);
            string before=authority.Snapshot();files.DenyWrites=true;
            var state=widgets.SaveTown("quick");Assert.That(state.Table("extra").Get("modal"),Is.EqualTo("save-error"));
            Assert.That(store.Read("save-quick").Missing,Is.True);Assert.That(store.Read("slots").Missing,Is.True);
            Assert.That(authority.Snapshot(),Is.EqualTo(before));
            files.DenyWrites=false;widgets.BackTown();widgets.SaveTown("quick");Assert.That(store.Read("save-quick").Envelope,Is.Not.Null);
        }
    }
}

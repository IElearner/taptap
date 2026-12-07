// SPDX-License-Identifier: AGPL-3.0-only
using System.Collections.Generic;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;
using UnityEngine.UIElements;

namespace MerchantKnights.Tests
{
    public sealed class FrontendTests
    {
        [OneTimeSetUp]public void Prepare()=>MerchantKnights.Editor.PrepareOriginalUi.Run();
        private sealed class Files:ISaveFiles
        {
            private readonly Dictionary<string,string> data=new Dictionary<string,string>();
            public bool Exists(string name)=>data.ContainsKey(name);public string Read(string name)=>data[name];public void Write(string name,string value)=>data[name]=value;
        }
        private static LuaTable Find(LuaTable node,string id)
        {
            if(node.Table("props").Get("id")as string==id)return node;
            foreach(LuaTable child in node.Table("children").Values){var found=Find(child,id);if(found!=null)return found;}return null;
        }
        private static LuaTable Click(LuaFrontend host,LuaTable state,string id)=>host.Event(Find(state.Table("root"),id).Integer("uid"),"onClick");
        [TestCase(false)][TestCase(true)]public void OriginalMenuKeepsModesSeedActionsAndPersistsSettingsThroughGenerationStore(bool binary)
        {
            var storage=new GenerationSaveStore(new Files());
            using var host=new LuaFrontend(Resources.Load<TextAsset>("LegacyAuthority.lua").text,Resources.Load<TextAsset>("LegacyFrontend.lua").text,storage);
            if(binary)host.EnablePresentationBinary(Resources.Load<TextAsset>("LegacyPresentationBinary.lua").text);
            var state=host.Start(1280,960);Assert.That(Find(state.Table("root"),"menu-continue").Table("props").Get("disabled"),Is.True);
            state=Click(host,state,"menu-new");Assert.That(Find(state.Table("root"),"difficulty-master"),Is.Not.Null);Assert.That(Find(state.Table("root"),"difficulty-elite"),Is.Null);
            state=Click(host,state,"mode-peace");Assert.That(Find(state.Table("root"),"difficulty-normal"),Is.Null);
            state=Click(host,state,"map-options");host.Event(Find(state.Table("root"),"map-seed").Integer("uid"),"onChange","17");
            state=Click(host,state,"start-campaign");var action=(LuaTable)state.Table("actions")[1L];Assert.That(action.Get("kind"),Is.EqualTo("newGame"));Assert.That(action.Table("value").Integer("seed"),Is.EqualTo(17));Assert.That(action.Table("value").Get("mode"),Is.EqualTo("peace"));
            state=host.Back();state=Click(host,state,"menu-settings");state=Click(host,state,"quality-low");
            Assert.That(((LuaTable)storage.Read("profile").Envelope.Data).Table("settings").Get("quality"),Is.EqualTo("low"));
            state=host.Resize(390,844);Assert.That(TownValues.Number(Find(state.Table("root"),"menu-frame").Table("props").Get("width")),Is.EqualTo(362));
        }
        [Test]public void WidgetRendererKeepsChineseFontOriginalSlicedImagesAndTextInputAcrossUpdates()
        {
            using var host=new LuaFrontend(Resources.Load<TextAsset>("LegacyAuthority.lua").text,Resources.Load<TextAsset>("LegacyFrontend.lua").text,new GenerationSaveStore(new Files()));
            var root=new VisualElement();var assets=new OriginalUiAssets();var renderer=new OriginalWidgetTree(root,assets,(_,__,___)=>{});
            var state=host.Start(1280,960);renderer.Render(state.Table("root"));
            var frame=root.Q("menu-frame");Assert.That(frame,Is.Not.Null);Assert.That(frame.style.unitySliceTop.value,Is.EqualTo(28));Assert.That(frame.style.backgroundImage.value.texture,Is.Not.Null);Assert.That(root.Q<Label>("game-title").text,Is.EqualTo("商人与骑士·新生"));
            state=Click(host,state,"menu-new");state=Click(host,state,"map-options");renderer.Render(state.Table("root"));
            var field=root.Q<TextField>("map-seed");Assert.That(field,Is.Not.Null);Assert.That(field.Q<Label>("legacy-placeholder").text,Is.EqualTo("留空随机"));Assert.That(field.childCount,Is.GreaterThan(0),"TextField's internal editing controls must be retained.");
            state=host.Event(Find(state.Table("root"),"map-seed").Integer("uid"),"onChange","123");renderer.Render(state.Table("root"));
            Assert.That(root.Q<TextField>("map-seed"),Is.SameAs(field));Assert.That(field.value,Is.EqualTo("123"));Assert.That(field.style.unityFont.value,Is.SameAs(assets.Font));
        }
        [Test]public void OriginalDprScalingAndSafeAreaKeepPhysicalInsets()
        {
            using var host=new LuaFrontend(Resources.Load<TextAsset>("LegacyAuthority.lua").text,Resources.Load<TextAsset>("LegacyFrontend.lua").text,new GenerationSaveStore(new Files()));
            var state=host.Start(1170,2532,3);Assert.That(TownValues.Number(state.Get("scale")),Is.EqualTo(3));
            Assert.That(TownValues.Number(Find(state.Table("root"),"menu-frame").Table("props").Get("width")),Is.EqualTo(362));
            var root=new VisualElement();var renderer=new OriginalWidgetTree(root,new OriginalUiAssets(),(_,__,___)=>{});
            renderer.SetDisplayMetrics(3,new Rect(0,102,1170,2298),1170,2532);renderer.Render(state.Table("root"));
            var safe=root[0][2];Assert.That(safe.style.top.value.value,Is.EqualTo(44));Assert.That(safe.style.height.value.value,Is.EqualTo(766));
            Assert.That(safe.style.width.value.value,Is.EqualTo(390));
        }
    }
}

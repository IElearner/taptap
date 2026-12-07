-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
local host=assert(loadfile('Tools/frontend_adapter.lua'))()
local Codec=require('platform.Codec')
host.Start(1280,960,1)
local function state()return Codec.Decode(host.Snapshot())end
local function find(node,id)
 if node.props.id==id then return node end
 for _,child in ipairs(node.children)do local match=find(child,id);if match then return match end end
end
local function click(tree,id)local node=assert(find(tree.root,id),id);host.Event(node.uid,'onClick')end
local home=state();assert(find(home.root,'menu-new'));assert(find(home.root,'menu-continue').props.disabled)
click(home,'menu-new');local new=state();assert(find(new.root,'mode-peace'));assert(find(new.root,'difficulty-normal'));assert(not find(new.root,'difficulty-elite'))
click(new,'mode-peace');new=state();assert(not find(new.root,'difficulty-normal'))
click(new,'map-options');new=state();local field=assert(find(new.root,'map-seed'));host.Event(field.uid,'onChange','17')
state();click(new,'start-campaign');local started=state();assert(started.actions[1].kind=='newGame');local settings=started.actions[1].value
assert(settings.mode=='peace'and settings.difficulty=='normal'and settings.seed==17)
host.Back();home=state();click(home,'menu-settings');local options=state();click(options,'quality-low');options=state();assert(options.writes.profile.settings.quality=='low')
host.Resize(390,844,1);local mobile=state();assert(find(mobile.root,'menu-frame').props.width==362)
print('Original frontend host PASS: pages/modes/three difficulties/seed/settings/mobile width')

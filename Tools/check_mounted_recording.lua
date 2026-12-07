-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
assert(loadfile('Tools/presentation_adapter.lua'))()
assert(loadfile('Tools/spatial_math.lua'))()
local function read(path)local f=assert(io.open(path,'rb'));local b=f:read('a');f:close();return b end
local SDK=assert(loadfile('Tools/production_object_recording.lua'))();SDK.Configure(cjson.decode(read('.local-fixtures/production-object-data.json')))
local M=assert(loadfile('Tools/mounted_recording.lua'))();M.Configure(SDK)
local Skin=require('scheme1.SkinnedActors');local Animals=require('scheme1.AnimalModels')
local function pose(x,z,mode,carry)return{visible=true,position={x,0,z},mode=mode or'walk',direction='S',time=1,carry=carry}end
local function near(a,b)assert(math.abs(a-b)<.00001,tostring(a)..' ~= '..b)end
local function update(id,d,p,close,inView)M.BeginFrame();M.AttachPose(id,p);local offset=M.UpdateActor(id,d,p,close,inView);return M.Frame(),offset end
local gait=assert(Animals.Data()).mounted;local count=0
for _,role in ipairs({'utScout','utKnight','utVagabond'})do
 M.Reset();local d=assert(Skin.Definition(role));assert(Skin.Mounted(d),role)
 local first,offset=update(1,d,pose(0,0));assert(offset==d.mount.riderRootOffsetNative)
 local mounts=M.Views();local view=mounts[1];near(view.horse.phase,0)
 update(1,d,pose(0,.1));near(view.horse.phase,.1/gait.gaitDistanceM)
 local saved=view.horse.phase;update(1,d,pose(0,4));near(view.horse.phase,saved) -- teleport does not advance stride
 local walking=M.Frame().mounts['1'];local animated=0
 for _,row in pairs(walking.graph)do if row.animated then animated=animated+1;assert(row.animations[1].file==gait.gait);near(row.animations[1].time,saved)end end
 assert(animated==1)
 update(1,d,pose(0,4,'idle'));near(view.horse.phase,0);assert(not view.horse.playing)
 for _,row in pairs(M.Frame().mounts['1'].graph)do if row.animated then assert(#row.animations==0)end end
 update(1,d,pose(0,4,'patrol'));assert(view.horse.playing)
 update(1,d,pose(0,4),false,true);assert(not view.root.enabled)
 M.BeginFrame();assert(next(M.Frame().mounts)==nil,'Dead actor graph must be removed')
 count=count+1
end
for _,kind in ipairs({'horse','pig'})do
 M.Reset();local d=Skin.Definition('utSerf');local data=Animals.Led(kind)
 local first=pose(0,0,'walk',kind=='pig'and'wtPig'or'wtHorse');local frame=update(2,d,first)
 assert(first.carry==nil and first.leading and first.livestockKind==kind)
 local _,followers=M.Views();local f=followers[2];near(f.node.position.z,-.95);near(f.phase,0)
 update(2,d,pose(0,.1,'walk',kind=='pig'and'wtPig'or'wtHorse'));near(f.node.position.z,-.85);near(f.phase,.1/data.gaitDistanceM)
 update(2,d,pose(.1,.1,'walk',kind=='pig'and'wtPig'or'wtHorse'))
 assert(#f.trail>=2 and f.near and f.controller,'Use original route trail and original animated prefab')
 update(2,d,pose(.1,.2,'walk',kind=='pig'and'wtPig'or'wtHorse'),false,true)
 assert(f.far and f.far.enabled and not f.near.enabled and not f.playing)
 local stoppedPhase=f.phase
 update(2,d,pose(.1,.2,'idle',kind=='pig'and'wtPig'or'wtHorse'),true,true)
 assert(f.near.enabled and not f.far.enabled);near(f.phase,stoppedPhase)
 update(2,d,pose(.1,.2,'idle'));assert(not f.root.enabled and not f.active)
 update(2,d,pose(8,8,'walk',kind=='pig'and'wtPig'or'wtHorse'));near(f.node.position.z,7.05)
 local hidden=pose(8,8,'walk',kind=='pig'and'wtPig'or'wtHorse');hidden.visible=false;update(2,d,hidden);assert(not f.active)
 M.BeginFrame();assert(next(M.Frame().followers)==nil)
 count=count+1
end
-- Actual 300 review has no cavalry: verify projection is read-only, not fictional live cavalry coverage.
__mk_files['saves/peace-population-300.json']=read('../LegacyPrivate/LegacyPublish/assets/saves/peace-population-300.json')
local n=assert(require('game.Persistence').ReadPeace300Review());local Codec=require('platform.Codec');local Game=require('sim.Game')
local before=Codec.Encode({world=Game.Snapshot(n.authority),actors=n.actors,cargo=n.cargo},1)
local cavalry=0;for _,u in pairs(n.view.units)do if Skin.Mounted(Skin.Definition(u.type))then cavalry=cavalry+1 end end;assert(cavalry==0)
assert(before==Codec.Encode({world=Game.Snapshot(n.authority),actors=n.actors,cargo=n.cargo},1))
print('Original mounted recording PASS: '..count..' isolated source roles/animals; original stride/teleport/stop/patrol, rider offsets, trail, near/far/hide/remove. Review has ZERO cavalry; no live mounted visual claim.')

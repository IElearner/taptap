-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
local G=assert(loadfile('Tools/graphics_recording.lua'))()
local N=require('scheme1.NativeSession');local Codec=require('platform.Codec');local Game=require('sim.Game');local View=require('scheme1.ConstructionView')
local s=N.New{mode='peace',difficulty='normal',seed=17}
-- Real legal site adjoining the existing road. No materials, workers, progress or costs are injected.
local ok,why,building=N.Command(s,'build',{buildingType='htWoodcutters',x=11,y=8});assert(ok,why)
local seenAssembly,seenPrepared,seenProps,seenComplete=false,false,false,false
local function sample()
 local before=Codec.Encode({world=Game.Snapshot(s.authority),actors=s.actors,cargo=s.cargo},7)
 local result=Codec.Decode(G.ConstructionFrame(s.view,s.authority.tick*.1,false));local bytes=G.ConstructionGeometry();assert(bytes:sub(1,4)=='MKG2')
 assert(before==Codec.Encode({world=Game.Snapshot(s.authority),actors=s.actors,cargo=s.cargo},7),'Construction recorder changed authority')
 local b=s.view.buildings[building.id]
 if b.state=='complete'then assert(not result.sites[building.id]);assert(next(result.assemblies)==nil and next(result.props)==nil);seenComplete=true;return end
 local state=View.Snapshot(s.view,b);local profile=require('data.ConstructionV2')[b.type];local expected=View.Stage(b,state,profile)
 assert(result.sites[b.id].assemblyStage==expected)
 if state.preparedCells>0 or state.stage=='build'then seenPrepared=true end
 for _,assembly in pairs(result.assemblies)do
  seenAssembly=true;assert(assembly.stage==expected and assembly.stageCount==#profile.stages)
  assert(assembly.prefab==profile.prefab and assembly.variant=='near')
 end
 for _,prop in pairs(result.props)do seenProps=true;assert(prop.prop=='plank'or prop.prop=='stone');assert(prop.buildingId==b.id)end
end
sample()
-- A replacement Unity renderer must receive a full first stream, even for the same world.
assert(#G.ConstructionGeometry()==8)
G.ResetConstruction();G.ConstructionFrame(s.view,0,false)
assert(#G.ConstructionGeometry()>8,'Reset must republish all site geometry')
for tick=1,5000 do N.Step(s);if tick%25==0 then sample();if seenComplete then break end end end
assert(seenPrepared and seenAssembly and seenProps and seenComplete,'Real construction stages/stocks must all be observed')
local okay,errors=N.Check(s);assert(okay,table.concat(errors,'; '))
-- Profile/source variant closures must match the exact paths used by shell().
for _,profile in pairs(require('data.ConstructionV2'))do for _,pair in ipairs({{'prefab','near'},{'lodPrefab','far'},{'boundPrefab','boundNear'},{'boundLodPrefab','boundFar'}})do
 if profile[pair[1]]then assert(profile.variants[pair[2]]and profile.variants[pair[2]].prefab==profile[pair[1]],'Source prefab/range closure mismatch')end
end end
print('Original construction recording PASS: real legal plan→prepare→delivered stock→original assembly stages→complete/removal; source prefab/range closures; authority unchanged')

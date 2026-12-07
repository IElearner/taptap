-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
local host=assert(loadfile('Tools/frontend_adapter.lua'))()
local P=assert(loadfile('Tools/presentation_adapter.lua'))()
__mk_graphics=assert(loadfile('Tools/graphics_recording.lua'))()
assert(loadfile('Tools/interface_adapter.lua'))()(host)
local Codec=require('platform.Codec');local Q=require('scheme1.VisualQuality');local Orbit=require('scheme1.Orbit');local W=require('scheme1.World')
local Scene=require('scheme1.Scene');local function upvalue(fn,wanted)
 for i=1,100 do local name,value=debug.getupvalue(fn,i);if name==wanted then return value end end;error(wanted)
end
local pose=upvalue(Scene.Update,'pose');local obstruction=upvalue(upvalue(Scene.Update,'updateView'),'inspectionObstructions')
local f=assert(io.open('../LegacyPrivate/LegacyPublish/scripts/scheme1/Scene.lua','rb'));local source=f:read('*a');f:close()
-- Execute the frozen ranking fragment itself as the oracle, with only engine work queues stubbed.
local start=assert(source:find(' local poses,candidates,detailActors=',1,true));local finish=assert(source:find(' local created=0;',start,true))
local rank=assert(load("return function(s) local reusePoses=true;"..source:sub(start,finish-1).."return poses,candidates,detailActors,projectedHeight end",'original Scene ranking','t',setmetatable({
 VisualQuality=Q,Orbit=Orbit,TreeWork={Begin=function()end,Consider=function()end,Flush=function()end},pose=function()error('Oracle poses must be supplied')end,
},{__index=_G})))()
local function sourceLine(prefix)
 local a=assert(source:find(prefix,1,true));local b=assert(source:find('\n',a,true));return source:sub(a,b-1)
end
local building=assert(load('return function(s,id,view,nearBuildings,distant,obstructions) local p=view.container.position;local center=view.cameraCenter;view.hiddenByInspection=obstructions[id]or false;'
 ..sourceLine('   local cutaway=s.cutaway and id==s.selectedId')..'\n'..sourceLine('   local offscreen=view.hiddenByInspection')..'\n'
 ..sourceLine('   local closeExterior=nearBuildings[id]')..'\n'..sourceLine('   local exteriorOnly=s.native')..'\n'
 ..sourceLine('   local far=(distant')..'\n'..sourceLine('   local wantsDetail=not offscreen')
 ..' return not offscreen,not not far,wantsDetail,not not cutaway end','original Scene building decisions','t',setmetatable({Orbit=Orbit},{__index=_G})))()
local native=require('scheme1.NativeSession').New{mode='peace',difficulty='normal',seed=17}
-- Include a real unfinished building so ConstructionView receives the same far decision.
assert(require('scheme1.NativeSession').Command(native,'build',{buildingType='htWoodcutters',x=11,y=8}))
local file=assert(io.open('../LegacyPrivate/LegacyPublish/assets/saves/peace-population-300.json','rb'));__mk_files['saves/peace-population-300.json']=file:read('*a');file:close()
local sessions={native,assert(require('game.Persistence').ReadPeace300Review())}
-- Pre-HUD loading uses the original cameraUpdate fallback and the current attached world.
P.Attach(native);__mk_presentation=P
local pre=host.TownVisualSelection({focusX=20,focusY=3,focusZ=20,span=30,yaw=30,pitch=32,cameraMoving=false})
assert(pre.cameraSideInset==280 and host.TownVisualState()==pre)
__mk_presentation=nil
local cases=0
for _,session in ipairs(sessions)do for _,quality in ipairs({'high','balanced','low'})do for _,size in ipairs({{1280,720,1},{1170,2532,3}})do
 require('game.Profile').Set('quality',quality)
 P.Attach(session);local state=P.State();host.StartTown(state,table.unpack(size));host.Snapshot()
 local ids=require('reborn.Catalog').Keys(session.view.buildings);local first=ids[1];local x,z=W.Center(session.view.buildings[first]);local y=W.BaseY(session.view,session.view.buildings[first])+1
 local oracle={world=state.world,native=session,options={quality=quality,renderLongEdge=Q.Profile(state).renderLongEdge},hud={side=state.hud.side},buildings={},environment={},accumulator=0,time=state.time,previous=state.previous,appearances={}}
 for id,b in pairs(state.world.buildings)do if b.state~='destroyed'then local bx,bz=W.Center(b);oracle.buildings[id]={building=b,definition=W.Definition(b),container={position=Vector3(bx,W.BaseY(state.world,b),bz)}}end end
 local before=Codec.Encode(require('sim.Game').Snapshot(session.authority),1)
 for _,case in ipairs({{span=15},{span=22},{span=30,moving=true},{span=60,moving=true},{span=60},{span=24},{span=16,selected=first,cutaway=true},{span=16,selected=first,cutaway=true,sectionFloor=y},{span=16,selected=first},{span=40}})do
  host.TownAction('leaveInspection');host.Snapshot()
  local camera={focusX=x,focusY=y,focusZ=z,yaw=30,pitch=32,span=case.span,cameraMoving=case.moving==true,cutaway=case.cutaway==true,selectedId=case.selected,sectionFloor=case.sectionFloor}
  for key,value in pairs(camera)do oracle[key]=value end;oracle.selectedId=case.selected;oracle.sectionFloor=case.sectionFloor
  local _,detailHeight=require('scheme1.SceneSurface').Size(size[1],size[2],oracle.options.renderLongEdge);oracle.sceneSurface={detailHeight=detailHeight}
  oracle.cameraFrame=Orbit.Frame({x,y,z},30,32,case.span,oracle.hud.side,size[2]/size[3])
  local candidate=Q.EnvironmentDistant(oracle,oracle.environment.distant);if not oracle.cameraMoving or oracle.environment.distant==nil then oracle.environment.distant=candidate end
  local near=Q.NearBuildings(oracle);local overview=require('scheme1.ProductionOverview').Select(oracle,near);local hidden=obstruction(oracle)
  for id,view in pairs(oracle.buildings)do
   if not view.cameraCenter then local a,b=view.definition.bounds.min,view.definition.bounds.max;view.cameraCenter={(a[1]+b[1])*.5,(a[2]+b[2])*.5,(a[3]+b[3])*.5};view.cameraRadius=math.sqrt((b[1]-a[1])^2+(b[2]-a[2])^2+(b[3]-a[3])^2)*.5 end
   view.hiddenByInspection=hidden[id]or false
  end
  local poses={};for id,u in pairs(oracle.world.units)do poses[id]=pose(oracle,u)end;oracle.poses=poses
  local _,candidates,actors,pixels=rank(oracle);oracle.lastDetailActors=actors
  local actual=host.TownVisualSelection(camera,poses)
  assert(Codec.Encode(actual.nearBuildings)==Codec.Encode(near),'NearBuildings source mismatch')
  assert(Codec.Encode(actual.productionOverview)==Codec.Encode(overview),'ProductionOverview source mismatch')
  assert(Codec.Encode(actual.detailActors)==Codec.Encode(actors),'Original actor rig ranking/hysteresis mismatch')
  assert(Codec.Encode(actual.actorCandidates)==Codec.Encode(candidates))
  assert(actual.actorPixels==pixels and actual.grassFade==Q.GrassFade(oracle))
  assert(actual.environmentDistant==oracle.environment.distant and actual.buildingEnvironmentDistant==candidate)
  for id,view in pairs(oracle.buildings)do
   local visible,far,detail,cutaway=building(oracle,id,view,near,candidate,hidden);local row=actual.buildings[id]
   assert(row.visible==visible and row.far==far and row.wantsDetail==detail and row.cutaway==cutaway,'Original building decision mismatch '..id)
   if view.building.state~='complete'then assert(actual.constructionDistant[id]==far)end
  end
  if case.sectionFloor then for axis=1,3 do assert(actual.cameraEye[axis]==oracle.cameraFrame.target[axis]+oracle.cameraFrame.back[axis]*.84)end end
  cases=cases+1
 end
 assert(before==Codec.Encode(require('sim.Game').Snapshot(session.authority),1),'Visual selection changed authority')
end end end
print('Original VisualQuality selection PASS:',cases,'formal/review quality+viewport+hysteresis+moving+inspection+section cases; exact original ranking/building fragments, source APIs, authority unchanged')

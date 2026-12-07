-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
local host=assert(loadfile('Tools/frontend_adapter.lua'))()
local presentation=assert(loadfile('Tools/presentation_adapter.lua'))()
assert(loadfile('Tools/spatial_math.lua'))()
local function read(path)local f=assert(io.open(path,'rb'));local bytes=f:read('a');f:close();return bytes end
local SDK=assert(loadfile('Tools/production_object_recording.lua'))();SDK.Configure(cjson.decode(read('.local-fixtures/production-object-data.json')))
local R=assert(loadfile('Tools/room_recording.lua'))();R.Configure(SDK)
local Codec=require('platform.Codec');local Game=require('sim.Game');local N=require('scheme1.NativeSession')
local function original(fn,wanted)for i=1,100 do local name,value=debug.getupvalue(fn,i);if name==wanted then return value end end;error(wanted)end
local pose=original(require('scheme1.Scene').Update,'pose');local Skin=require('scheme1.SkinnedActors');local Portions=require('scheme1.DiningPortions')
__mk_files['saves/peace-population-300.json']=read('../LegacyPrivate/LegacyPublish/assets/saves/peace-population-300.json')
local native=assert(require('game.Persistence').ReadPeace300Review());presentation.Attach(native);local state=presentation.State();state.time=state.world.tick*.1
for id,b in pairs(state.world.buildings)do state.buildings[id]={building=b,definition=require('scheme1.World').Definition(b)}end
local function authority()return Codec.Encode({world=Game.Snapshot(native.authority),actors=native.actors,cargo=native.cargo},7)end
local before=authority();R.BeforeActors(state);assert(before==authority())
local frame=R.Frame(state,{});local rooms,fixtures,seats,animals,nodes,models=0,0,0,0,0,0
for id,row in pairs(frame.rooms)do
 rooms=rooms+1;local view=R.Views()[tonumber(id)];assert(not row.graph[view.root.key],'Architecture must not be rendered twice')
 assert(row.graph[view.container.key].parentKey==nil and row.space=='world')
 for _,item in pairs(view.phaseNodes or{})do assert(not row.graph[item.node.key],'P.workpiece must not be rendered twice')end
 if view.originalPiece then assert(not row.graph[view.originalPiece.node.key])end
 for _,child in ipairs(view.detail.children)do if child.name=='RestFurniture'then fixtures=fixtures+1;assert(row.graph[child.key])end end
 seats=seats+#(view.dining or{});animals=animals+#(view.animals or{})
 for _,node in pairs(row.graph)do nodes=nodes+1;models=models+#node.models end
 for i,seat in ipairs(view.dining or{})do
  local serving=view.building.diningServed and view.building.diningServed[i]
  local expected=Portions.Stage(seat.plateName,serving,state.world.tick)
  if expected then assert(Portions.Status(seat.plate).model==expected.model)end
 end
end
assert(rooms==118 and fixtures>0 and seats>0 and animals>0 and models>0)
local actors,heldNodes,types={},{},{}
for id,u in pairs(state.world.units)do if u.meal then
 local p=R.AttachPose(state,id,pose(state,u));local d=Skin.Definition(u.type,p.buildingKind)
 local utensil=Skin.DiningUtensil(d,p)
 if utensil and p.diningItem and p.diningItem[utensil.seatKey]then
  local seat=p.diningItem;local key=utensil.seatKey;local node=seat[key]
  local a={visible=true,definition=d,diningSetting=seat,diningHeldKey=key,diningHeldNode=node};actors[id]=a
  seat[key..'User']=a;seat[key..'Park']={node=node,position=node.position,rotation=node.rotation,scale=node.scale}
  local graph=SDK.Actor(a,p,{dining={prop=utensil.prop,socket=utensil.bone,SourceNodeKey=node.key}},id)
  assert(graph.dining.nodeKey==node.key and a.objectAttachmentNodes.dining==node,'Hand must reuse original room node')
  SDK.Actor(a,p,{},id);assert(not node.removed,'Leaving a shared attachment must not destroy the parked object')
  heldNodes[#heldNodes+1]={unitId=id,key=key,node=node,seat=seat};types[key]=true
 end
end end
assert(#heldNodes>0,'Real adopted diners must supply original utensil/contact intervals')
R.AfterActors(state,actors);local held=R.Frame(state,actors).heldSourceNodes
for _,item in ipairs(heldNodes)do assert(held[item.node.key].unitId==item.unitId and held[item.node.key].key==item.key)end
SDK.WithSDK(function()for id,a in pairs(actors)do Skin.ReleaseDining(a)end end)
assert(next(R.Frame(state,actors).heldSourceNodes)==nil)
for _,item in ipairs(heldNodes)do
 local visible=(item.key=='cup'and item.seat.detailVisible~=false)or(item.key=='spoon'and item.seat.occupied)
 assert(item.node.parent and item.node.enabled==not not visible,'Original utensil must return with source parked visibility')
end
assert(before==authority(),'Room/utensil projection must not change stock or people')
local selected={buildings={}}
for id in pairs(state.buildings)do selected.buildings[id]={far=true,visible=true}end
R.BeforeActors(state,selected);local farFrame=R.Frame(state,{})
for _,view in pairs(R.Views())do assert(not view.nearLoaded)end
R.BeforeActors(state);assert(before==authority());assert(#SDK.Geometry()>8)
local function plates()
 local result={}
 for id,view in pairs(R.Views())do for i,seat in ipairs(view.dining or{})do local status=Portions.Status(seat.plate)
  result[id..':'..i]=seat.plateName..':'..tostring(status and status.removed)
 end end
 return result
end
local priorPlates=plates()
for _=1,24 do N.Step(native)end
state.time=state.world.tick*.1;local progressed=authority();R.BeforeActors(state);assert(progressed==authority())
local changed=0
for key,value in pairs(plates())do if priorPlates[key]~=value then changed=changed+1 end end
assert(changed>0,'Real simulation progress must update visible served portions or consumed plates')
-- Compare every extracted dynamic fragment byte-for-byte to the frozen source.
local source=read('../LegacyPrivate/LegacyPublish/scripts/scheme1/Buildings.lua');local code=read('Tools/room_recording.lua')
local fragments={
 {'B.Create low animals',source:sub((source:find('function B.Create',1,true))):match('( if b%.beasts then.-) local exteriorKind=')},
 {'B.Update tools/nursery/dining/vine',source:match('( for i,item in ipairs%(view%.tools%)do.-) if view%.phaseNodes then')},
 {'B.Update loose stocks',source:match('( if far then\n  for _,entry in pairs%(view%.stocks%).-) for _,name in ipairs%(m%.roofNodes')},
 {'B.Update animals',source:match("( if b%.type~='htSwine'then.-) if b%.nativePlacement then ServiceStock%.Update")},
}
for _,fragment in ipairs(fragments)do local marker='-- BEGIN FROZEN '..fragment[1]..'\n';local a=assert(code:find(marker,1,true))+#marker;local b=assert(code:find('-- END FROZEN '..fragment[1],a,true));assert(code:sub(a,b-1)==fragment[2],fragment[1]..' differs from frozen original')end
local okay,errors=N.Check(native);assert(okay,table.concat(errors,'; '))
print('Original room recording PASS:',rooms,'rooms,',fixtures,'rest fixtures,',seats,'dining seats,',animals,'pen animals,',models,'draws;',#heldNodes,'real utensil ownership/return, food stages +24 actual ticks, far/near reload, exact source fragments; authority unchanged')

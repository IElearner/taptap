-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
local host=assert(loadfile('Tools/frontend_adapter.lua'))()
local presentation=assert(loadfile('Tools/presentation_adapter.lua'))()
__mk_graphics=assert(loadfile('Tools/graphics_recording.lua'))()
assert(loadfile('Tools/interface_adapter.lua'))()(host)
local Codec=require('platform.Codec')
local Scene=require('scheme1.Scene')
local function upvalue(fn,wanted)
 for i=1,100 do local name,value=debug.getupvalue(fn,i);if name==wanted then return value,i end end
 error('Frozen function missing '..wanted)
end
local focus=upvalue(Scene.Start,'focus');local oldCamera,index=upvalue(focus,'cameraUpdate')
local Hud=require('scheme1.Hud');local oldRefresh=Hud.Refresh
local function expected(session,width,height,dpr,side,yaw,pitch,saved)
 local state={world=session.view,options={releaseGame=true},yaw=yaw,pitch=pitch}
 local ids=state.world.workflowTown and state.world.workflowTown.buildingIds or require('reborn.Catalog').Keys(state.world.buildings)
 debug.setupvalue(focus,index,function()end);Hud.Refresh=function()end
 -- The actual load entry calls focus before HUD creation and then once more with HUD side.
 focus(state,ids[11]or ids[1]);state.hud={side=side};focus(state,state.selectedId)
 debug.setupvalue(focus,index,oldCamera);Hud.Refresh=oldRefresh
 for key,value in pairs(saved or{})do state[key]=value end
 return state
end
local sessions={require('scheme1.NativeSession').New{mode='peace',difficulty='normal',seed=17}}
local file=assert(io.open('../LegacyPrivate/LegacyPublish/assets/saves/peace-population-300.json','rb'));__mk_files['saves/peace-population-300.json']=file:read('*a');file:close()
sessions[2]=assert(require('game.Persistence').ReadPeace300Review())
for _,session in ipairs(sessions)do for _,size in ipairs({{1280,960,1},{390,844,1},{1170,2532,3}})do
 presentation.Attach(session);local state=presentation.State()
 host.StartTown(state,table.unpack(size));host.Snapshot()
 for _,case in ipairs({{yaw=30,pitch=32},{yaw=150,pitch=50},{yaw=30,pitch=32,saved={focusX=19.25,focusY=7,focusZ=30,span=22,yaw=90,pitch=40}},{yaw=30,pitch=32,saved={span=19}}})do
  host.RefreshTown({yaw=case.yaw,pitch=case.pitch});host.Snapshot()
  local original=expected(session,size[1],size[2],size[3],state.hud.side,case.yaw,case.pitch,case.saved)
  host.TownLoadedCamera(case.saved);local current=Codec.Decode(host.Snapshot())
  for _,key in ipairs({'focusX','focusY','focusZ','span','yaw','pitch','selectedId'})do assert(state[key]==original[key],key..': '..tostring(state[key])..' ~= '..tostring(original[key]))end
  assert(current.actions[1].kind=='restoreCamera')
  assert(state.selectedId and not state.followUnit and not state.sectionFloor)
 end
end end
print('Original loaded camera PASS: formal + adopted 300-person save; desktop/mobile/3x DPR; no camera, existing angles, full and partial saved camera; actual Scene.focus matches exactly')

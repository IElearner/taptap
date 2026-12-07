-- SPDX-License-Identifier: AGPL-3.0-only
-- Reuse the frozen Scene's pure pose functions without constructing its old renderer/UI.
-- These guarded placeholders only allow module-level constants to be declared.
-- An attempt to call an engine operation fails explicitly, never inventing a result.
local function unsupported()error('Legacy engine operation reached the pure presentation adapter')end
local vectorMeta={__add=unsupported,__sub=unsupported,__mul=unsupported,__div=unsupported}
if not Vector3 then
 Vector3=setmetatable({},{__call=function(_,x,y,z)return setmetatable({x=x,y=y,z=z},vectorMeta)end})
 Vector3.UP=Vector3(0,1,0)
end
if not Color then Color=function(...)return{...}end end
if not GetTime then GetTime=function()return{GetElapsedTime=unsupported}end end
package.preload['urhox-libs/UI']=function()return setmetatable({},{__index=unsupported})end
package.preload['urhox-libs/UI/Core/Widget']=function()return{Extend=function()return{}end}end

local Scene=require('scheme1.Scene')
local Native=require('scheme1.NativeSession')
local World=require('scheme1.World')
local Game=require('reborn.Game')
local Codec=require('platform.Codec')
local function upvalue(fn,wanted)
 for i=1,100 do
  local name,value=debug.getupvalue(fn,i)
  if name==wanted then assert(type(value)=='function');return value end
  if not name then break end
 end
 error('Frozen Scene contract changed: missing '..wanted)
end
local pose=upvalue(Scene.Update,'pose')
local snapshot=upvalue(Scene.Update,'snapshotPositions')
local state
local fields={'position','mode','direction','nativeYaw','visible','time','distance','walkPhase','stairDirection',
 'carry','military','buildingKind','cargoSourceKind','cargoSourceRecipe','dineProgress','workElapsed',
 'workProgress','workCount','workTotal','timer','fieldAction','nativeMode'}
local api={}
function api.Attach(session)
 state={native=session,world=session.view,accumulator=0,time=0,buildings={},options={releaseGame=true},appearances={}}
 snapshot(state)
end
function api.BeforeStep()snapshot(assert(state,'Presentation is not attached'))end
function api.Frame(alpha,paused)
 local s=assert(state,'Presentation is not attached')
 s.world.paused=paused;s.accumulator=alpha*Native.wallStepSeconds
 s.time=s.world.tick*Game.stepSeconds+(paused and 0 or alpha*Game.stepSeconds)
 local frame={tick=s.world.tick,time=s.time,units={},buildings={}}
 local seen={}
 for id,b in pairs(s.world.buildings)do
  local definition=World.Definition(b)
  s.buildings[id]=s.buildings[id]or{building=b,definition=definition};seen[id]=true
  local x,z=World.Center(b)
  frame.buildings[id]={id=id,kind=b.type,state=b.state,position={x,World.BaseY(s.world,b),z},
   prefab=definition.prefab,progress=b.progress,team=b.team}
 end
 for id in pairs(s.buildings)do if not seen[id]then s.buildings[id]=nil end end
 for id,u in pairs(s.world.units)do
  if u.alive then
   local p=pose(s,u)
   local row={id=id,role=u.type,team=u.team}
   for _,key in ipairs(fields)do row[key]=p[key]end
   frame.units[id]=row
  end
 end
 return Codec.Encode(frame,1)
end
return api

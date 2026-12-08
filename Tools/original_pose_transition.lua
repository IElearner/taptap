-- SPDX-License-Identifier: AGPL-3.0-only
local nativeFloat32=rawget(_G,'__mk_float32');if type(nativeFloat32)~='function'then nativeFloat32=nil end
--[[ Urho3D algorithm attribution (MIT)
The MIT License (MIT)

Copyright (c) 2008-2017 the Urho3D project.

Permission is hereby granted, free of charge, to any person obtaining a
copy of this software and associated documentation files (the "Software"),
to deal in the Software without restriction, including without limitation
the rights to use, copy, modify, merge, publish, distribute, sublicense,
and/or sell copies of the Software, and to permit persons to whom the
Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL
THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
DEALINGS IN THE SOFTWARE.
]]
-- Port of Urho3D 1.7.1 AnimationController weight control and AnimatedModel
-- state ordering. The source controller drives animation time explicitly at speed 0.
-- Its ScenePostUpdate fade clock is engine frame time, including paused towns;
-- it is independent of simulation speed and independent of clip sampling time.
-- Reference: https://github.com/urho3d/Urho3D/tree/1.7.1/Source/Urho3D/Graphics
local M={};local SDK
local function f(n)return(string.unpack('<f',string.pack('<f',n)))end
if nativeFloat32 then f=nativeFloat32 end
local function remove(list,item)for i,value in ipairs(list)do if value==item then table.remove(list,i);return end end end
local function less(a,b)return a.layer<b.layer end
-- Exact Container/Sort.h hybrid (including its equal-layer ordering above 16).
local function quick(a,first,last)
 while last-first>16 do
  local pivot=first+math.floor((last-first)/2)
  if less(a[first],a[pivot])and less(a[last-1],a[first])then pivot=first
  elseif less(a[last-1],a[pivot])and less(a[first],a[last-1])then pivot=last-1 end
  local i,j,value=first-1,last,a[pivot]
  while true do
   repeat j=j-1 until not less(value,a[j])
   repeat i=i+1 until not less(a[i],value)
   if i<j then a[i],a[j]=a[j],a[i]else break end
  end
  quick(a,first,j+1);first=j+1
 end
end
local function sort(a)
 quick(a,1,#a+1)
 for i=2,#a do local value,j=a[i],i;while j>1 and less(value,a[j-1])do a[j]=a[j-1];j=j-1 end;a[j]=value end
end
function M.Configure(sdk)SDK=assert(sdk)end
function M.Wrap(actor)
 if actor.originalPoseTransition then return actor.originalPoseTransition end
 local original=assert(actor.controller);local t={controls={},states={},byFile={},dirty=false}
 actor.originalPoseTransition=t
 local play,time,speed,stop,all=original.PlayExclusive,original.SetTime,original.SetSpeed,original.Stop,original.StopAll
 function original:PlayExclusive(file,layer,loop,fade)
  local okay=play(self,file,layer,loop,fade);if okay==false then return okay end
  local name=SDK.Reference('Animation',file).name;local state=t.byFile[name]
  if not state then
   state={file=name,time=0,weight=0,speed=1,layer=0,excluded={},length=f(SDK.Reference('Animation',name).length)}
   t.controls[#t.controls+1]=state;t.states[#t.states+1]=state;t.byFile[name]=state;t.dirty=true
  end
  if state.layer~=layer then state.layer=layer;t.dirty=true end
  state.loop=loop;state.target=1;state.fade=f(fade or 0)
  for _,other in ipairs(t.controls)do if other~=state and other.layer==layer then other.target=0;other.fade=state.fade end end
  -- The pure frontend's GetAnimationState writes the same bone mask table.
  -- A native replay reuses its existing state and does not reset bone weights.
  local row=actor.layers and actor.layers[layer];if row and row.file==file then row.excluded=state.excluded end
  return okay
 end
 function original:SetTime(file,value)
  local result=time(self,file,value);local state=assert(t.byFile[file],'SetTime without original animation state '..file)
  state.time=f(math.max(0,math.min(state.length,f(value))));return result
 end
 function original:SetSpeed(file,value)
  local result=speed(self,file,value);local state=assert(t.byFile[file],'SetSpeed without original animation state '..file)
  state.speed=f(value);return result
 end
 function original:Stop(file,fade)
  local result=stop and stop(self,file,fade);local state=t.byFile[file]
  if state then state.target=0;state.fade=f(fade or 0)end;return result
 end
 function original:StopAll(fade)
  local result=all(self,fade)
  for _,state in ipairs(t.controls)do state.target=0;state.fade=f(fade or 0)end;return result
 end
 return t
end
-- Call once after all source pose/controller commands and before pose sampling.
-- frameToken prevents extra Camera.Render/ReadFrame calls advancing a fade twice.
function M.Update(actor,engineDelta,frameToken)
 local t=actor.originalPoseTransition;if not t then return end
 assert(engineDelta>=0 and engineDelta<math.huge,'Invalid original engine delta')
 if frameToken~=nil and t.lastFrame==frameToken then return end
 if frameToken~=nil then t.lastFrame=frameToken end
 -- SetCompositeEnabled disables AnimationController with its source node.
 if actor.visible==false then return end
 local dt=f(engineDelta)
 for i=#t.controls,1,-1 do local state=t.controls[i]
  assert(state.speed==0,'Source SetSpeed(file,0) missing: '..state.file)
  if state.weight~=state.target then
   if state.fade>0 then
    local delta=f(f(1/state.fade)*dt)
    if state.weight<state.target then state.weight=math.min(f(state.weight+delta),state.target)
    else state.weight=math.max(f(state.weight-delta),state.target)end
   else state.weight=state.target end
  end
  if state.weight==0 and(state.target==0 or state.fade==0)then
   t.byFile[state.file]=nil;table.remove(t.controls,i);remove(t.states,state)
  end
 end
end
function M.Layers(actor)
 local t=actor.originalPoseTransition;if not t then return{}end
 if t.dirty then sort(t.states);t.dirty=false end
 local rows={}
 for _,state in ipairs(t.states)do
  local excluded={};for bone,value in pairs(state.excluded)do excluded[bone]=value end
  rows[#rows+1]={file=state.file,time=state.time,layer=state.layer,loop=state.loop,fade=state.fade,weight=state.weight,excluded=excluded}
 end
 return rows
end
M.Sort=sort -- source-order oracle tests only
return M

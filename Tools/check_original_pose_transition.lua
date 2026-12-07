-- SPDX-License-Identifier: AGPL-3.0-only
local T=assert(loadfile('Tools/original_pose_transition.lua'))()
T.Configure({Reference=function(_,file)return{name=file,length=2}end})
local function actor()
 local a={layers={},visible=true};local c={};a.controller=c
 function c:PlayExclusive(file,layer,loop,fade)a.layers[layer]={file=file,excluded={}};return true end
 function c:SetTime()end;function c:SetSpeed()end
 function c:Stop(file)for k,row in pairs(a.layers)do if row.file==file then a.layers[k]=nil end end end
 function c:StopAll()a.layers={}end
 T.Wrap(a);return a,c
end
local function near(a,b)assert(math.abs(a-b)<.000001,tostring(a)..' ~= '..tostring(b))end
local function weights(a)local rows={};for _,row in ipairs(T.Layers(a))do rows[row.file]=row end;return rows end
local a,c=actor();c:PlayExclusive('sit',0,true,0);c:SetSpeed('sit',0);c:SetTime('sit',1.7);a.layers[0].excluded.Hand=true
T.Update(a,0,1);near(weights(a).sit.weight,1)
c:PlayExclusive('meal',0,true,.12);c:SetSpeed('meal',0);c:SetTime('meal',.3)
T.Update(a,.03,2);local w=weights(a);near(w.sit.weight,.75);near(w.meal.weight,.25);near(w.sit.time,1.7);near(w.meal.time,.3);assert(w.sit.excluded.Hand)
T.Update(a,.03,2);near(weights(a).meal.weight,.25) -- a second camera render is not a second engine update
-- PlayExclusive of an already fading-out file reuses time, weight and bone mask.
c:PlayExclusive('sit',0,true,.12);c:SetSpeed('sit',0);w=weights(a);near(w.sit.time,1.7);near(w.sit.weight,.75);assert(a.layers[0].excluded.Hand)
T.Update(a,.03,3);w=weights(a);near(w.sit.weight,1);assert(not w.meal)
-- Pausing pose/simulation time leaves the native ScenePostUpdate fade active.
c:Stop('sit',.07);T.Update(a,.035,4);near(weights(a).sit.weight,.5);near(weights(a).sit.time,1.7)
a.visible=false;T.Update(a,.035,5);near(weights(a).sit.weight,.5)
a.visible=true;T.Update(a,.035,6);assert(next(weights(a))==nil)
-- FadeOthers is restricted to the played state's layer; StopAll zero applies on Update.
c:PlayExclusive('gait',2,true,0);c:SetSpeed('gait',0);c:SetTime('gait',.6)
c:PlayExclusive('dine',0,true,0);c:SetSpeed('dine',0);T.Update(a,0,7)
c:PlayExclusive('rise',0,true,.12);c:SetSpeed('rise',0);c:SetTime('rise',20);T.Update(a,.06,8)
w=weights(a);near(w.gait.weight,1);near(w.gait.time,.6);near(w.dine.weight,.5);near(w.rise.weight,.5);near(w.rise.time,2)
local ordered=T.Layers(a);assert(ordered[1].file=='dine'and ordered[2].file=='rise'and ordered[3].file=='gait')
c:StopAll(0);assert(#T.Layers(a)==3);T.Update(a,0,9);assert(#T.Layers(a)==0)
-- A bridge/one-shot transition passes fade=0 in the original chooser: replace immediately.
c:PlayExclusive('course_bridge',0,true,0);c:SetSpeed('course_bridge',0);c:SetTime('course_bridge',-.3);T.Update(a,0,10)
near(weights(a).course_bridge.time,0);near(weights(a).course_bridge.weight,1)
c:PlayExclusive('dine_next',0,true,0);c:SetSpeed('dine_next',0);T.Update(a,0,11);assert(not weights(a).course_bridge);near(weights(a).dine_next.weight,1)
-- A missing source SetSpeed(0) must never become a second animation clock.
local bad,bc=actor();bc:PlayExclusive('bad',0,true,0);assert(not pcall(T.Update,bad,.01,1))
print('Original controller transition PASS: sit/meal/rise, bridge zero fade, frozen old times/masks, same-file reversal, pause versus disabled node, layer order, clamped time, StopAll, render-frame guard, no double clock')

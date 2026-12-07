-- A tool exists either on its own rack or in one worker's measured hand.
-- Arm IK targets actual grip/tip geometry exported from Blender (metres).
local A=require('scheme1.Assets')
local T=require('scheme1.Library').equipment
local M={}
local function q(v)return Quaternion(v[1],v[2],v[3])end
local function lerp(a,b,t)return a+(b-a)*t end
local function smooth(t)t=math.max(0,math.min(1,t));return t*t*(3-2*t)end
local function world(a,p)return a.node.worldPosition+a.node.worldRotation*p end
local function localPoint(a,p)return a.node.worldRotation:Inverse()*(p-a.node.worldPosition)end
local function node(a,index,definition)
 local key='equipment-'..index
 if not a.tools[key]then a.tools[key]=A.Prefab(a.scene,definition.prefab,a.node,key)end
 return a.tools[key]
end
local function put(a,n,side,rotation,scale)
 n.worldPosition=a.joints['Hand'..side].worldPosition
 n.worldRotation=rotation;n.scale=Vector3(scale,scale,scale);A.SetEnabled(n,true)
end
local function carryGrip(side)return Vector3(side=='L'and-.22 or .22,.96,.22)end
local long={axe=true,pick=true,shovel=true,hoe=true,fishingrod=true,practiceSpear=true}
local strikes={hammer=true,mallet=true,cleaver=true,carpentersAxe=true,axe=true,pick=true}
local function fieldPose(a,d,phase)
 local kind=d.toolClass
 local at,rotation=Vector3(.12,1.04,.28),Quaternion()
 if kind=='axe'then at=Vector3(.10,1.05,.31);rotation=Quaternion(-math.max(0,phase)*24,0,0)
 elseif kind=='pick'then at=Vector3(0,1.08,.16);rotation=Quaternion(15-math.max(0,phase)*22,0,0)
 elseif kind=='shovel'or kind=='hoe'then at=Vector3(0,1.16,.16);rotation=Quaternion(70-phase*3,0,0)
 elseif kind=='fishingrod'then at=Vector3(0,1.16,.16);rotation=Quaternion(35+phase,0,0)
 elseif kind=='sickle'then at=Vector3(.13,.93,.25);rotation=Quaternion(45,phase*8,0)
 elseif kind=='shears'then at=Vector3(.14,1.03,.30);rotation=Quaternion(0,0,phase*4)
 elseif kind=='basket'then at=carryGrip('L')end
 return world(a,at),a.node.worldRotation*rotation
end
function M.Update(a,s,arm)
 if not s.toolSystem then return end
 local mode=s.mode;local stations=s.tools or{};local held=s.toolsHeld or{}
 local time=s.time or 0;local phase=math.sin(time*6)
 a.toolContactError=0
 local rotations,grips={},{}
 -- Secondary tools settle before primary tools use their measured strike face.
 for index=#stations,1,-1 do
  local station=stations[index];local d=assert(T.tools[station.prop]);local side=station.side or(index==1 and'R'or'L')
  if held[index]then
   local rotation=a.node.worldRotation*q(d.holdRotation or{0,0,0})
   local grip=world(a,carryGrip(side));local scale=station.scale or 1
   if mode=='work'and s.outdoorWork then
    if s.outdoorPlan then grip,rotation=require('scheme1.OutdoorMotion').Grip(a,s,d,phase)
    else grip,rotation=fieldPose(a,d,phase)end
   elseif mode=='work'and s.contact then
    local contact=A.V(s.contact)
    if index==1 then
     if d.toolClass=='horn'then
      grip=world(a,Vector3(.10,1.33,.18));rotation=a.node.worldRotation*Quaternion(-15,0,0)
     elseif d.toolClass=='practiceSpear'then
      grip=world(a,Vector3(-.01,1.03,.12+phase*.025));rotation=a.node.worldRotation*Quaternion(-12,0,0)
     else
      local secondary=stations[2]and T.tools[stations[2].prop]
      local target=contact
      if d.toolClass=='shovel'or d.toolClass=='hoe'then rotation=rotation*Quaternion(45,0,0)
      elseif d.toolClass=='fishingrod'then rotation=rotation*Quaternion(35,0,0)end
      if secondary and secondary.strikeFace and grips[2]then
       target=grips[2]+rotations[2]*A.V(secondary.strikeFace)*scale
      end
      if strikes[d.toolClass]then
       local lift=math.max(0,phase)
       rotation=rotation*Quaternion(-lift*23,0,0)
       target=target+Vector3(0,lift*.15,0)
      elseif d.toolClass=='saw'or d.toolClass=='plane'then
       target=target+a.node.worldRotation*Vector3(phase*.028,0,0)
      elseif d.toolClass=='drawknife'then
       target=target+a.node.worldRotation*Vector3(0,0,phase*.035)
      elseif d.toolClass=='ladle'or d.toolClass=='saltLadle'or d.toolClass=='castingLadle'then
       target=target+a.node.worldRotation*Vector3(math.sin(time*3)*.035,0,math.cos(time*3)*.025)
      elseif d.toolClass=='feedScoop'or d.toolClass=='grainScoop'then
       rotation=rotation*Quaternion(0,0,phase*5)
      else target=target+Vector3(0,math.max(0,phase)*.012,0)end
      grip=target-rotation*A.V(d.tip)*scale
     end
    elseif d.strikeFace then
     -- Chisel itself stays on the stone/wood; the mallet strikes its head.
     grip=contact-rotation*A.V(d.tip)*scale
    elseif d.toolClass=='tongs'then
     grip=contact-rotation*A.V(d.tip)*scale+a.node.worldRotation*Vector3(-.06,0,0)
    elseif d.toolClass=='ledger'or d.toolClass=='tablet'then grip=world(a,Vector3(-.20,1.02,.28))
    else grip=world(a,carryGrip(side))end
   else
    rotation=a.node.worldRotation*(long[d.toolClass]and Quaternion(-65,0,0)or Quaternion())
   end
   -- Pick and return meet the very same parked grip and orientation.
   if s.activeTool==index and(mode=='takeTool'or mode=='returnTool')then
    local progress=s.timer or 0
    local park=A.V(station.worldGrip);local parkQ=q(station.rotation or{0,0,0})*q(d.parkRotation or{0,0,0})
    local t=mode=='takeTool'and smooth((progress-6)/6)or smooth(progress/6)
    if mode=='takeTool'then grip=lerp(park,grip,t);rotation=parkQ:Slerp(rotation,t)
    else grip=lerp(grip,park,t);rotation=rotation:Slerp(parkQ,t)end
   end
   rotations[index],grips[index]=rotation,grip
   local n=node(a,index,d)
   if s.carry and mode=='walk'then
    -- Both hands can carry real goods; the worker keeps their own axe on a strap.
    n.worldPosition=world(a,Vector3(side=='L'and-.22 or .22,1.02,-.21))
    n.worldRotation=a.node.worldRotation*Quaternion(-70,0,0);n.scale=Vector3(scale,scale,scale);A.SetEnabled(n,true)
   else
    arm(a,side,localPoint(a,grip))
    put(a,n,side,rotation,scale)
    if mode=='work'and #stations==1 and d.grips.left and(s.outdoorPlan or not(s.outdoorWork and d.toolClass=='axe'))then
     arm(a,'L',localPoint(a,n.worldPosition+rotation*A.V(d.grips.left)*scale))
    end
    if mode=='work'then
     a.toolContactError=math.max(a.toolContactError,(n.worldPosition-grip).length)
    end
   end
  elseif s.activeTool==index and(mode=='takeTool'or mode=='returnTool')then
   local progress=s.timer or 0
   local at=world(a,carryGrip(side));local parked=A.V(station.worldGrip)
   local t=mode=='takeTool'and smooth(progress/6)or 1-smooth((progress-6)/6)
   arm(a,side,localPoint(a,lerp(at,parked,t)))
  end
 end
 if(mode=='machineOn'or mode=='machineOff')and s.machineGrip then
  local timer=s.timer or 0
  local t=timer<4 and smooth(timer/4)or timer<=8 and 1 or 1-smooth((timer-8)/4)
  arm(a,'R',lerp(carryGrip('R'),localPoint(a,A.V(s.machineGrip)),t))
 end
 if(s.nurseryCan or mode=='nurseryTake'or mode=='nurseryReturn')and T.tools.wateringCan then
  local d=T.tools.wateringCan
  local rotation=a.node.worldRotation*Quaternion(0,0,mode=='nurseryCare'and-18 or 0)
  local grip=world(a,Vector3(.18,1.04,.27))
  -- The spout stays above the low seed bed; water falls to it. Reaching the
  -- bed surface itself with the wrist would force an impossible long arm.
  if mode=='nurseryCare'and s.contact then grip=A.V(s.contact)+Vector3(0,.55,0)-rotation*A.V(d.tip)end
  if(mode=='nurseryTake'or mode=='nurseryReturn')and s.nurseryParkGrip then
   local parked=A.V(s.nurseryParkGrip);local parkedRotation=q(s.nurseryParkRotation or{0,0,0})
   local timer=s.timer or 0
   if s.nurseryCan then
    if mode=='nurseryTake'then
     local t=smooth((timer-6)/6);grip=lerp(parked,grip,t);rotation=parkedRotation:Slerp(rotation,t)
    else
     local t=smooth(timer/6);grip=lerp(grip,parked,t);rotation=rotation:Slerp(parkedRotation,t)
    end
   else
    local t=mode=='nurseryTake'and smooth(timer/6)or 1-smooth((timer-6)/6)
    arm(a,'R',localPoint(a,lerp(grip,parked,t)))
   end
  end
  if s.nurseryCan then
   arm(a,'R',localPoint(a,grip))
   put(a,node(a,99,d),'R',rotation,1)
  end
 end
 if require('scheme1.Library').version>=3 then require('scheme1.OutdoorMotion').AfterPose(a,s,arm)end
end
return M

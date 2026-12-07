-- Real 3D joints: feet, hands and held tools share the same measured model.
local Assets=require('scheme1.Assets')
local D=require('data.Scheme1Characters')
local WoodImpact=require('scheme1.WoodImpact')
local M={}
local yaw={S=0,E=90,N=180,W=270}
function M.SetVisible(actor,visible)
 if not visible then WoodImpact.Hide(actor)end
 if actor.skinned then
  if actor.visible==visible then return end
  actor.visible=visible;Assets.SetCompositeEnabled(actor.node,visible)
  if not visible then
   for _,item in ipairs(actor.attachments)do Assets.SetCompositeEnabled(item.node,false)end
   actor.attachments={};require('scheme1.SkinnedActors').Release(actor)
  end
 else Assets.SetCompositeEnabled(actor.node,visible) end
end
function M.CreateTown(scene,role,buildingKind)
 local actor=require('scheme1.SkinnedActors').Create(scene,role,buildingKind) or M.Create(scene,role)
 if actor.skinned then WoodImpact.Prepare(actor)end
 return actor
end
local toolFor={saw='saw',chisel='chisel',hammer='hammer',plane='plane',scrape='knife',sew='needle',cut='knife',
 stir='ladle',knead=nil,feed='bowl',grain='sack',weigh='coin',write='quill',count='coin',serve='mug',
 pick='pick',quarry='pick',harvest='sickle',plant='shovel',chop='axe',fish='fishingrod',pickGrapes='basket',
 draw='bucket',pump='bucket',crank=nil,bellows=nil,pour='ladle',brush='brush',press='mallet',boil='ladle',sort=nil,train='lance',watch='spyglass',assemble='hammer'}
local joints={'Body','UpperArmL','ForearmL','HandL','UpperArmR','ForearmR','HandR','LegL','ShinL','LegR','ShinR'}
function M.Create(scene,role)
 local d=D.roles[role]or D.roles.utSerf
 local root=Assets.Prefab(scene,d.prefab,nil,role)
 local a={node=root,role=role,joints={},tools={},scene=scene,contactError=0}
 for _,name in ipairs(joints)do a.joints[name]=assert(root:GetChild(name,true),'missing joint '..name)end
 return a
end
local function reset(a)
 for _,name in ipairs({'Body','UpperArmL','ForearmL','UpperArmR','ForearmR','LegL','ShinL','LegR','ShinR'})do a.joints[name].rotation=Quaternion()end
 for _,tool in pairs(a.tools)do Assets.SetEnabled(tool,false)end
end
local function arm(a,side,target)
 local upper=a.joints['UpperArm'..side];local lower=a.joints['Forearm'..side]
 local delta=target-upper.position;local distance=math.max(.02,delta.length)
 local l1,l2=D.upperLen,D.foreLen
 local d=math.min(l1+l2-.003,math.max(math.abs(l1-l2)+.003,distance))
 local forward=delta/distance
 local pole=Vector3(side=='L'and-.8 or .8,-.15,-.45)
 local projected=pole-forward*pole:DotProduct(forward)
 if projected.length<.001 then projected=Vector3(0,0,1)end
 local along=(l1*l1-l2*l2+d*d)/(2*d)
 local radius=math.sqrt(math.max(0,l1*l1-along*along))
 local elbow=forward*along+projected.normalized*radius
 local endPoint=forward*d
 local q=Quaternion(Vector3(0,-1,0),elbow.normalized)
 upper.rotation=q
 lower.rotation=Quaternion(Vector3(0,-1,0),(q:Inverse()*(endPoint-elbow)).normalized)
 a.contactError=math.max(a.contactError,math.max(0,distance-d))
end
local function prop(a,name,side,rotation,offset,scale)
 if not name then return end
 local node=a.tools[name]
 if not node then node=Assets.Prop(a.scene,name,a.joints['Hand'..(side or'R')]);if not node then return end;a.tools[name]=node end
 node:SetParent(a.joints['Hand'..(side or'R')]);Assets.SetEnabled(node,true)
 node.worldRotation=a.node.worldRotation*(rotation or Quaternion())
 node.worldPosition=a.joints['Hand'..(side or'R')].worldPosition+(offset or Vector3(0,0,0))
 node.scale=Vector3(scale or 1,scale or 1,scale or 1)
end
local function localPoint(a,world)return a.node.worldRotation:Inverse()*(world-a.node.worldPosition)end
local function sit(a,height)
 local h=math.max(.31,math.min(.58,height or .44))
 local bend=math.deg(math.acos(math.max(-1,math.min(1,(h-D.lowerLeg)/D.upperLeg))))
 a.node.position=a.node.position+Vector3(0,h-.6,0)
 for _,side in ipairs({'L','R'})do
  a.joints['Leg'..side].rotation=Quaternion(-bend,0,0)
  a.joints['Shin'..side].rotation=Quaternion(bend,0,0)
 end
end
local function legacyUpdate(a,state)
 M.SetVisible(a,state.visible~=false);if state.visible==false then return end
 a.node.position=Assets.V(state.position);a.node.rotation=Quaternion(0,yaw[state.direction]or 0,0)
 reset(a);a.contactError=0
 local mode=state.mode or'idle';local t=state.time or 0
 if mode=='walk'then
  local step=math.sin((state.distance or t*2)*5)
  a.joints.LegL.rotation=Quaternion(step*24,0,0);a.joints.LegR.rotation=Quaternion(-step*24,0,0)
  a.joints.ShinL.rotation=Quaternion(math.max(0,-step)*22,0,0);a.joints.ShinR.rotation=Quaternion(math.max(0,step)*22,0,0)
  if state.leading then
   arm(a,'R',Vector3(.24,.94,.08))
  elseif state.carry then
   arm(a,'R',Vector3(.14,1.12,.3));arm(a,'L',Vector3(-.14,1.10,.3))
   local name=Assets.WareName(state.carry)
   if state.carry=='wtTrunk'then
    arm(a,'R',Vector3(.36,1.28,.05));prop(a,'log','R',Quaternion(0,-90,0),nil,.8)
   else prop(a,name,'R',Quaternion(),nil,.65)end
  elseif not state.toolSystem and(a.role=='utBuilder'or a.role=='utWoodcutter')then
   arm(a,'R',Vector3(.21,1.28,.10));prop(a,a.role=='utBuilder'and'shovel'or'axe','R',Quaternion(-30,0,0),nil,.9)
  end
 elseif mode=='work'then
  local kind=state.work or'work';local tool=toolFor[kind]
  local contact=state.contact and localPoint(a,Assets.V(state.contact))or Vector3(0,1.02,.47)
  local handZ=math.min(.43,math.max(.25,contact.z-(kind=='saw'and .33 or .18)))
  local handY=math.max(.81,math.min(1.25,contact.y))
  local motion=math.sin(t*8)
  if kind=='chisel'then
   arm(a,'R',Vector3(.14,handY+math.max(0,motion)*.15,handZ))
   arm(a,'L',Vector3(-.10,handY-.03,.40))
   prop(a,'mallet','R',Quaternion(-35+motion*25,-90,0))
   prop(a,'chisel','L',Quaternion(180,0,0),nil,.8)
  elseif kind=='hammer'or kind=='pick'or kind=='chop'or kind=='quarry'then
   local lift=math.max(0,motion)*.24
   arm(a,'R',Vector3(.12,handY+lift,handZ));arm(a,'L',Vector3(-.15,handY-.03,math.min(.45,handZ+.07)))
   prop(a,tool,'R',Quaternion(-35+motion*40,-90,0))
  elseif kind=='saw'or kind=='plane'or kind=='scrape'then
   arm(a,'R',Vector3(.12,handY,handZ+motion*.055));arm(a,'L',Vector3(-.16,handY-.04,.42))
   prop(a,tool,'R',Quaternion(0,-90,0))
  elseif kind=='feed'then
   arm(a,'R',Vector3(.10,1.02,.40));arm(a,'L',Vector3(-.12,.98,.37))
   prop(a,'bowl','R',Quaternion(0,0,math.floor(t*5)%2*6))
  elseif kind=='grain'then
   arm(a,'R',Vector3(.13,1.12,.37));arm(a,'L',Vector3(-.11,1.10,.37))
   prop(a,'sack','R',Quaternion(0,0,-18+motion*3),nil,.55)
  elseif kind=='crank'or kind=='bellows'then
   local y=kind=='crank'and 1.23 or handY
   arm(a,'R',Vector3(.12,y+motion*.025,.37));arm(a,'L',Vector3(-.12,y,.35))
  elseif kind=='cut'or kind=='brush'then
   arm(a,'R',Vector3(.13,handY+math.max(0,motion)*.06,handZ));arm(a,'L',Vector3(-.12,handY-.03,.40))
   prop(a,tool,'R',Quaternion(75+motion*10,0,0),nil,.85)
  elseif kind=='watch'then
   arm(a,'R',Vector3(.12,1.38,.24));arm(a,'L',Vector3(-.12,1.34,.30))
   prop(a,'spyglass','R',Quaternion(-90,0,0),nil,.85)
  elseif kind=='fish'then
   arm(a,'R',Vector3(.10,1.10,.33));arm(a,'L',Vector3(-.14,.98,.3));prop(a,'fishingrod','R',Quaternion(-42,0,0))
  elseif kind=='stir'or kind=='boil'or kind=='knead'or kind=='serve'then
   arm(a,'R',Vector3(.12+motion*.04,handY,handZ));arm(a,'L',Vector3(-.13,handY-.03,.40));prop(a,tool,'R',Quaternion(-25,0,0))
  else
   arm(a,'R',Vector3(.10,handY+motion*.025,handZ));arm(a,'L',Vector3(-.15,handY-.03,.38));prop(a,tool,'R',Quaternion(-25,0,0),nil,.85)
  end
 elseif mode=='take'or mode=='put'then
  arm(a,'R',Vector3(.12,1.0,.38));arm(a,'L',Vector3(-.12,.98,.36))
  if state.carry then prop(a,Assets.WareName(state.carry),'R',Quaternion(),nil,.65)end
 elseif mode=='rest'or mode=='restStart'or mode=='rise'or mode=='dine'then
  local rest=state.rest or'idle'
  if rest=='sit'then
   sit(a,state.seatHeight)
   arm(a,'R',Vector3(.19,.86,.20));arm(a,'L',Vector3(-.19,.86,.20))
  elseif rest=='tea'or rest=='rock'or mode=='dine'then
   sit(a,state.seatHeight)
   local drinking=math.floor(t*1.2)%4==0
   arm(a,'R',Vector3(.12,drinking and 1.35 or .97,drinking and .17 or .35))
   arm(a,'L',Vector3(-.17,.90,.3));prop(a,'mug','R',Quaternion())
  elseif rest=='recline'then
   sit(a,state.seatHeight);a.joints.Body.rotation=Quaternion(-22,0,0)
  elseif rest=='wash'then
   arm(a,'R',Vector3(.11,1.0,.36+math.sin(t*4)*.02));arm(a,'L',Vector3(-.09,1.0,.37))
  elseif rest=='wipe'or rest=='towel'then
   arm(a,'R',Vector3(.1,1.40,.18));arm(a,'L',Vector3(-.18,.86,.17))
  elseif rest=='stretch'then
   arm(a,'R',Vector3(.38,1.45,.05));arm(a,'L',Vector3(-.38,1.45,.05))
  elseif rest=='read'or rest=='ledger'then
   arm(a,'R',Vector3(.11,1.02,.35));arm(a,'L',Vector3(-.13,1.02,.35));prop(a,'book','R',Quaternion(),nil,.6)
  elseif rest=='drink'or rest=='smell'then
   arm(a,'R',Vector3(.10,1.35,.2));prop(a,'mug','R',Quaternion())
  elseif rest=='check'then
   arm(a,'R',Vector3(.11,1.16,.31));prop(a,'stone','R',Quaternion(),nil,.28)
  elseif rest=='basket'then
   arm(a,'R',Vector3(.13,.98,.34));arm(a,'L',Vector3(-.15,.98,.34));prop(a,'basket','R',Quaternion(),nil,.65)
  elseif rest=='talk'then
   arm(a,'R',Vector3(.29,1.03+math.sin(t*2)*.02,.21))
  elseif rest=='sharpen'then
   arm(a,'R',Vector3(.13,1.0,.37));arm(a,'L',Vector3(-.12,1.0,.37));prop(a,'whetstone','R',Quaternion(),nil,.7)
  elseif rest=='lean'or rest=='window'or rest=='balcony'or rest=='rail'or rest=='fence'then
   local at=state.restContact and localPoint(a,Assets.V(state.restContact))or Vector3(0,1.0,.39)
   arm(a,'R',Vector3(at.x+.18,at.y+.025,at.z-.015))
   arm(a,'L',Vector3(at.x-.18,at.y+.025,at.z-.015))
  end
 end
 return a.contactError
end
function M.Update(a,state)
 if a.skinned then
  local result=require('scheme1.SkinnedActors').Update(a,state)
  WoodImpact.Update(a,state)
  return result
 end
 local base=state
 if state.toolSystem and(state.mode=='work' or state.mode=='takeTool' or state.mode=='returnTool' or state.mode=='machineOn' or state.mode=='machineOff')then
  base={};for k,v in pairs(state)do base[k]=v end;base.mode='idle'
 elseif state.mode=='nurseryCare'then
  base={};for k,v in pairs(state)do base[k]=v end;base.mode='idle'
 elseif state.mode=='placeMaterial'then
  base={};for k,v in pairs(state)do base[k]=v end;base.mode='put'
 end
 legacyUpdate(a,base)
 if state.visible~=false and state.crouch then sit(a,state.crouchHeight or(state.outdoorPlan and state.outdoorPlan.crouchHeight)or .4)end
 if state.visible~=false then require('scheme1.ToolMotion').Update(a,state,arm)end
 if state.visible~=false and state.nurseryCarry then
  arm(a,'L',Vector3(-.21,.97,.24))
  local d=Assets.PropDefinition('rootedSapling')
  if d then
   local offset=d.grip or{0,0,0};local rotation=a.node.worldRotation
   prop(a,'rootedSapling','L',Quaternion(),-(rotation*Assets.V(offset)),1)
  end
 end
 return a.contactError
end
return M

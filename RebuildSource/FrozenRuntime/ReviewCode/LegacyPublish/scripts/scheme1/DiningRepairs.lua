-- Reviewed Blender dining loops overlay the retained release motion bank.
local M={}
local checked,bank,reviewBank=false,nil,nil
local path='tripo-cast-v1/dining-repair-v1/actions.json'
function M.Data()
 if reviewBank then return reviewBank end
 if not checked then
  checked=true
  if cache:Exists(path)then
   local f=assert(cache:GetFile(path));local value=cjson.decode(f:ReadString());f:Close()
   if value.version==1 and value.reviewed==true then bank=value end
  end
 end
 return bank
end
-- Explicit validation entries inspect candidates without activating a file.
function M.SetReviewBank(value)reviewBank=value end
function M.Definition(d)
 local data=M.Data();local entry=data and data.roles and data.roles[d.role]
 if not entry or d.diningRepairInstalled then return d end
 assert(entry.model==d.model and entry.sourceSHA256==d.sourceSHA256,'dining repair source differs from '..d.role)
 assert(d.blenderActions,'release body must load before dining repair')
 d.diningLoops={};d.diningBridges={};d.diningTransitions={}
 for name,motion in pairs(entry.clips)do
  local alias=name..'_repaired'
  local clip={};for key,value in pairs(motion)do clip[key]=value end
  clip.fullBody=true;clip.mode='dine';d.clips[alias]=clip;d.blenderActions[alias]=clip
  if motion.seatTransition then
   local target=assert(entry.clips[motion.forLoop],'dining transition has no reviewed loop')
   assert(motion.sourceLoopSHA256==target.animationSHA256,'dining transition source changed')
   d.diningTransitions[motion.forLoop]=alias
  elseif motion.courseBridge then d.diningBridges[name]=alias
  else
   assert(motion.seatedLoop and motion.socket and motion.prop,'incomplete dining loop '..alias)
   d.diningLoops[name]=alias
  end
 end
 d.diningRepairInstalled=true
 return d
end
function M.ParkCup(node)
 local data=M.Data()
 if data and data.worldCupParkYaw then node.rotation=Quaternion(data.worldCupParkYaw,Vector3.UP)end
end
function M.SeatFraction(definition,seat,wine,phase)
 local data=M.Data();local role=definition and definition.role
 local entry=data and data.roles and data.roles[role]
 if not entry then return phase end
 local even=(seat or 1)%2==0
 local left=wine and even or not wine and not even
 local loop=(wine and'dine_drink'or'dine')..(left and'_left'or'')
 local transition=entry.clips[loop..'_seat']
 local finish=transition and transition.approachEndPhase
 if not finish then return phase end
 return math.max(0,math.min(1,phase/finish))
end
function M.SpoonPosition(setting)
 local data=M.Data();local spec=data and data.spoonPark
 if not spec or not setting.feet or not setting.yawDeg then return end
 local angle=math.rad(setting.yawDeg);local s,c=math.sin(angle),math.cos(angle)
 local x=(s<0 and 1 or-1)*spec.x
 return {setting.feet[1]+c*x+s*spec.z,setting.feet[2]+spec.y,setting.feet[3]-s*x+c*spec.z}
end
function M.ParkSpoon(node,setting)
 local point=M.SpoonPosition(setting)
 if point then
  node.position=Vector3(point[1],point[2],point[3])
  node.rotation=Quaternion(setting.yawDeg,Vector3.UP)
 end
end
return M

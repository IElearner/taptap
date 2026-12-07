-- Building-local Blender tracks. All timing comes from the displayed production pose.
local M={}
local tracks={}
function M.Warm(spec)
 if spec and not tracks[spec.file]then
  local f=assert(cache:GetFile(spec.file),'missing machine track '..spec.file)
  local rows=cjson.decode(f:ReadString());f:Close()
  assert(#rows>=2 and spec.fps==30)
  for i,row in ipairs(rows)do
   assert(row.frame==i-1)
   for _,name in ipairs(spec.nodes)do
    local n=assert(row.nodes[name]);assert(#n.rotationXYZW==4 and #n.scale==3 and #n.position==3)
   end
  end
  tracks[spec.file]=rows
 end
end
local function vec(a,b,t,dy)
 return Vector3(a[1]+(b[1]-a[1])*t,a[2]+(b[2]-a[2])*t+(dy or 0),a[3]+(b[3]-a[3])*t)
end
local function quat(q)return Quaternion(q[4],q[1],q[2],q[3])end
function M.Reset(view)
 for _,item in ipairs(view.machineOverrides or{})do
  item.node.position=item.position;item.node.rotation=item.rotation;item.node.scale=item.scale
 end
 view.machineOverrides=nil;view.machineBucket=nil
end
local function moldPresent(view,prop)
 if view.workpieceProp==prop and view.workpiece and view.workpiece.enabled then return true end
 for _,item in pairs(view.phaseNodes or{})do if item.prop==prop and item.node.enabled then return true end end
 return false
end
-- The distant body can hold a previously loaded pose. Match the actual
-- selected model to its authored sample instead of advancing an unseen hand.
function M.Distant(bank,pose,frame)
 local spec=bank and bank.machineMotion
 if not(spec and pose.mode=='work' and frame)then return end
 for _,name in ipairs({spec.clip,spec.enter,spec.exit})do
  local clip=bank.clips[name]
  for i,row in ipairs(clip and clip.frames or{})do
   if row.model==frame.model then
    local _,_,cycles,total=require('scheme1.ProductionMotion').WorkPlayback({productionBank=bank,clips=bank.clips},pose,spec.clip)
    return {visible=true,pose=pose,clip=name,clipTime=clip.phases[i]*clip.duration,workCompletedLoops=cycles,workTotalLoops=total}
   end
  end
 end
end
function M.Apply(view,actor)
 local spec=view.definition.machineMotion
 if not spec then return end
 local p=actor and actor.pose
 local collecting=p and (p.mode=='collectOutput' or p.mode=='take' and p.benchTransfer
  and p.transferSlot and p.transferSlot.group=='bench')
 if spec.liftNode and view.machineBucket and actor and actor.visible and p and p.inView and view.nearLoaded
  and (p.mode=='machineOff' or p.mode=='returnTool' or p.mode=='walk' or collecting)then
  local height=view.machineBucket
  M.Reset(view)
  local item=view.motion[spec.liftNode]
  local u=collecting and math.max(0,math.min(1,(p.timer or 0)/math.max(1,p.actionDuration or 12)))or 0
  local base=item.position
  item.node.position=Vector3(height.x+(base.x-height.x)*u,height.y+(base.y-height.y)*u,height.z+(base.z-height.z)*u)
  if u<1 then view.machineBucket=height;view.machineOverrides={item}end
  return
 end
 if not(actor and actor.visible and p and p.inView and p.mode=='work' and p.kamWork and p.workDuration
  and view.nearLoaded and view.renderVisible~=false and not view.renderDistant
  and (not spec.requiresProp or moldPresent(view,spec.requiresProp)))then M.Reset(view);return end
 local name=actor.clip
 local enter=name==spec.enter;local leave=name==spec.exit
 if not(enter or leave or name==spec.clip)then M.Reset(view);return end
 M.Warm(spec)
 local rows=tracks[spec.file];local last=#rows-1
 local frame=enter and 0 or leave and last or math.max(0,math.min(last,actor.clipTime*spec.fps))
 local i=math.floor(frame);local t=frame-i;local left=rows[i+1].nodes;local right=rows[math.min(i+2,#rows)].nodes
 local count=actor.workCompletedLoops or math.floor(math.max(0,p.workElapsed or 0)/(last/spec.fps))
 if leave then count=math.max(0,count-1)end
 if view.machineOverrides and #view.machineOverrides~=#spec.nodes then M.Reset(view)end
 if not view.machineOverrides then
  view.machineOverrides={}
  for _,key in ipairs(spec.nodes)do view.machineOverrides[#view.machineOverrides+1]=assert(view.motion[key],'missing tracked machine node '..key)end
 end
 for index,key in ipairs(spec.nodes)do
  local node=view.machineOverrides[index].node;local a,b=left[key],right[key]
  local dy=0
  if spec.liftNode==key then
   local bottom=rows[1].nodes[key].position[2]
   local rise=rows[#rows].nodes[key].position[2]-bottom
   local localY=a.position[2]+(b.position[2]-a.position[2])*t-bottom
   local total=actor.workTotalLoops or math.max(1,p.workDuration/(last/spec.fps))
   local travel=math.min(spec.liftLimit,total*rise)
   dy=travel*math.min(1,math.max(0,(count+localY/rise)/total))-localY
  end
  node.position=vec(a.position,b.position,t,dy)
  node.rotation=quat(a.rotationXYZW):Slerp(quat(b.rotationXYZW),t)
  node.scale=vec(a.scale,b.scale,t)
  if spec.liftNode==key then view.machineBucket=node.position end
 end
end
return M

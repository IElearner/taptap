-- A school pays from its own delivered coins. One serialized ticket owns a training cycle.
local C=require('reborn.Catalog')
local Book=require('reborn.StockBook')
local Space=require('reborn.Space')
local S={}
local fee=C.definitions.chinese.schoolFee
local function choose(w,kind,id)
 if id then local b=w.buildings[id];if b and b.type==kind and b.state=='complete' then return b end;return end
 for _,key in ipairs(C.Keys(w.buildings))do local b=w.buildings[key];if b.type==kind and b.state=='complete'and b.enabled then return b end end
end
function S.Enqueue(w,kind,id)
 local b=choose(w,'htSchool',id);local def=C.definitions.units[kind]
 if not b or not b.enabled then return false,'需要开放的工曹署'end
 if not def or not def.schoolTrainable then return false,'此职业不能在工曹署受训'end
 b.schoolSerial=(b.schoolSerial or 0)+1
 local ticket=tostring(b.id)..'/'..b.schoolSerial
 b.queue[#b.queue+1]={id=ticket,kind=kind}
 return true,'已报名，等待校内学费',ticket
end
function S.Cancel(w,id,ticket)
 local b=choose(w,'htSchool',id);if not b then return false,'未找到工曹署'end
 for i,q in ipairs(b.queue)do if q.id==ticket then table.remove(b.queue,i);return true,'已取消未开课报名' end end
 if b.schoolJob and b.schoolJob.id==ticket then b.schoolJob=nil;return true,'已中止受训，开课学费已用'end
 return false,'未找到报名记录'
end
function S.Demands(b,wanted)
 if b.type=='htSchool'and #b.queue>0 then wanted[fee.ware]=math.min(3,#b.queue)*fee.amount end
 if b.type=='htMoneyHouse' then wanted.wtGold=2 end
 for ware,n in pairs(b.hireWanted or{})do wanted[ware]=n end
end
function S.Update(w,b,add)
 if b.type~='htSchool'or not b.enabled or b.state~='complete'then return end
 if not b.schoolJob and b.queue[1]then
  if not Book.Consume(w.book,'b:'..b.id,fee.ware,fee.amount,'工曹署校内开课学费')then b.phase='等候校内铜钱';return end
  b.schoolJob=table.remove(b.queue,1);b.schoolJob.ticks=0
 end
 local j=b.schoolJob;if not j then return end
 j.ticks=j.ticks+1;b.phase='工曹署受训'
 local c=C.definitions.constants
 if j.ticks>=c.schoolTrainTicks+c.schoolExitDelay then
  local door=Space.Door(w.spatial.buildings[b.id]);local role=j.kind=='utSerf'and'carrier'or j.kind=='utBuilder'and'builder'or'worker'
  local u=add(w,j.kind,door.x,door.y,role)
  u.trainedAt=b.id;u.trainingTicket=j.id;u.commute={phase='leaveSchool',buildingId=b.id}
  u.route={b.entrance};u.routeIndex=1;b.schoolJob=nil
  w.metrics.graduated=(w.metrics.graduated or 0)+1
 end
end
local clerks={htMoneyHouse='utMoneyChanger',htSchool='utRecruit',htTownHall='utRecruit'}
function S.Role(b)
 local role=C.buildings[b.type].worker
 if role and role~='utNone'then return role end
 return clerks[b.type]
end
function S.Assign(w,route,move)
 for _,id in ipairs(C.Keys(w.units))do
  local u=w.units[id]
  local j=u.commute
  if u.alive and not u.meal then
   if j and j.phase=='returnHome' then
    local b=w.buildings[j.buildingId];local p=b and route(w,u,b.entrance,false)
    if p then u.route=Space.AlignRoute(u,p);u.routeIndex=1;j.phase='toWork' end
   elseif j then
    if move(u)then
     local b=w.buildings[j.buildingId]
     if j.phase=='toWork'and b then
      j.phase='enterWork';u.route={Space.Door(w.spatial.buildings[b.id])};u.routeIndex=1
     elseif j.phase=='enterWork'and b then
      u.inBuildingId=b.id;u.inside=true;u.hidden=true;u.commute=nil
      require('reborn.Work').Setup(w,b)
     else u.commute=nil end
    end
   elseif u.role=='worker'and not u.workplaceId and w.tick%10==1 then
    local nearest,path
    for _,bid in ipairs(C.Keys(w.buildings))do local b=w.buildings[bid]
     if b.state=='complete'and b.enabled and not b.workerId and S.Role(b)==u.type then
      local p=route(w,u,b.entrance,false)
      if p and(not path or #p<#path)then nearest,path=b,p end
     end
    end
    if nearest then
     nearest.workerId=id;u.workplaceId=nearest.id
     require('reborn.Work').Setup(w,nearest)
     u.commute={phase='toWork',buildingId=nearest.id};u.route=Space.AlignRoute(u,path);u.routeIndex=1
    end
   end
  end
 end
end
return S

-- One road surface: stone brick, laid by builders without a material charge.
-- Keep the internal 'stone' identifier for saved routes and KaM connectivity.
local R={}
function R.Normalize(w)
 if w.stoneBrickRoadVersion==1 then return end
 local changed=false;local logistics
 for key,p in pairs(w.roads or{})do if type(p)=='table'and p.roadType~='bridge'then
  if p.roadType~='stone'then p.roadType='stone';changed=true end
  if p.state~='complete'or p.upgrading then
   -- Release promises; the logistics dispatcher returns carried cargo through
   -- its existing retargeting flow. Delivered, unspent stock stays recoverable.
   logistics=logistics or require('sim.Logistics');logistics.RemoveSite(w,'road',key)
   for ware,n in pairs(p.inventory or{})do
    for _=1,n do
     local id=w.nextId;w.nextId=id+1;w.groundCargo=w.groundCargo or{}
     w.groundCargo[id]={id=id,x=p.x,y=p.y,state='ground',carry={ware=ware,quantity=1,instanceId='road-conversion:'..id}}
    end
    p.inventory[ware]=0
   end
   if p.construction then p.construction.required={}end
   p.supplyRequested=nil;p.supplyTaskKey=nil
   if p.upgrading then p.upgrading=nil;changed=true end
  end
 end end
 w.stoneBrickRoadVersion=1
 if changed then require('sim.Navigation').Invalidate(w)end
end
return R

-- A building presentation of successful exchanges. The simulation owns the stock and people.
local Assets=require('scheme1.Assets')
local Library=require('scheme1.Library')
local Navigation=require('scheme1.Navigation')
local Skinned=require('scheme1.SkinnedActors')
local Stations=require('scheme1.CastStations')
local M={}
local rootPath='tripo-cast-v1/service/money-house/'
local kind='htMoneyHouse'
local speed=1.5
local trayScale=Vector3(.48,2/3,1.63)
local custom={shelf=rootPath..'shelf.ani',counter=rootPath..'counter.ani',carry=rootPath..'carry.ani'}
local function debit(s,ware,quantity)
    local function take(record)
        if record and record.visualWare==ware then
            local n=math.min(record.remaining,quantity)
            record.remaining=record.remaining-n;quantity=quantity-n
        end
    end
    take(s.active)
    for _,record in ipairs(s.queue)do if quantity==0 then break end;take(record)end
end
local function releaseShelf(s)
    for _,v in ipairs(s.masked or {})do
        Assets.SetEnabled(v.node,s.view.nearLoaded and v.index<=v.entry.count)
    end
    s.masked=nil
end
local function maskShelf(s,n)
    releaseShelf(s)
    local entry=s.view.stocks[s.active.visualWare]
    if not entry or not s.physical then return end
    s.masked={}
    for i=math.max(1,entry.count-n+1),entry.count do
        local node=entry.nodes[i]
        if node and node.enabled then
            s.masked[#s.masked+1]={entry=entry,index=i,node=node};Assets.SetEnabled(node,false)
        end
    end
end
local function readEvents(s,house,events)
    if s.events~=events or s.cursor>#events then
        s.events=events;s.cursor=#events;s.queue={};return
    end
    for i=s.cursor+1,#events do
        local e=events[i]
        if e.buildingId==house.id and (e.kind=='resourceBought' or e.kind=='resourceSold') then
            local sale=e.kind=='resourceSold'
            s.queue[#s.queue+1]={kind=e.kind,ware=e.ware,count=e.quantity,copper=e.copper,tick=e.tick,
                visualWare=sale and 'wtCopper' or e.ware,remaining=sale and e.copper or e.quantity}
        elseif e.sourceId==house.id and (e.kind=='pickup' or (e.kind=='consume' and e.ware~='wtCopper')) then
            debit(s,e.ware,e.quantity or 1)
        end
    end
    s.cursor=#events
end
local function clear(s)
    releaseShelf(s)
    if s.group then s.group:Remove() end
    s.group=nil;s.actor=nil;s.tray=nil;s.livestock=nil;s.receipt=nil;s.file=nil;s.active=nil;s.phase=nil;s.held=false;s.payload=nil;s.physical=nil
end
function M.Create(scene,buildingView,actualHouse,events,now)
    assert(actualHouse.type==kind and buildingView.container)
    return {scene=scene,view=buildingView,id=actualHouse.id,events=events,cursor=#events,queue={},last=now}
end
-- Goods stay in the hands through a corner. The cashier turns in place between cardinal segments.
local function travelPlan(route,back,startYaw,endYaw)
    local segments,elapsed={},0
    local distance,heading=0,startYaw
    local function append(a,b,yaw0,yaw1,seconds,metres)
        if seconds<=1e-6 then return end
        segments[#segments+1]={a=a,b=b,yaw=yaw0,turn=yaw1-yaw0,start=elapsed,stop=elapsed+seconds,
            walked=distance,length=metres}
        elapsed=elapsed+seconds;distance=distance+metres
    end
    local function turn(a,yaw)
        local delta=(yaw-heading+180)%360-180
        append(a,a,heading,heading+delta,math.abs(delta)/420,0)
        heading=yaw
    end
    for i=1,#route-1 do
        local a=route[back and #route-i+1 or i]
        local b=route[back and #route-i or i+1]
        local dx,dz=b[1]-a[1],b[3]-a[3]
        local metres=math.abs(dx)+math.abs(dz)
        local yaw=dx>.00001 and 90 or dx<-.00001 and -90 or dz<0 and 180 or 0
        turn(a,yaw);append(a,b,yaw,yaw,metres/speed,metres)
    end
    turn(route[back and 1 or #route],endYaw)
    return {segments=segments,duration=elapsed}
end
local function travel(plan,t)
    for i,p in ipairs(plan.segments)do
        if t<=p.stop or i==#plan.segments then
            local k=math.max(0,math.min(1,(t-p.start)/(p.stop-p.start)))
            local a,b=p.a,p.b
            return {a[1]+(b[1]-a[1])*k,a[2],a[3]+(b[3]-a[3])*k},
                p.yaw+p.turn*k*k*(3-2*k),p.walked+p.length*k
        end
    end
end
local function setup(s)
    if s.route then return end
    local station=Stations.Data().buildings[kind].recipes.service
    local shelf=station.slots.input[3]
    -- CargoSocket is 0.40 m in front of the cashier at both authored contacts.
    -- The original shelf ends at X -5.58948. The tray sits on its front 0.245 m,
    -- leaving its near lip free and the cashier inside the measured walk mask.
    s.shelf={shelf.mark[1]+.14,shelf.supportY+.015,shelf.mark[3]}
    s.shelfFeet={s.shelf[1]+.4,station.feet[2],s.shelf[3]}
    s.counterFeet=station.feet
    s.counter={station.feet[1],station.workpiece.supportY+.015,station.feet[3]-.4}
    s.route=assert(Navigation.Route(Library.navigation[kind],s.counterFeet,s.shelfFeet),'cashier aisle is blocked')
    s.outward=travelPlan(s.route,false,180,-90)
    s.returning=travelPlan(s.route,true,-90,180)
    s.duration=1.8+s.outward.duration+1.6+s.returning.duration+1.6+.65
end
local function clip(s,name,t)
    local def=s.actor.definition
    local meta=def.clips[name]
    local resource=custom[name] or meta.file or (def.animationRoot..name..'.ani')
    if s.file~=resource then
        assert(s.actor.controller:PlayExclusive(resource,0,true,0))
        s.actor.controller:SetSpeed(resource,0);s.file=resource
    end
    if name=='shelf' or name=='counter' then t=math.min(t,1.5999)end
    s.actor.controller:SetTime(resource,t)
end
local function displayProp(s,parent,name,scale,offset,turn)
    local prop=assert(Assets.Prop(s.scene,name,parent),name)
    local d=assert(Assets.PropDefinition(name),name)
    local bounds=d.bounds or Stations.Prop(name).bounds
    local v=type(scale)=='table' and Assets.V(scale) or Vector3(scale,scale,scale)
    local rot=Quaternion(turn or 0,Vector3.UP)
    local center=rot*Vector3((bounds.min[1]+bounds.max[1])*.5*v.x,bounds.min[2]*v.y,(bounds.min[3]+bounds.max[3])*.5*v.z)
    prop.scale=v;prop.rotation=rot;prop.position=offset-center
    return prop
end
local function showDelivery(s,remaining)
    local event=s.active
    if s.payload then s.payload:Remove()end
    if s.livestock then s.livestock:Remove();s.livestock=nil end
    s.payload=s.tray:CreateChild('ExchangeLot',LOCAL)
    s.physical=remaining>0
    if remaining==0 then
        -- A real carrier or another transaction already released this lot.
        displayProp(s,s.payload,'rolledMap',1,Vector3(0,.015,0));return
    end
    if event.kind=='resourceSold' then
        -- Sale stock may have been consumed elsewhere. Only the copper proceeds are here.
        displayProp(s,s.payload,'sack',.59,Vector3(-.025,.015,0))
        for n=1,math.min(4,event.copper,remaining)do
            displayProp(s,s.payload,'copper',1,Vector3(.112,.015+(n-1)*.003,0))
        end
    elseif event.ware=='wtHorse' or event.ware=='wtPig' then
        -- Keep the live import at floor level inside the entrance; only its release paper goes on the tray.
        displayProp(s,s.payload,'rolledMap',1,Vector3(0,.015,0))
        s.livestock=displayProp(s,s.group,event.ware=='wtHorse' and 'horse' or 'pig',1,Vector3(-1.6,.085,2.60),0)
    else
        local visual=Stations.Data().cargoVisuals[event.ware]
        local name=visual and visual.prop or Assets.WareName(event.ware)
        local def=assert(Assets.PropDefinition(name),name)
        local bounds=def.bounds or Stations.Prop(name).bounds
        local turn=bounds.max[3]-bounds.min[3]>(bounds.max[1]-bounds.min[1])*1.5 and 90 or 0
        displayProp(s,s.payload,name,visual and visual.scale or def.stockScale or 1,Vector3(0,.015,0),turn)
    end
end
local function mount(s)
    s.group=s.view.container:CreateChild('MoneyHouseExchange',LOCAL)
    s.actor=assert(Skinned.Create(s.scene,'utMoneyChanger',kind))
    s.actor.node:SetParent(s.group);s.actor.node.name='ExchangeClerk'
    s.tray=s.group:CreateChild('ExchangeGoods',LOCAL)
    local board=assert(Assets.Prop(s.scene,'tripoPlank',s.tray))
    board.scale=trayScale
    s.receipt=assert(Assets.Prop(s.scene,'coinStack',s.group))
    s.receipt.position=Vector3(s.counter[1]+.06,s.counter[2]-.015,s.counter[3]+.028)
end
local function park(s,target,yaw)
    s.tray.position=Assets.V(target);s.tray.rotation=Quaternion(yaw,Vector3.UP)
end
local function draw(s,t,house)
    if not s.group then mount(s)end
    local e=s.active
    e.remaining=math.min(e.remaining,(house.inventory or {})[e.visualWare] or 0)
    local remain=e.kind=='resourceSold' and math.min(e.remaining,4)or math.min(e.remaining,1)
    if s.shownQuantity~=remain or not s.payload then showDelivery(s,remain);s.shownQuantity=remain end
    local work=1.8;local pick=work+s.outward.duration;local lift=pick+1.6;local give=lift+s.returning.duration
    local position,yaw,name,time,phase=s.counterFeet,180,'count_coins',t,'exchange'
    local onShelf=true;local held=false
    if t>=give then
        local age=t-give
        phase=age<.8 and 'offer' or 'handover'
        name='counter';time=math.max(0,1.6-age);held=age<.8;onShelf=false
    elseif t>=lift then
        local d
        position,yaw,d=travel(s.returning,t-lift);name='carry';time=(d/.94)%1
        phase='carry';held=true;onShelf=false
    elseif t>=pick then
        local age=t-pick
        phase='retrieve';name='shelf';time=age;position=s.shelfFeet;yaw=-90;held=age>=.8
    elseif t>=work then
        local d
        position,yaw,d=travel(s.outward,t-work);name='walk';time=(d/.94)%s.actor.definition.clips.walk.duration
        phase='toShelf'
    end
    s.phase=phase;s.held=held
    s.actor.node.position=Assets.V(position);s.actor.node.rotation=Quaternion(yaw,Vector3.UP)
    clip(s,name,time)
    Assets.SetCompositeEnabled(s.tray,phase~='exchange')
    Assets.SetCompositeEnabled(s.receipt,phase=='exchange')
    maskShelf(s,phase=='exchange' and 0 or (s.active.kind=='resourceSold' and s.active.remaining or 1))
    if s.livestock then Assets.SetCompositeEnabled(s.livestock,phase~='exchange')end
    if not held then park(s,onShelf and s.shelf or s.counter,onShelf and -90 or 180)end
end
function M.Update(s,house,events,now,visible)
    if not house or house.id~=s.id or house.state~='complete' or house.enabled==false or now<s.last then
        clear(s);s.queue={};s.cursor=#events;s.events=events;s.last=now;return
    end
    readEvents(s,house,events);s.last=now
    if not s.active and #s.queue==0 then return end
    setup(s)
    local start=now
    if s.active then start=s.started end
    while not s.active or now-start>=s.duration do
        if s.active then clear(s);start=start+s.duration end
        if #s.queue==0 then return end
        s.active=table.remove(s.queue,1);s.started=start
    end
    if not visible then
        releaseShelf(s);if s.group then Assets.SetCompositeEnabled(s.group,false)end
        s.visible=false;return
    end
    if s.group and s.visible==false then Assets.SetCompositeEnabled(s.group,true)end
    s.visible=true;draw(s,now-start,house)
end
function M.Attach(s)
    if not s.visible or not s.held or not s.actor then return end
    local frame=assert(s.actor.model.skeleton:GetBone('CargoSocket')):GetFinalWorldTransform()
    local q=s.actor.definition.sockets.CargoSocket.nativeCorrectionXYZW
    s.tray.worldPosition=frame:Translation()
    s.tray.worldRotation=frame:Rotation()*Quaternion(q[4],q[1],q[2],q[3])
end
function M.Dispose(s)
    clear(s);s.queue={};s.events=nil
end
return M

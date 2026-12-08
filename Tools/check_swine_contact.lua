-- Isolated original Pens, real prefabs/SDK; no authority world or GPU created.
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
assert(loadfile('Tools/spatial_math.lua'))()
assert(os.execute('mkdir -p .local-fixtures/swine-contact-tests'))
local function read(p)local f=assert(io.open(p,'rb'));local s=f:read('a');f:close();return s end
local SDK=assert(loadfile('Tools/production_object_recording.lua'))();SDK.Configure(cjson.decode(read('.local-fixtures/production-object-data.json')))
for _,name in ipairs({'swine_navigation_data','swine_navigation','swine_contact'})do package.preload['Tools.'..name]=assert(loadfile('Tools/'..name..'.lua'))end
local Contact=require('Tools.swine_worker_contact');local Nav=Contact.Navigation
local Pens=require('sim.economy.Pens');local Pen=require('scheme1.PenAnimals');local Codec=require('platform.Codec')
local log=assert(io.open('.local-fixtures/swine-contact-tests/trajectory.jsonl','wb'));local reports={};local poseLog=assert(io.open('.local-fixtures/swine-contact-tests/contact-poses.jsonl','wb'))
for age=0,3 do
 local b={type='htSwine'};Pens.Tick(b);for i=1,5 do b.beasts[i].age=age end
 local actors={fixtureActor={id=1,mode='work',timer=0}};local cargo={fixtureCargo={ware='wtCorn',amount=3}}
 local scene=SDK.CreateNode('CombinedContact'..age);local view={definition=require('scheme1.World').Definition(b),container=scene:CreateChild('Container'),detail=scene:CreateChild('Detail'),nearLoaded=true,animals={},distantAnimals={}}
 local frames,owners,loops,held,delayed,moved=0,0,0,0,0,0;local sourceBefore=Codec.Encode({b=b,actors=actors,cargo=cargo},7)
 for tick=1,1000 do
  if tick>=35 and(tick-35)%65==0 then Pens.CommitCorn(b,1)end
  if tick>1 then Pens.Tick(b)end
  for f=0,2 do
   local time=tick*.1+f/30;local far=math.floor(tick/25)%2==1;local before=Codec.Encode({b=b,actors=actors,cargo=cargo},7)
   SDK.WithSDK(function()Pen.Update(view,scene,b,time,far,false);Contact.Apply(view,b,time,far)end)
   assert(before==Codec.Encode({b=b,actors=actors,cargo=cargo},7),'Display changed original b/actors/cargo')
   local c=view.safeSwineContact;local o=c.owner;local owner=o and o.i
   if o then owners=owners+1;if o.stage=='loop'then loops=loops+1 end;if o.stage~='route'then
    held=held+1;assert(Nav.State(view,o.i).contactHold,'Station owner not held');assert(Nav.State(view,o.i).at==Nav.Data.seed,'Held owner left seed')
    for i=1,5 do if i~=o.i then local n=Nav.State(view,i);assert(n.at~=Nav.Data.seed and n.next~=Nav.Data.seed,'Nonowner competed for station seed')end end
   end end
   local audit=Contact.Snapshot(view);assert(audit.events==audit.completed+audit.pendingEvents+audit.activeEvents+audit.cancelledEvents+audit.unverifiedEvents,'Source eat event accounting lost a window')
   if o and o.pose then poseLog:write(cjson.encode({age=age,time=time,stage=o.stage,pose=o.pose,farX=o.farX}),'\n')end
   local seen={};for _,i in ipairs(c.queue)do assert(not seen[i],'More than one pending per pig');seen[i]=true end
   for i=1,5 do
    local n=assert(Nav.State(view,i));moved=moved+(n.moved or 0)
    assert((far and view.distantAnimals[i].enabled~=false)or(not far and view.animals[i].root.enabled~=false),'Source live pig hidden by contact')
    assert(math.abs(view.animals[i].root.scale.x-(.93+.085*age))<1e-7,'Original size changed')
   end
   if tick%5==0 then
    local r={age=age,time=time,far=far,contact=Contact.Snapshot(view),pigs={}}
    for i=1,5 do local n=Nav.State(view,i);local root=view.animals[i].root;local low=view.distantAnimals[i]
     r.pigs[#r.pigs+1]={i=i,x=root.position.x,y=root.position.y,z=root.position.z,navX=n.x,navZ=n.z,navYaw=n.yaw,owner=owner==i,contactPose=owner==i and o.pose or nil,farX=low.position.x,farY=low.position.y,farZ=low.position.z}
    end
    log:write(cjson.encode(r),'\n')
   end
   frames=frames+1
  end
 end

 assert(view.safeSwineContact.events>0 and view.safeSwineContact.completed>0,'Source eat events were never shown/completed')
 assert(loops>0 and held>0 and moved>5,'No real navigation/contact loop')
 local time=1000*.1+2/30;local before=Codec.Encode({b=b,actors=actors,cargo=cargo},7);local frozen=Codec.Encode(Contact.Snapshot(view),1)
 SDK.WithSDK(function()for k=1,5 do Pen.Update(view,scene,b,time,false,true);Contact.Apply(view,b,time,false)end end)
 assert(frozen==Codec.Encode(Contact.Snapshot(view),1),'Paused contact progressed')
 assert(before==Codec.Encode({b=b,actors=actors,cargo=cargo},7))
 -- Adversarial source slot removal cancels before any contact transform and
 -- never re-enables what original Pen.Update hid.
 local o=view.safeSwineContact.owner
 if o then local i=o.i;b.beasts[i].removed=true;before=Codec.Encode({b=b,actors=actors,cargo=cargo},7)
  SDK.WithSDK(function()Pen.Update(view,scene,b,time+.01,false,false);Contact.Apply(view,b,time+.01,false)end)
  assert(not(view.safeSwineContact.owner and view.safeSwineContact.owner.i==i));assert(not view.safeSwineContact.pending[i]);assert(view.animals[i].root.enabled==false);assert(before==Codec.Encode({b=b,actors=actors,cargo=cargo},7))
 end
 reports[#reports+1]={age=age,sourcePensTicks=1000,projectionFrames=frames,sourceFixtureExactEveryFrame=true,allFiveRetainedAtOriginalScale=true,nearFarSwitches=40,navDistance=moved,ownerFrames=owners,loopFrames=loops,heldFrames=held,state=Contact.Snapshot(view),pauseExact=true,removalCancellationChecked=o~=nil}
 print('COMBINED_AGE_PASS',age,frames,loops,view.safeSwineContact.completed)
end
-- Continuous old-save size remains original, with no unverified feeding morph.
local fractional={type='htSwine'};Pens.Tick(fractional);for i=1,5 do fractional.beasts[i].age=.5 end;Pens.CommitCorn(fractional,1)
local sc=SDK.CreateNode('FractionalOldSave');local v={definition=require('scheme1.World').Definition(fractional),container=sc:CreateChild('Container'),detail=sc:CreateChild('Detail'),nearLoaded=true,animals={},distantAnimals={}}
for tick=1,1000 do
 if tick>1 then Pens.Tick(fractional)end
 local before=Codec.Encode(fractional,7)
 SDK.WithSDK(function()Pen.Update(v,sc,fractional,tick*.1,false,false);Contact.Apply(v,fractional,tick*.1,false)end)
 assert(before==Codec.Encode(fractional,7));for i=1,5 do assert(math.abs(v.animals[i].root.scale.x-(.93+.085*.5))<1e-7)end
end
local fallback=Contact.Snapshot(v);assert(fallback.unverifiedEvents>0 and fallback.completed==0 and fallback.fractionalAgeFallbacks>0,'Fractional fallback did not release unsupported feeding')
log:close();poseLog:close()
local report={schema='swine-combined-display-source-test-1',passed=true,ages=reports,sourceModule='unmodified sim.economy.Pens/PenAnimals',fractionalAgeFallback=fallback,sourceEatEventAccountingEveryFrame=true,authorityScope='Isolated original source Pens building fixture plus explicitly immutable actor/cargo sentinels; this is not a full live NativeSession world proof.',originalFrozenModulesChanged=false,AssetsModified=false,UnityOrGPUUsed=false,stagingOnly=false}
local f=assert(io.open('.local-fixtures/swine-contact-tests/runtime-test.json','wb'));f:write(cjson.encode(report));f:close();print(cjson.encode(report))

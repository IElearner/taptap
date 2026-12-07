-- Visible-view streaming only. The simulator never waits for a mesh request.
-- Keep a complete, authored fallback on screen until the requested pose arrives.
local M={}
function M.New()
 return {queue={},pending={},verified={},frame=0,started=0,completed=0,active=0}
end
function M.Request(s,kind,path,priority)
 if not path then return nil end
 local key=kind..':'..path
 local item=s.pending[key]
 if item and item.ready then
  local ready=true
  for _,texture in ipairs(item.textures or{})do if not M.Request(s,'Texture2D',texture,priority)then ready=false end end
  if ready then item.claimed=true;s.pending[key]=nil;return item.ready end
  item.requested=s.frame;return nil
 end
 local resource=s.verified[key]and cache:GetExistingResource(kind,path)
 if resource then return resource end
 if not item then
  item={key=key,kind=kind,path=path,priority=priority or 0,requested=s.frame}
  s.pending[key]=item;s.queue[#s.queue+1]=item
 else item.requested=s.frame;item.priority=math.min(item.priority,priority or 0)end
 return nil
end
local function materialTextures(path)
 local textures={};local f=cache:GetFile(path)
 if f then
  local xml=f:ReadString();f:Close()
  for name in xml:gmatch('<texture[^>]-name="([^"]+)"')do textures[#textures+1]=name end
 end
 return textures
end
function M.Pump(s,moving)
 s.frame=s.frame+1
 local queue={}
 for _,item in ipairs(s.queue)do
  if not item.claimed and s.pending[item.key]==item then
   if (not item.started or item.ready)and s.frame-item.requested>30 then
    s.pending[item.key]=nil;item.ready=nil
   else queue[#queue+1]=item end
  end
 end
 table.sort(queue,function(a,b)
  if a.priority~=b.priority then return a.priority<b.priority end
  return a.requested<b.requested
 end)
 local budget=moving and 0 or 2
 for _,item in ipairs(queue)do
  if not item.ready and not item.started and budget>0 and s.active<4 and cache:GetNumBackgroundLoadResources()<4 then
   item.started=true;s.started=s.started+1;budget=budget-1
   if item.kind=='Material'then
    -- Material descriptions are already downloaded. Resolve their engine
    -- defaults on the main thread, then await the actual texture downloads.
    local ready=cache:GetResource(item.kind,item.path,false)
    if ready then
     item.ready=ready;item.textures=materialTextures(item.path);s.verified[item.key]=true;s.completed=s.completed+1
    else s.pending[item.key]=nil;item.failed=true end
   else
    -- Unlike a background placeholder, this callback guarantees the real DWP
    -- resource is ready. Never recover a delayed model with a blocking load.
    s.active=s.active+1
    cache:GetResourceAsync(item.kind,item.path,function(ready)
     s.active=math.max(0,s.active-1)
     if ready then item.ready=ready;s.verified[item.key]=true;s.completed=s.completed+1
     else s.pending[item.key]=nil;item.failed=true end
    end)
   end
  end
 end
 -- Request callbacks can append texture dependencies while callers claim a
 -- material. Keep the original queue until the next frame so none are lost.
 local pending=false
 for _,item in ipairs(s.queue)do
  if not item.failed and not item.claimed and s.pending[item.key]==item then pending=true end
 end
 s.queue={}
 for _,item in ipairs(queue)do if not item.failed and not item.claimed then s.queue[#s.queue+1]=item end end
 return pending
end
-- Prepare the first town image while it is already rendering behind a cover.
-- This warms GPU uploads/pipelines as well as the asynchronous resource cache;
-- simulation time does not accumulate while the initial view is being prepared.
function M.BeginEntry(s)
 local A=require('scheme1.Assets')
 local Skin=require('scheme1.SkinnedActors')
 local UI=require('urhox-libs/UI')
 local rows,seen={},{}
 local function add(kind,path,transient)
  if path and not seen[kind..':'..path]then
   seen[kind..':'..path]=true;rows[#rows+1]={kind=kind,path=path,transient=transient}
  end
 end
 for _,appearance in pairs(s.appearances)do
  local d=appearance.definition
  if d then
   for _,carry in ipairs({false,'wtTimber'})do
    local first,frames=Skin.LodPose(d,{mode='walk',carry=carry or nil},0)
    if first then
     add('Model',first.model)
     if d.role=='utSerf'then for _,frame in ipairs(frames)do add('Model',frame.model)end end
    end
   end
  end
 end
 for _,view in pairs(s.buildings)do
  local pending=view.pendingExterior
  if pending then
   add('Model',pending.profile.model,true)
   for _,path in ipairs(pending.profile.materials)do add('Material',path,true)end
   for _,path in pairs(pending.profile.doorModels or{})do add('Model',path,true)end
  end
 end
 for ware in pairs(require('scheme1.CastStations').Data().wares)do
  if ware~='wtPig'and ware~='wtHorse'then
   local d=A.PropDefinition(A.WareName(ware))
   if d then
    add('Model',d.model)
    for _,path in ipairs(d.materials or{d.material})do add('Material',path)end
   end
  end
 end
 -- Served dishes are not warehouse wares. Warm their small shared resources
 -- before simulation starts so the first meal never blocks on a new plate.
 local equipment=require('scheme1.Library').equipment
 local dining=equipment.states and equipment.states.dining
 if dining then
  for _,key in ipairs({'plate','breadMeal','fishMeal','meal','cup','wineCup','spoon'})do
   local d=dining[key]and A.PropDefinition(dining[key])
   if d then
    add('XMLFile',d.prefab)
    add('Model',d.model)
    for _,path in ipairs(d.materials or{d.material})do add('Material',path)end
   end
  end
  -- Small shared remainder meshes keep one drawable per plate at every stage.
  for _,ref in ipairs(require('scheme1.DiningPortions').Resources())do add(ref[1],ref[2])end
 end
 local label=UI.Label{text='正在准备村镇…',fontSize=18,fontColor={224,207,160}}
 local cover=UI.Panel{position='absolute',left=0,top=0,width='100%',height='100%',
  backgroundColor={29,31,25,255},justifyContent='center',alignItems='center',children={label}}
 s.hud.root:AddChild(cover)
 s.entryPreparation={rows=rows,cover=cover,label=label,stable=0,frames=0}
 if cache.ObserveDownloads then
  local entry=s.entryPreparation
  entry.observer=cache:ObserveDownloads(function(completed,total)
   entry.downloadsPending=math.max(0,total-completed)
  end)
 end
end
function M.EntryTick(s)
 local entry=s.entryPreparation
 if not entry then return end
 entry.frames=entry.frames+1
 local ready=0
 for _,row in ipairs(entry.rows)do
  row.resource=row.resource or M.Request(s.viewResources,row.kind,row.path,-3)
  if row.resource then ready=ready+1 end
 end
 if ready~=entry.shownProgress then entry.label:SetText('正在准备村镇… '..ready..'/'..#entry.rows);entry.shownProgress=ready end
 -- Individual exteriors are already complete. Their optional CPU batching
 -- continues within its frame budget after entry instead of prolonging loading.
 local settled=ready==#entry.rows and not s.viewLoading and not s.detailPending and(entry.downloadsPending or 0)==0
 entry.stable=settled and entry.stable+1 or 0
 if entry.stable>=4 then
  if entry.observer then cache:StopObservingDownloads(entry.observer);entry.observer=nil end
  entry.cover:Remove();entry.cover=nil;entry.label=nil
  -- Retain the small shared carry/walk fallbacks for later state changes.
  s.entryWarmRefs={}
  for _,row in ipairs(entry.rows)do if not row.transient then s.entryWarmRefs[#s.entryWarmRefs+1]=row end end
  s.entryPreparation=nil
  s.entryPrepared={frames=entry.frames,resources=ready,batchingInBackground=s.exteriorPending or false}
  s.accumulator=0
 end
end
function M.Close(s)
 local entry=s and s.entryPreparation
 if entry and entry.observer then cache:StopObservingDownloads(entry.observer);entry.observer=nil end
end
return M

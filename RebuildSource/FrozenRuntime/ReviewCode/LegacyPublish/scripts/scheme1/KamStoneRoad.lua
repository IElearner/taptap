-- Each completed logical cell displays one measured KaM coverage frame. The
-- colour phase follows the world grid independently of the selected rotation.
local Tiles=require('art.KamRoadTiles')
local Rules=require('data.ConstructionRules')
local Clip=require('scheme1.ParcelClip')
local Terrain=require('sim.Terrain')
local M={chunkSize=12}
local directions={{0,-1,1},{1,0,2},{0,1,4},{-1,0,8}}
local corners={{0,0},{0,1},{1,0},{1,0},{0,1},{1,1}}
local function complete(r)
 return r==true or r=='complete' or type(r)=='table' and r.state=='complete'
end
local function passable(w,key,r)
 return complete(r) and (not w.terrain or w.terrain[key]~='water' or type(r)=='table' and r.roadType=='bridge')
end
function M.Mask(w,x,y)
 local mask=0
 for _,d in ipairs(directions)do
  local key=(x+d[1])..','..(y+d[2])
  if passable(w,key,w.roads[key]) then mask=mask+d[3]end
 end
 return mask
end
function M.Frame(w,x,y)
 local mask=M.Mask(w,x,y)
 local base,turn=Tiles.Get(mask)
 return mask,base,turn,mask*16+(y-1)%4*4+(x-1)%4
end
function M.Create(scene,cell)
 return {scene=scene,cell=cell,chunks={},tiles={},specials={},dirty={},builds=0}
end
local function chunkId(x,y)
 return math.floor((x-1)/M.chunkSize)..','..math.floor((y-1)/M.chunkSize)
end
local function setTile(s,key,x,y,frame,fraction)
 local old=s.tiles[key]
 if old and old.frame==frame and old.fraction==fraction or not old and not frame then return end
 local id=chunkId(x,y)
 local chunk=s.chunks[id] or {tiles={}}
 s.chunks[id]=chunk;s.dirty[id]=true
 local entry=frame and {x=x,y=y,frame=frame,fraction=fraction} or nil
 s.tiles[key]=entry;chunk.tiles[key]=entry
end
local function laying(r)
 if r.fieldKind or r.roadType=='bridge' then return end
 if r.pavingStarted or r.materialConsumed then
  return math.max(1/Rules.roadLayTicks,math.min(1,((r.workTicks or 0)-Rules.roadDigTicks)/Rules.roadLayTicks))
 end
 if r.stoneReceived and (r.buildPhase or 0)>=5 then
  return math.min(1,((r.buildPhase-5)*11+(r.elapsed or 0)+1)/33)
 end
end
local function draw(s)
 if not next(s.dirty)then return end
 s.material=s.material or assert(cache:GetResource('Material','scheme1/environment/kam-road/StoneSurface.xml'))
 local up=Vector3(0,1,0);local white=Color(1,1,1,1)
 for id in pairs(s.dirty)do
  local chunk=s.chunks[id]
  if next(chunk.tiles)then
   if not chunk.node then
    chunk.node=s.scene:CreateChild('StoneRoads_'..id,LOCAL)
    chunk.geometry=chunk.node:CreateComponent('CustomGeometry')
   end
   local g=chunk.geometry;g:Clear();g:SetNumGeometries(1);g:BeginGeometry(0,TRIANGLE_LIST);local emitted=false
   for key,p in pairs(chunk.tiles)do
    local col,row=p.frame%16,math.floor(p.frame/16)
    for _,r in ipairs(Clip.Pieces(s.clip,key))do
     local zEnd=math.min(p.fraction,r[4])
     if r[2]<zEnd then
      for _,q in ipairs(corners)do
       local u=q[1]==0 and r[1] or r[3]
       local v=q[2]==0 and r[2] or zEnd
       emitted=true;g:DefineVertex(Vector3((p.x-.5+u)*s.cell,.042+(s.world.heightMap and Terrain.Sample(s.world,p.x+u,p.y+v)or 0),(p.y-.5+v)*s.cell))
       g:DefineNormal(up);g:DefineColor(white)
       g:DefineTexCoord(Vector2((col*64+16+u*32)/1024,(row*64+16+v*32)/1024))
      end
     end
    end
   end
   g:Commit();g.enabled=emitted
   -- A parcel can clip every tile in a road chunk. Empty commits have no
   -- geometry slot zero, so assigning its material is an invalid engine call.
   if emitted then g.material=s.material end
   s.builds=s.builds+1
  else
   if chunk.node then chunk.node:Remove()end
   s.chunks[id]=nil
  end
  s.dirty[id]=nil
 end
end
function M.Update(s,w,clip,changed)
 s.clip=clip;s.world=w
 if s.heightRevision~=w.heightRevision then
  for id in pairs(s.chunks)do s.dirty[id]=true end
  s.heightRevision=w.heightRevision
 end
 for key in pairs(changed or {})do
  local p=s.tiles[key]
  if p then s.dirty[chunkId(p.x,p.y)]=true end
 end
 local revision=w.roadRevision or w.navigationRevision
 if revision==nil or s.revision~=revision or s.source~=w.roads then
  local specials={}
  for key,r in pairs(w.roads)do
   local x,y=key:match('^(%d+),(%d+)$');x,y=tonumber(x),tonumber(y)
   if x and y then
    if passable(w,key,r) and not(type(r)=='table' and r.roadType=='bridge')then
     local _,_,_,frame=M.Frame(w,x,y);setTile(s,key,x,y,frame,1)
    elseif type(r)=='table' then specials[key]=true end
   end
  end
  for key,p in pairs(s.tiles)do
   if not w.roads[key] or specials[key] then setTile(s,key,p.x,p.y,nil,nil)end
  end
  s.specials=specials;s.source=w.roads;s.revision=revision
 end
 for key in pairs(s.specials)do
  local r=w.roads[key]
  if type(r)=='table' and (not w.terrain or w.terrain[key]~='water')then
   local fraction=laying(r);local _,_,_,frame=M.Frame(w,r.x,r.y)
   setTile(s,key,r.x,r.y,fraction and frame or nil,fraction)
  end
 end
 draw(s)
end
return M

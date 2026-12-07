-- Cosmetic cards, rooted on the same terrain triangles as the walkers. Keep
-- only a small ring at close zoom; a chunk shares one material and drawable.
local W=require('scheme1.World')
local Terrain=require('sim.Terrain')
local Tiles=require('art.KamRoadTiles')
local Clip=require('scheme1.ParcelClip')
local Heights=require('scheme1.HeightView')
local M={}
local size=6
local ring={{0,0},{-1,0},{1,0},{0,-1},{0,1},{-1,-1},{1,1},{-1,1},{1,-1}}
local quad={{-1,0},{-1,1},{1,0},{1,0},{-1,1},{1,1}}

local function randomFor(x,y)
 local seed=((x*19349663)~(y*73856093))%2147483646+1
 return function()seed=seed*48271%2147483647;return seed/2147483647 end
end

-- Return each exposed side in the same canonical orientation as the paving.
-- Corners use its quarter circles; open ends also have a closing grass verge.
local contourPaths={}
local function pathsFor(mask)
 if contourPaths[mask] then return contourPaths[mask] end
 local paths={}
 local family,turn=Tiles.Get(mask)
 local function add(length,sample,rotation)
  paths[#paths+1]={length=length*W.cell,sample=sample,turn=rotation or turn}
 end
 local function side(offset,normal)
  add(1,function(t)
   return offset+.025*math.sin(t*2*math.pi)*math.sin(t*math.pi)^2,t,normal,0
  end)
 end
 local function arc(cx,cy,r,sx,sy,outer)
  add(r*math.pi*.5,function(t)
   local a=t*math.pi*.5;local dx,dy=sx*math.cos(a),sy*math.sin(a)
   return cx+r*dx,cy+r*dy,dx*outer,dy*outer
  end)
 end
 if family==248 then side(.078,-1);side(.922,1)
 elseif family==250 then arc(1,1,.923,-1,-1,1);arc(.9,.9,.116,1,1,1)
 elseif family==252 then side(.078,-1);arc(.9,.1,.116,1,-1,1);arc(.9,.9,.116,1,1,1)
 else
  arc(.1,.1,.116,-1,-1,1);arc(.9,.1,.116,1,-1,1)
  arc(.1,.9,.116,-1,1,1);arc(.9,.9,.116,1,1,1)
 end
 if mask==0 or mask==4 then add(.84,function(t)return .08+.84*t,.018,0,-1 end,0)end
 if mask==0 or mask==1 then add(.84,function(t)return .08+.84*t,.982,0,1 end,0)end
 if mask==2 then add(.84,function(t)return .018,.08+.84*t,-1,0 end,0)end
 if mask==8 then add(.84,function(t)return .982,.08+.84*t,1,0 end,0)end
 contourPaths[mask]=paths
 return paths
end

local function edgeFrame(path,t)
 local u,v,nx,nz=path.sample(t)
 if path.turn==1 then return 1-v,u,-nz,nx
 elseif path.turn==2 then return 1-u,1-v,-nx,-nz
 elseif path.turn==3 then return v,1-u,nz,-nx end
 return u,v,nx,nz
end

local function nearParcel(pieces,u,v)
 for _,r in ipairs(pieces) do
  if u>=r[1]+.016 and v>=r[2]+.016 and u<=r[3]-.016 and v<=r[4]-.016 then return false end
 end
 return true
end

local function meadowStand(g,w,x,y,u,v,rng)
 local wx,wz=(x-.5+u)*W.cell,(y-.5+v)*W.cell
 local ground=Terrain.Sample(w,x+u,y+v)
 local scale=.58+rng()*.82
 local width,height=(.27+rng()*.26)*scale,(.20+rng()*.19)*scale
 local flowering=rng()<.035
 local card=flowering and (13+math.floor(rng()*3)) or math.floor(rng()*13)
 local angle=rng()*math.pi
 local shade=.73+rng()*.28
 local colour=Color(shade,shade,shade,1)
 local up=Vector3(0,1,0)
 for _=1,2 do
  local dx,dz=math.cos(angle)*width*.5,math.sin(angle)*width*.5
  local col,row=card%4,math.floor(card/4)
  for _,q in ipairs(quad)do
   -- The painted roots end at V=.90, embedded by one centimetre. The
   -- transparent padding below that point is inside the ground.
   g:DefineVertex(Vector3(wx+q[1]*dx,ground-.01+(q[2]-.10)*height,wz+q[1]*dz))
   g:DefineNormal(up);g:DefineColor(colour)
   g:DefineTexCoord(Vector2((col+.5+q[1]*.492)/8,(row+.992-q[2]*.984)/4))
  end
  angle=angle+1.26
  card=(card+5)%13
 end
end

-- Painted strata grow out of successively offset roots. The upper edge bends
-- away from the middle of each sheet. Adjacent sheets lean across one another,
-- retain volume from oblique views and share the wild-grass atlas and draw call.
local up=Vector3(0,1,0)
local ribbonFaces={1,4,2,2,4,5,2,5,3,3,5,6}
---@return integer
local function grassRibbon(g,w,x,y,path,start,span,pieces,fraction,rng,outer)
 local panel=math.floor(rng()*4)
 local reverse=rng()<.5
 local wave=rng()*math.pi*2
 local wander=.035+rng()*.042
 local rootOffset=outer and .13+rng()*.155 or -.035+rng()*.058
 local lean=outer and -(.086+rng()*.068) or .094+rng()*.13
 local scale=(outer and .50+rng()*.22 or .88+rng()*.23)
 local tint=.99+rng()*.08
 local color=Color(tint*.99,tint,tint*.96,1)
 local columns=math.max(2,math.ceil(span/.30))
 local previous={}
 local drawn=0
 for i=0,columns do
  local f=i/columns
  local distance=start+span*f
  local u,v,nx,nz=edgeFrame(path,math.max(0,math.min(1,distance/path.length)))
  local shift=(rootOffset+wander*math.sin(3.6*f+wave))/W.cell
  u=u+nx*shift;v=v+nz*shift
  local allowed=distance>=-.001 and distance<=path.length+.001
    and u>=-.012 and u<=1.012 and v>=-.012 and v<=fraction+.012
    and not nearParcel(pieces,math.max(.018,math.min(.982,u)),math.max(.018,math.min(.982,v)))
  if allowed then
   local wx,wz=(x-.5+u)*W.cell,(y-.5+v)*W.cell
   local growth=.5+.27*math.sin(wx*1.8+wz*.56)+.23*math.sin(wz*2.17-wx*.73+1.4)
   local height=(.38+.25*growth)*scale*(.95+.09*math.sin(4.7*f+wave))
   local ground=Terrain.Sample(w,x+u,y+v)-.014
   local across=(reverse and 1-f or f)
   local tx=(519+498*across)/1024
   local column={}
   for j=0,2 do
    local h=j*.5
    local sweep=lean*h*(.42+.75*h)
    column[j+1]={Vector3(wx+nx*sweep,ground+height*(h-.11),wz+nz*sweep),
                 Vector2(tx,(panel*128+121-h*114)/512)}
   end
   if #previous>0 then
    local rows={previous[1],previous[2],previous[3],column[1],column[2],column[3]}
    for _,j in ipairs(ribbonFaces)do
     local vert=rows[j]
     -- The lowest row is buried; fade its emerging roots into the turf.
     -- Keep the upper blades opaque, without a solid dark ribbon at ground.
     local opacity=(j==1 or j==4)and .08 or 1
     g:DefineVertex(vert[1]);g:DefineNormal(up)
     g:DefineColor(Color(color.r,color.g,color.b,opacity));g:DefineTexCoord(vert[2])
    end
    drawn=drawn+1
   end
   previous=column
  else previous={} end
 end
 return drawn
end

local function roadside(g,w,x,y,mask,pieces,fraction,rng)
 local ribbons,panels=0,0
 for _,path in ipairs(pathsFor(mask))do
  local start=0.0
  while start<path.length-.10 do
   ---@type number
   local span=math.min(.88+rng()*.57,path.length-start)
   local quads=grassRibbon(g,w,x,y,path,start,span,pieces,fraction,rng,false)
   if quads>0 then ribbons=ribbons+1;panels=panels+quads end
   if rng()<.62 then
    local offset=.04+rng()*.18
    ---@type number
    local width=math.min(span*(.55+rng()*.31),path.length-start-offset)
    if width>.22 then
     quads=grassRibbon(g,w,x,y,path,start+offset,width,pieces,fraction,rng,true)
     if quads>0 then ribbons=ribbons+1;panels=panels+quads end
    end
   end
   if start+span>=path.length-.01 then break end
   local gap=rng()<.19 and .09+rng()*.30 or -.12+rng()*.15
   start=start+span+gap
  end
 end
 return ribbons,panels
end

local function rebuild(e,c,revision)
 local w=e.world;local cells={};local sig={}
 for y=math.max(1,c.y*size+1),math.min(w.height,(c.y+1)*size)do
  for x=math.max(1,c.x*size+1),math.min(w.width,(c.x+1)*size)do
   local key=x..','..y;local tile=e.stoneRoads.tiles[key]
   -- Reservations and in-progress fields suppress open meadow tufts. Road
   -- tufts appear only where the shared road mesh has actually been laid.
   local road=w.roads[key];local mask=tile and math.floor(tile.frame/16)
   local fraction=tile and tile.fraction or 0
   local spatialKey=x..':'..y
   local grade=Heights.MeadowGrade(e,x,y)
   local available=grade>(e.atmosphereStyle and .10 or .55) and (not w.explored or w.explored[key])
    and not e.meadowOccupied[spatialKey] and not w.fields[key] and (not road or tile~=nil)
   if available then
    local amount
    if e.atmosphereStyle and not mask then
     amount=require('scheme1.Atmosphere').MeadowCount(e,x,y,randomFor(x,y),grade)
     -- Authored volumetric clumps now supply the tall layer. Retain the low
     -- painted undergrowth and the existing continuous roadside grass edge.
     if e.riverMeadowV2 then amount=math.floor(amount*.65)end
    end
    cells[#cells+1]={x,y,key,mask,fraction,amount}
    sig[#sig+1]=key..'/'..tostring(mask)..'/'..math.floor(fraction*8)..'/'..tostring(amount)
   end
  end
 end
 c.revision=revision
 local signature=table.concat(sig,';')..':'..(w.heightRevision or 0)..':'..e.parcelClip.version
 if signature==c.signature then return end
 c.signature=signature
 local g=c.geometry;g:Clear();g:SetNumGeometries(1);g:BeginGeometry(0,TRIANGLE_LIST)
 local count,ribbons,panels=0,0,0
 for _,cell in ipairs(cells)do
  local x,y,key,mask,fraction,amount=table.unpack(cell,1,6)
  local rng=randomFor(x,y)
  local pieces=Clip.Pieces(e.parcelClip,key)
  if mask then
   local strips,sections=roadside(g,w,x,y,mask,pieces,fraction,rng)
   ribbons=ribbons+strips;panels=panels+sections
  else
   if amount==nil then
    local shelter=.48*math.sin(x*.78+y*.34)+.52*math.cos(y*.61-x*.35)
    amount=math.floor(rng()*3.9*math.max(0,shelter+.42))
   else
    -- Keep the positions independent of density and use the same seed on reload.
    rng()
   end
   for _=1,amount do
    local u,v=rng(),rng()
    if not nearParcel(pieces,u,v) then meadowStand(g,w,x,y,u,v,rng);count=count+1 end
   end
  end
 end
 g:Commit()
 if count+ribbons>0 then g.material=e.tuftMaterial end
 g.enabled=count+ribbons>0;c.count=count;c.ribbons=ribbons;c.panels=panels
end

function M.Update(s)
 local e=s.environment
 if not e or not e.meadowOccupied then return end
 local fade=require('scheme1.VisualQuality').GrassFade(s)
 if fade==0 and (not e.tuftChunks or not next(e.tuftChunks)) then return end
 e.tuftChunks=e.tuftChunks or{}
 e.tuftMaterial=e.tuftMaterial or cache:GetResource('Material','scheme1/environment/MeadowTufts.xml')
 if fade~=e.tuftFade then e.tuftFade=fade;e.tuftMaterial:SetShaderParameter('distance_fade',Variant(fade))end
 local day=s.daylight or 1
 if e.tuftDay~=day then
  e.tuftDay=day
  e.tuftMaterial:SetShaderParameter('grass_light',Variant(Vector3(.12+.90*day,.16+.83*day,.23+.68*day)))
 end
 if fade<=0 then
  e.tuftRevision=nil
  for k,c in pairs(e.tuftChunks)do c.node:Remove();e.tuftChunks[k]=nil end
  return
 end
 local cx,cy=math.floor((s.focusX/W.cell-.5)/size),math.floor((s.focusZ/W.cell-.5)/size)
 if s.cameraMoving then return end
 local w=e.world
 local revision=table.concat({w.navigationRevision or 0,w.fogRevision or 0,w.heightRevision or 0,e.parcelClip.version,e.stoneRoads.builds,e.atmosphereStyle and e.treeWork.revision or 0},':')
 if e.tuftRevision==revision and cx==e.tuftCX and cy==e.tuftCY then return end
 for k,c in pairs(e.tuftChunks)do
  if math.abs(c.x-cx)>1 or math.abs(c.y-cy)>1 then c.node:Remove();e.tuftChunks[k]=nil end
 end
 -- Spend at most one chunk per update, including initial entry and grading.
 for _,d in ipairs(ring) do
  local x,y=cx+d[1],cy+d[2]
  if x>=0 and y>=0 and x*size<w.width and y*size<w.height then
   local k=x..','..y;local c=e.tuftChunks[k]
   if not c then
    local node=e.scene:CreateChild('MeadowTufts_'..k,LOCAL)
    c={node=node,geometry=node:CreateComponent('CustomGeometry'),x=x,y=y}
    e.tuftChunks[k]=c
   end
   if c.revision~=revision then rebuild(e,c,revision);return end
  end
 end
 e.tuftRevision,e.tuftCX,e.tuftCY=revision,cx,cy
end

return M

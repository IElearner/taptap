-- Authored river valley in KaM height units. Only new games run this generator.
local Terrain=require('sim.Terrain')
local Map={}
local function key(x,y)return x..','..y end
local function smooth(x)
 x=math.max(0,math.min(1,x))
 return x*x*(3-2*x)
end
local function noise(seed,x,y)
 local n=(seed*104729+x*73856093+y*19349663)%2147483647
 return n*48271%2147483647/2147483647
end

-- Sample a continuous thalweg. The same river banks shape both vertices and tiles.
local bends={{-6,60},{6,57},{17,59},{26,57},{34,49},{37,44},{43,47},
 {51,35},{59,31},{69,25},{79,29},{87,25},{97,32},{108,30}}
local crossings={{y=23,width=3},{y=49,width=3},{y=80,width=2}}
local function river(x,y,seed)
 local centre=bends[#bends][2]
 for i=2,#bends do
  local a,b=bends[i-1],bends[i]
  if y<=b[1]then centre=a[2]+(b[2]-a[2])*smooth((y-a[1])/(b[1]-a[1]));break end
 end
 centre=centre+.65*math.sin(y*.21+seed%29)
 local width=2.25+.5*math.sin(y*.19)+.35*math.cos(y*.33)
 local channel=math.abs(x-centre)-width
 -- Broad fishing backwater attached to the main channel.
 local ox,oy=(x-42)/8,(y-37.5)/4.3
 local inlet=(math.sqrt(ox*ox+oy*oy)-1)*4.3
 return math.min(channel,inlet)
end

local function shelf(x,y,cx,cy,rx,ry,edge,crest)
 local dx,dy=(x-cx)/rx,(y-cy)/ry
 local distance=(1-math.sqrt(dx*dx+dy*dy))*math.min(rx,ry)
 distance=distance+.48*math.sin(x*.53+y*.33)+.36*math.sin(y*.68-x*.24)
 return crest*(.83*smooth((distance+edge)/edge)+.17*smooth(distance/4))
end

local function relief(x,y,seed)
 local h=12+4*math.sin(x*.08+y*.05)+4*math.cos(y*.13-x*.045)
 -- The settler's alluvial terrace and its northern/eastern skyline.
 h=h+(10-h)*smooth(math.min((41-x)/4,(35-y)/4))
 h=h+shelf(x,y,25,-1,26,4,1.6,63)+shelf(x,y,-1,24,4,13,1.5,57)
 -- The ore bench has a broad western cart ramp and a shorter southern approach.
 local westRamp=smooth((x-34)/8)
 local cliffWeight=smooth((y-7)/2)*smooth((18-y)/2)
 local cliff=smooth((x-38+.4*math.sin(y*.6))/1.05)
 local terrace=(westRamp+(cliff-westRamp)*cliffWeight)*smooth((55-x)/3)*smooth((25-y)/6)
 h=h+(52-h)*terrace
 h=h+shelf(x,y,50,1,10,4,1.5,52)
 h=h+shelf(x,y,10,43,13,4.2,1.6,75)*smooth(math.abs(x-14)/5)
 h=h+shelf(x,y,10,66,14,11,1.8,67)*smooth(math.abs(y-64)/6)
 h=h+shelf(x,y,4,93,19,9,2.4,76)
 -- The transverse divide meets the river. Two saddles cut the spine into passes.
 local spineY=53+2*math.sin(x*.105)+1.1*math.cos(x*.24)
 local depth=2.5+1.15*math.sin(x*.12)-math.abs(y-spineY)
 local saddles=smooth((math.abs(x-54)-2.7)/5)*smooth((math.abs(x-94)-3.2)/6)
 h=h+(68+17*math.sin(x*.18)) * smooth((depth+2)/2) * smooth((x-33)/10)*saddles
 h=h+shelf(x,y,78,5,18,10,2.2,100)*smooth(math.abs(x-74)/6)
 h=h+shelf(x,y,112,4,21,9,1.8,83)
 h=h+shelf(x,y,97,25,4.5,22,1.4,80)*smooth((math.abs(y-31)-2)/5)
 h=h+shelf(x,y,122,44,11,8,1.8,65)
 h=h+shelf(x,y,73,76,7.5,17,1.7,78)*smooth((math.abs(y-74)-2)/5)
 h=h+shelf(x,y,104,92,22,8.5,1.8,85)
 local bank=river(x,y,seed)
 -- Water and gravel banks remain low even where the river cuts a high ridge.
 return math.floor(.5+(7+(h-7)*smooth((bank-.8)/4))*smooth((bank+1.0)/1.7))
end

local campSpots={{76,33,22,'东岭寨'},{52,71,20,'南泽寨'},{102,73,30,'远山寨'},{110,29,18,'北原寨'}}
local function campSite(w,i,spots)
 local spot=(spots or campSpots)[i]
 local x=spot[1]+math.floor(noise(w.seed,i,17)*3)-1
 local y=spot[2]+math.floor(noise(w.seed,23,i)*3)-1
 if x+15>w.width or y+17>w.height then return end
 return x,y,spot
end

local function classify(w,x,y)
 local bank=river(x,y,w.seed)
 -- A rendered wet cell and the navigation mask must agree at its centre.
 if bank<2 and Terrain.Sample(w,x+.5,y+.5)<Terrain.riverLevel then return 'water' end
 if not Terrain.Pass(w,x,y,25)then return 'mountain' end
 if bank<1.65 then return 'sand' end
 local broad=math.sin(x*.16+y*.11+w.seed*.1)+math.cos(x*.09-y*.18)
 return broad>1.05 and 'meadow' or (broad< -1.25 and 'dirt' or 'grass')
end

local function placeBridges(w)
 w.bridges={}
 for _,p in ipairs(crossings)do
  local y0,y1=p.y,p.y+p.width-1
  if y1<=w.height then
   local first,last=w.width,0
   for y=y0,y1 do for x=1,w.width do
    if w.terrain[key(x,y)]=='water'then first=math.min(first,x);last=math.max(last,x)end
   end end
   if first>2 and last>0 and last<w.width-1 then
    local b={id=#w.bridges+1,orientation='EW',state='complete',x0=first-1,x1=last+1,y0=y0,y1=y1,
     x=(first+last)/2,y=(y0+y1)/2,elevation=7*Terrain.metresPerHeight}
    w.bridges[b.id]=b
    for y=y0,y1 do for x=b.x0,b.x1 do
     w.roads[key(x,y)]={x=x,y=y,state='complete',roadType='bridge',bridgeId=b.id}
    end end
    -- Cut graded approaches into both banks. The deck meets height 7 at its
    -- abutments; the riverbed beneath the span is kept below the boards.
    for yy=math.max(1,y0-3),math.min(w.height+1,y1+4)do
     for xx=math.max(1,b.x0-9),math.min(w.width+1,b.x1+10)do
      local dx=math.max(0,b.x0-2-xx,xx-b.x1-3)
      local dy=math.max(0,y0-yy,yy-y1-1)
      local abutment=(xx==b.x0 or xx==b.x1+1)and yy>=y0 and yy<=y1+1
      if abutment or river(xx-.5,yy-.5,w.seed)>.7 then
       local k=key(xx,yy);local h=w.heightMap[k]
       w.heightMap[k]=math.floor(.5+h+(7-h)*smooth(1-dx/8)*smooth(1-dy/4))
      end
     end
    end
    for yy=math.max(1,y0-4),math.min(w.height,y1+4)do for xx=math.max(1,b.x0-10),math.min(w.width,b.x1+10)do
     w.terrain[key(xx,yy)]=classify(w,xx,yy)
    end end
   end
  end
 end
end

-- Keep the original counted deposits and extraction volumes. On a new map
-- their exposed ends follow the quarry apron and separate lobes of the ore bench.
local seams={
 stone={first=35,{35,23},{36,23},{37,22},{38,22},{40,24},{41,24},{42,23},{43,24}},
 coal={first=44,{44,8},{45,8},{46,7},{49,7},{50,8},{51,7}},
 gold={first=44,{44,11},{45,11},{46,11},{46,12},{48,11},{50,12}},
 iron={first=44,{43,17},{45,17},{46,18},{49,18},{50,18},{51,17}},
}
function Map.Apply(w)
 w.mapStyle='river-valley-relief-v1'
 w.heightMap={}
 for y=1,w.height+1 do for x=1,w.width+1 do
  w.heightMap[key(x,y)]=relief(x-.5,y-.5,w.seed)
 end end
 for y=1,w.height do for x=1,w.width do w.terrain[key(x,y)]=classify(w,x,y)end end
 placeBridges(w)
 for _,r in pairs(w.resources)do
  local seam=seams[r.kind]
  local outcrop=seam and seam[r.x-seam.first+1]
  if outcrop then r.x,r.y=outcrop[1],outcrop[2]
  elseif r.kind=='fish'then
   -- Work from the north bank of the bay, keeping every original fish stock.
   for y=32,40 do if w.terrain[key(r.x,y)]=='water'then r.y=y;break end end
  elseif r.kind=='tree'then r.y=r.y+math.floor(noise(w.seed,r.x,r.y)*3)end
 end
 require('sim.Navigation').Invalidate(w)
end

-- EnemyBases.Initialize uses its own 25x26 settlement grid. Reserve the complete
-- plot, its outer work faces and entrances before frontier deposits are selected.
local function campTerrace(w,x,y,level)
 local x0,x1,y0,y1=x-13,x+14,y-13,y+16
 for yy=math.max(1,y0-4),math.min(w.height+1,y1+5)do
  for xx=math.max(1,x0-4),math.min(w.width+1,x1+5)do
   local dist=math.max(0,x0-xx,xx-x1-1,y0-yy,yy-y1-1)
   local t=smooth(1-dist/5)*smooth((river(xx-.5,yy-.5,w.seed)-.7)/3)
   local k=key(xx,yy);local h=w.heightMap[k]
   w.heightMap[k]=math.floor(.5+h+(level-h)*t)
  end
 end
 for yy=math.max(1,y0-5),math.min(w.height,y1+5)do for xx=math.max(1,x0-5),math.min(w.width,x1+5)do
  w.terrain[key(xx,yy)]=classify(w,xx,yy)
 end end
end

function Map.Frontier(w,difficulty,scenarioRules)
 if not w.exploration then return end
 local profile=scenarioRules or require('sim.Difficulty').Get(difficulty)
 local used={}
 local function reserve(x0,y0,x1,y1)
  for y=y0,y1 do for x=x0,x1 do used[key(x,y)]=true end end
 end
 local World=require('sim.World')
 local spots=profile and profile.campSpots or campSpots
 for i=1,math.min(#spots,profile and profile.baseCount or 2)do
  local x,y,spot=campSite(w,i,spots)
  if x then
   campTerrace(w,x,y,spot[3])
   reserve(x-15,y-15,x+16,y+18)
   local camp={id=i,x=x,y=y,faction=spot[4],factionId='enemy-'..i,unitIds={}}
   for j=1,2+i%3 do
    local u=World.AddUnit(w,j==3 and 'utBowman' or 'utMilitia',x+j-2,y)
    u.team='enemy';u.campId=i;u.guardX=u.x;u.guardY=u.y;u.condition=2700
    camp.unitIds[#camp.unitIds+1]=u.id
   end
   w.exploration.camps[#w.exploration.camps+1]=camp
  end
 end
 for _,b in ipairs(w.bridges)do reserve(b.x0-3,b.y0-2,b.x1+3,b.y1+2)end
 local random=w.layoutVersion==2 and require('sim.StartingLayout').StreamSeed(w,113) or math.max(1,w.seed%2147483647)
 local function rand(n)random=random*48271%2147483647;return random%n end
 local function resource(kind,x,y,n)
  local r={id=w.nextId,kind=kind,type=kind,x=x,y=y,quantity=n,frontier=true}
  w.nextId=w.nextId+1;w.resources[r.id]=require('sim.Minerals').New(r)
 end
 -- Flood the actual land and crossings once. Expansion seams have a dry,
 -- reachable building footprint and a public apron; never repaint a resource tile.
 local reachable={}
 local queue={{6,16}};local head=1;reachable[key(6,16)]=true
 local dirs={{1,0},{-1,0},{0,1},{0,-1}}
 while queue[head]do
  local p=queue[head];head=head+1
  for _,d in ipairs(dirs)do
   local x,y=p[1]+d[1],p[2]+d[2];local k=key(x,y);local land=w.terrain[k]
   if not reachable[k]and land and land~='mountain'and (land~='water' or Terrain.Bridge(w,x,y)) and Terrain.Pass(w,x,y,25)then
    reachable[k]=true;queue[#queue+1]={x,y}
   end
  end
 end
 local function freeFace(x,y)
  if x<=64 and y<=48 then return false end
  local expanded=w.layoutVersion==2
  for yy=y-(expanded and 5 or 2),y+(expanded and 6 or 3) do for xx=x-(expanded and 3 or 1),x+4 do
   local k=key(xx,yy)
   if used[k]or not reachable[k]or w.terrain[k]=='water'or not Terrain.Pass(w,xx,yy,18)then return false end
  end end
  return true
 end
 local kinds={'stone','coal','iron','gold','brine','tree','tree'}
 if w.layoutVersion==2 then w.frontierSites={} end
 for deposit=1,3 do for _,kind in ipairs(kinds)do
  local function install(x,y)
   if freeFace(x,y)then
    for i=0,3 do
     local dx,dy=i,kind=='tree'and i%2 or 0
     if w.frontierSites and kind~='tree' then
      dx=({0,1,-1,2})[i+1]
      if kind=='gold' and i>0 then dx,dy=i-2,-3 end
     end
     resource(kind,x+dx,y+dy,kind=='tree'and 1 or 80)
    end
    if w.frontierSites then
     w.frontierSites[#w.frontierSites+1]={kind=kind,x=x,y=y}
     reserve(x-3,y-5,x+4,y+6)
    else reserve(x-1,y-2,x+4,y+2) end
    return true
   end
  end
  local placed=false
  for attempt=1,3000 do
   if install(3+rand(math.max(1,w.width-8)),4+rand(math.max(1,w.height-8))) then placed=true;break end
  end
  if not placed and w.frontierSites then
   for y=6,w.height-6 do for x=4,w.width-4 do if install(x,y) then placed=true;break end end;if placed then break end end
  end
 end end
 for y=51,w.height-2,7 do
  for x=3,w.width-2 do local k=key(x,y)
   if w.terrain[k]=='water'and not used[k] and reachable[key(x-1,y)]and w.terrain[key(x-1,y)]~='water'then
    resource('fish',x,y,60);break
   end
  end
 end
 require('sim.Navigation').Invalidate(w)
end
return Map

-- Physical poses use the original environment resource geometry and the real character/tool rig.
local C=require('scheme1.Library')
local R=require('reborn.Resources')
local Space=require('reborn.Space')
local M={}
-- BEGIN measured surface marks
local marks={
 pineTree={{0.00000,0.94000,0.10996},{0.04554,0.94000,0.10994},{0.08558,0.94000,0.08558},{0.11562,0.94000,0.04789},{0.12597,0.94000,0.00000},{0.11509,0.94000,-0.04767},{0.08665,0.94000,-0.08665},{0.04434,0.94000,-0.10704},{0.00000,0.94000,-0.11567},{-0.03995,0.94000,-0.09645},{-0.07810,0.94000,-0.07810},{-0.09100,0.94000,-0.03769},{-0.09961,0.94000,-0.00000},{-0.09582,0.94000,0.03969},{-0.07091,0.94000,0.07091},{-0.04357,0.94000,0.10518}},
 oakTree={{0.00000,0.94000,0.19285},{0.06496,0.94000,0.15683},{0.11290,0.94000,0.11290},{0.12837,0.94000,0.05317},{0.13534,0.94000,0.00000},{0.12056,0.94000,-0.04994},{0.09298,0.94000,-0.09298},{0.05571,0.94000,-0.13450},{0.00000,0.94000,-0.15181},{-0.06738,0.94000,-0.16267},{-0.13454,0.94000,-0.13454},{-0.19219,0.94000,-0.07961},{-0.22954,0.94000,-0.00000},{-0.21005,0.94000,0.08701},{-0.15564,0.94000,0.15564},{-0.08138,0.94000,0.19647}},
 mineRock={{-0.14000,0.85000,0.51889},{0.20267,0.85000,0.48928},{0.31232,0.85000,0.51031},{0.67033,0.55000,0.27766},{0.75961,0.65000,0.00000},{0.75091,0.60000,-0.02961},{0.34309,0.80000,-0.34309},{0.40977,0.80000,-0.30986},{0.00000,0.80000,-0.47720},{-0.35055,0.80000,-0.48046},{-0.40962,0.80000,-0.40962},{-0.60697,0.75000,-0.25142},{-0.59378,0.80000,-0.14000},{-0.52219,0.75000,0.21630},{-0.32018,0.85000,0.32018},{-0.15901,0.85000,0.38388}},
 wheatPatch={{-0.02564,0.47649,0.31766},{-0.07259,0.50000,-0.17526},{0.58081,0.50000,0.58081},{-0.13644,0.50000,-0.05652},{0.62159,0.50000,0.00000},{-0.13644,0.50000,0.05652},{0.60013,0.50000,-0.60013},{0.18904,0.50000,-0.45639},{-0.02753,0.47476,-0.30939},{-0.16021,0.50000,-0.38677},{0.12040,0.50000,0.12040},{-0.36175,0.50000,-0.14984},{-0.31139,0.50000,-0.00000},{-0.35895,0.50000,0.14868},{-0.32285,0.50000,0.32285},{-0.15546,0.50000,0.37532}},
 vinePatch={{0.00000,0.75000,0.59778},{0.22279,0.75000,0.53787},{0.57942,0.75000,0.57942},{0.60630,0.75000,0.25114},{0.73640,0.75000,0.00000},{0.59652,0.75000,-0.24709},{0.56839,0.75000,-0.56839},{0.21651,0.75000,-0.52269},{0.00000,0.75000,-0.60693},{-0.21994,0.75000,-0.53098},{-0.58373,0.75000,-0.58373},{-0.59115,0.75000,-0.24486},{-0.72297,0.75000,-0.00000},{-0.68265,0.75000,0.28276},{-0.57081,0.75000,0.57081},{-0.21306,0.75000,0.51437}},
}
-- END measured surface marks
local axes={N={0,-1},S={0,1},W={-1,0},E={1,0}}
local order={'N','E','S','W'}
local motions={
 chop={tool='axe',pitch=0,yaw=-23,gripX=.045,gripY=.8782,gripZ=.438},
 quarry={tool='pick',pitch=40,yaw=-34,gripX=.10,gripZ=.24,seat=.31},
 plant={tool='shovel',pitch=80,yaw=-55,gripX=-.115,gripZ=.09,seat=.32},
 harvest={tool='sickle',pitch=68,yaw=-12,gripX=.17,gripZ=.21,seat=.4},
 pickGrapes={tool='shears',pitch=45,yaw=-10,gripX=.15,gripZ=.21,seat=.40},
 fish={tool='fishingrod',pitch=20,yaw=-35,gripX=.08,gripZ=.17},
 sow={seat=.4},
}
local activity={htWoodcutters='chop',htQuarry='quarry',htForesters='plant',htFarm='harvest',htVineyard='pickGrapes',htFishermans='fish'}
local function rotate(x,z,degrees)
 local a=math.rad(degrees);local c,s=math.cos(a),math.sin(a)
 return c*x+s*z,-s*x+c*z
end
local function marked(model,sx,sz,scale,yaw,facing,offsetY)
 local axis=axes[facing]
 local x,z=rotate(-axis[1],-axis[2],-yaw)
 local index=math.floor(math.atan(x,z)*8/math.pi+.5)%16+1
 local p=marks[model][index];x,z=rotate(p[1],p[3],yaw)
 return {sx+scale*x,(offsetY or 0)+scale*p[2],sz+scale*z}
end
local function facing(dx,dz,fallback)
 if math.abs(dx)+math.abs(dz)<.001 then return axes[fallback]and fallback or'N'end
 if math.abs(dx)>math.abs(dz)then return dx>0 and'E'or'W'end
 return dz>0 and'S'or'N'
end
local function waypoint(route,x,z)
 local last=route[#route]
 if not last or math.abs(last[1]-x)+math.abs(last[3]-z)>.00001 then route[#route+1]={x,0,z}end
end
local function approach(route,x,z,face)
 local d=axes[face];local from=route[#route]
 if d[1]~=0 then waypoint(route,from[1],z)else waypoint(route,x,from[3])end
 waypoint(route,x,z)
end
-- Choose a fixed lateral stance on a reachable side of the real tree.
-- The last reach enters only the outside edge of the tree's own work tile.
local function choppingSide(w,source,u,route,passable)
 local sx,sz=source.x,source.y
 local x0,z0=math.floor(u.x+.5),math.floor(u.y+.5)
 local terrain=require('sim.Terrain')
 local occupied=not passable and w.spatial and Space.Occupancy(w.spatial)
 local function legal(x,z)
  if passable then return passable(x,z)end
  if w.width and (x<1 or z<1 or x>w.width or z>w.height)then return false end
  local k=Space.Key(x,z)
  return not(w.terrain and R.Water(w,x,z))and not(occupied and (occupied[k] or (w.spatial.blocked or{})[k] or (w.spatial.resourceBlocks or{})[k]))
 end
 local first={x=x0,z=z0,n=0}
 local queue,seen={first},{[Space.Key(x0,z0)]=first}
 local index=1
 while index<=#queue do
  local p=queue[index];index=index+1
  for _,dir in ipairs(order)do
   local d=axes[dir];local x,z=p.x+d[1],p.z+d[2];local k=Space.Key(x,z)
   if not seen[k] and (x~=sx or z~=sz) and math.abs(x-sx)<=2 and math.abs(z-sz)<=2
     and legal(x,z) and terrain.DryStep(w,p.x,p.z,x,z)then
    local step={x=x,z=z,n=p.n+1,parent=p};seen[k]=step;queue[#queue+1]=step
   end
  end
 end
 local best,face,score
 for _,dir in ipairs({'E','W','N','S'})do
  local d=axes[dir];local p=seen[Space.Key(sx-d[1],sz-d[2])]
  if p then
   local rank=p.n+(d[1]==0 and 30 or 0)
   if not score or rank<score then best,face,score=p,dir,rank end
  end
 end
 if not best then return end
 local points={};local p=best
 while p.parent do points[#points+1]=p;p=p.parent end
 for i=#points,1,-1 do waypoint(route,points[i].x*C.cellSize,points[i].z*C.cellSize)end
 return face
end
-- Project a shallow cast onto the nearest submerged portion of the two
-- rendered terrain triangles. Coordinates here are fractions of this fish tile.
local function fishContact(w,r,x,z,terrain,cell)
 if not terrain or w.mapStyle~='river-valley-relief-v1' then return {x,-.13,z} end
 local water=terrain.riverLevel
 local u,v=x/cell+.5-r.x,z/cell+.5-r.y
 local originalHeight=terrain.Sample(w,r.x+u,r.y+v)
 if originalHeight<=water-.04 then return {x,water,z} end
 local function vertex(a,b)return {a,b,terrain.Sample(w,r.x+a,r.y+b)}end
 local function corners(inset)
  local lo,hi=inset,1-inset
  local a,b,c,d=vertex(lo,lo),vertex(hi,lo),vertex(lo,hi),vertex(hi,hi)
  return {{a,b,c},{b,d,c}},math.min(a[3],b[3],c[3],d[3])
 end
 -- Leave clearance for the actual cork. On exceptional shallow cells allow
 -- its centre to approach the edge while staying inside the resource cell.
 local triangles,lowest=corners(.035/cell)
 if lowest>water-.04 then triangles,lowest=corners(.001/cell) end
 if lowest>=water then return end
 local limit=math.max(water-.04,lowest)
 if originalHeight<=limit then return {x,water,z} end
 local bestX,bestZ,bestDist
 for _,tri in ipairs(triangles)do
  local poly={};local prev=tri[3]
  for _,p in ipairs(tri)do
   if (prev[3]<=limit)~=(p[3]<=limit)then
    local t=(limit-prev[3])/(p[3]-prev[3])
    poly[#poly+1]={prev[1]+t*(p[1]-prev[1]),prev[2]+t*(p[2]-prev[2])}
   end
   if p[3]<=limit then poly[#poly+1]=p end
   prev=p
  end
  prev=poly[#poly]
  for _,p in ipairs(poly)do
   local dx,dz=p[1]-prev[1],p[2]-prev[2]
   local length2=dx*dx+dz*dz
   local t=length2>0 and math.max(0,math.min(1,((u-prev[1])*dx+(v-prev[2])*dz)/length2)) or 0
   local px,pz=prev[1]+dx*t,prev[2]+dz*t
   local distance=(u-px)^2+(v-pz)^2
   if not bestDist or distance<bestDist then bestX,bestZ,bestDist=px,pz,distance end
   prev=p
  end
 end
 if bestX then return {(r.x+bestX-.5)*cell,water,(r.y+bestZ-.5)*cell} end
end
-- Called once when restoring a saved field visit. Preserve the saved route,
-- casting stance and source ownership even when an old target was on dry soil.
function M.RefreshFishingContact(w,plan,resource)
 if not plan or plan.action~='fish' or not resource or resource.kind~='fish'
    or resource.id~=plan.sourceId or resource.removed or not plan.contact then return end
 local c=plan.contact
 if type(c[1])~='number' or type(c[3])~='number' then return end
 local cell=C.cellSize
 if math.floor(c[1]/cell+.5)~=resource.x or math.floor(c[3]/cell+.5)~=resource.y then return end
 local target=fishContact(w,resource,c[1],c[3],w.nativeFlow and require('sim.Terrain'),cell)
 if not target or target[1]~=c[1] or target[2]~=c[2] or target[3]~=c[3] then plan.contact=target end
end
-- Find a walkable bank sharing an edge with actual water. Some legitimate fish cells lie midstream.
local function bank(w,r,u,route,passable)
 local cell=C.cellSize;local x0,z0=math.floor(u.x+.5),math.floor(u.y+.5)
 local occupied=Space.Occupancy(w.spatial)
 local terrain=w.nativeFlow and require('sim.Terrain')
 local function legal(x,z)
  local key=Space.Key(x,z)
  if passable then return passable(x,z)end
  return x>=1 and z>=1 and x<=w.width and z<=w.height and not R.Water(w,x,z)
   and not occupied[key]and not(w.spatial.blocked or{})[key]and not(w.spatial.resourceBlocks or{})[key]
   and not(w.spatial.rampCells or{})[key]and Space.Level(w.spatial,x,z)==Space.Level(w.spatial,x0,z0)
 end
 local initial={x=x0,z=z0,n=0};local queue={initial};local visited={[Space.Key(x0,z0)]=true};local best,score
 local i=1
 while i<=#queue do
  local node=queue[i];i=i+1
  for _,face in ipairs(order)do
   local a=axes[face];local x,z=node.x+a[1],node.z+a[2]
   if R.Water(w,x,z) and (not terrain or terrain.DryFeet(w,node.x,node.z)) then
    local separation=math.abs(x-r.x)+math.abs(z-r.y)
    local cost=separation*10+node.n
    if not score or cost<score then best={node=node,face=face,wetX=x,wetZ=z};score=cost end
   elseif node.n<4 and not visited[Space.Key(x,z)]and legal(x,z) and (not terrain or terrain.DryStep(w,node.x,node.z,x,z)) then
    visited[Space.Key(x,z)]=true;queue[#queue+1]={x=x,z=z,n=node.n+1,parent=node}
   end
  end
 end
 if not best then return end
 local path={};local node=best.node
 while node.parent do table.insert(path,1,node);node=node.parent end
 for _,p in ipairs(path)do waypoint(route,p.x*cell,p.z*cell)end
 local d=axes[best.face];local shore=.5*cell-.29
 local bx,bz=best.node.x,best.node.z
 if terrain and not terrain.DryStep(w,bx,bz,bx+d[1]*shore/cell,bz+d[2]*shore/cell) then
  -- A sand tile can be dry at its centre and submerged at its water-facing edge.
  local dry,wet=0,shore
  for _=1,12 do
   local trial=(dry+wet)*.5
   if terrain.DryStep(w,bx,bz,bx+d[1]*trial/cell,bz+d[2]*trial/cell)then dry=trial else wet=trial end
  end
  shore=dry
 end
 local feet={bx*cell+d[1]*shore,0,bz*cell+d[2]*shore}
 approach(route,feet[1],feet[3],best.face)
 -- Land the float in the real fish cell. Clamp to its interior on the side of the casting bank.
 local edge=.5*cell-.26
 local tx=math.min(r.x*cell+edge,math.max(r.x*cell-edge,feet[1]+d[1]*1.25))
 local tz=math.min(r.y*cell+edge,math.max(r.y*cell-edge,feet[3]+d[2]*1.25))
 return feet,fishContact(w,r,tx,tz,terrain,cell),best.face
end
function M.Plan(w,b,u,definition,nativeSource,passable)
 local action=activity[b.type];local source=nativeSource or w.resources[b.sourceId]
 if not action or not source or source.removed then return end
 local cell=C.cellSize;local x,z=source.x*cell,source.y*cell
 local j=b.workerJob or{}
 local direction=(j.treePlan and j.treePlan.direction)or facing(source.x-u.x,source.y-u.y,u.direction)
 local field=w.fields[source.x..','..source.y]
 if (action=='harvest'or action=='pickGrapes')and field and(field.stage=='bare'or j.sowing and b.task)then action='sow'end
 local d=axes[direction];local yaw=source.id*37%360
 local motion=motions[action];local route={{u.x*cell,0,u.y*cell}}
 local target,feet,model,scale,base
 if action=='harvest' and b.type=='htFarm' and field and field.stage=='ripe' then
  local station=require('scheme1.FarmerMotion').FieldStation(w,source,direction,cell,passable)
  if station then
   waypoint(route,station.bend[1],station.bend[3]);waypoint(route,station.feet[1],station.feet[3])
   station.bend=nil;station.waypoints=route;return station
  end
 end
 if action=='fish'then
  feet,target,direction=bank(w,source,u,route,passable)
  if not feet then return end
 elseif action=='chop'then
  direction=choppingSide(w,source,u,route,passable)
  if not direction then return end
  d=axes[direction]
  model=source.id%2==0 and'oakTree'or'pineTree'
  scale=source.state=='growing'and(.22+math.min(1,(source.age or 0)/40)*.56)or .78
  target=marked(model,x,z,scale,yaw,direction)
 elseif action=='quarry'then
  model='mineRock';scale=.45+.35*math.min(1,(source.quantity or 0)/math.max(1,source.initialQuantity or source.quantity or 1))
  target=marked(model,x,z,scale,yaw,direction)
 elseif action=='plant'then
  direction='S';d=axes[direction]
  target={x,0,z};feet={x-d[1]*.60,0,z-d[2]*.60};approach(route,feet[1],feet[3],direction)
 elseif action=='sow'then
  -- The furrow nearest the worker is one of the actual .8-scale raised soil strips.
  target={x-d[1]*.36,.012+.8*.0795,z-d[2]*.36}
 else
  model=action=='harvest'and'wheatPatch'or'vinePatch';scale=.65;yaw=0;base=.03
  target=marked(model,x,z,scale,0,direction,base)
 end
 if not feet then
  local tx,tz=.13,.39
  if motion.tool then
   local tip=C.equipment.tools[motion.tool].tip
   local angle=math.rad(motion.pitch)
   tx,tz=rotate(tip[1],tip[2]*math.sin(angle)+tip[3]*math.cos(angle),motion.yaw)
   local gx,gz=motion.gripX,motion.gripZ
   if action=='quarry'then
    local lower=math.max(0,math.min(1,(.48-target[2])/.20))
    gx,gz=gx-lower*.14,gz-lower*.06
   end
   tx,tz=tx+gx,tz+gz
  end
  feet={target[1]-d[2]*tx-d[1]*tz,0,target[3]+d[1]*tx-d[2]*tz}
  approach(route,feet[1],feet[3],direction)
 end
 return {action=action,sourceId=source.id,feet=feet,contact=target,facing=direction,
  crouch=motion.seat~=nil,crouchHeight=motion.seat,waypoints=route,
  resourceModel=model,resourceScale=scale,resourceYaw=yaw,resourceOrigin={x,base or 0,z}}
end
function M.Grip(actor,state,tool,phase)
 local plan=state.outdoorPlan;local action=plan.action;local motion=motions[action]
 local root=actor.node;local arot=root.worldRotation
 if tool.toolClass=='basket'then return root.worldPosition+arot*Vector3(-.22,.94,.20),arot end
 if action=='sow'then return root.worldPosition+arot*Vector3(.20,.96,.23),arot end
 local lift=math.max(0,phase);local pitch=motion.pitch;local delta=Vector3()
 if action=='fish'then
  return root.worldPosition+arot*Vector3(motion.gripX,1.10,motion.gripZ),
   arot*Quaternion(pitch+phase*2,motion.yaw or 0,0)
 elseif action=='chop'or action=='quarry'then
  pitch=pitch-lift*19;delta=arot*Vector3(0,.11*lift,-.035*lift)
 elseif action=='plant'then
  pitch=pitch-lift*5;delta=arot*Vector3(0,.10*lift,-.022*lift)
 else
  delta=arot*Vector3(phase*.022,0,0)
 end
 local q=arot*Quaternion(pitch,motion.yaw,0)
 local c=plan.contact
 return Vector3(c[1],c[2],c[3])+delta-q*Vector3(tool.tip[1],tool.tip[2],tool.tip[3]),q
end
local function show(node,enabled)if node and node.enabled~=enabled then node:SetEnabled(enabled)end end
function M.AfterPose(a,state,arm)
 local plan=state.mode=='work'and state.outdoorWork and state.outdoorPlan
 show(a.fieldLine,false);show(a.fieldSeed,false)
 if not plan or not plan.contact then return end
 local tool=a.tools['equipment-1']
 if not tool or not tool.enabled then return end
 local A=require('scheme1.Assets');local contact=A.V(plan.contact)
 if plan.action=='fish'then
  local tip=A.V(C.equipment.tools.fishingrod.tip)
  local start=tool.worldPosition+tool.worldRotation*tip
  local span=contact-start
  if not a.fieldLine then
   a.fieldLine=A.Box(a.node,'FishingLine',{0,0,0},{1,1,1},A.Material({.30,.22,.13},true),false)
  end
  local n=a.fieldLine;n.worldPosition=(start+contact)*.5
  n.worldRotation=Quaternion(Vector3(0,1,0),span.normalized);n.scale=Vector3(.004,span.length,.004)
  show(n,true)
 elseif plan.action=='sow'then
  local t=math.min(1,((state.time or 0)*1.15%1)/.85)
  tool.worldPosition=a.node.worldPosition+a.node.worldRotation*Vector3(.17,.87,-.14)
  tool.worldRotation=a.node.worldRotation*Quaternion(-68,0,0)
  if arm then arm(a,'R',Vector3(.15,.98+math.sin(t*math.pi)*.08,.22+.10*math.sin(t*math.pi)))end
  if not a.fieldSeed then a.fieldSeed=A.Prop(a.scene,'troughFeed',a.node)end
  local seed=a.fieldSeed;local start=a.joints.HandR.worldPosition
  seed.worldPosition=start+(contact-start)*t+Vector3(0,.18*math.sin(t*math.pi),0)
  seed.scale=Vector3(.13,.13,.13);show(seed,true)
 end
end

-- The west aisle faces alternate rumps and muzzles. Both marks lie on the shipped horse triangles.
local muzzle={-.010,.013,.23094} -- Head mesh coordinates, around its animated neck pivot.
local stallStances=setmetatable({},{__mode='k'})
local function horsePoint(m,index,scale,time,neutral)
 local at=m.anchors.animals[index];local target=m.animalWork
 local p=target.offset;local yaw=target.adultYaw or 90
 local x,y,z=p[1],p[2],p[3]
 if index%2==1 then
  yaw=-yaw
  local angle=neutral and 0 or math.rad(math.sin(time*1.2+index)*7)
  x=muzzle[1];y=1.237+muzzle[2]*math.cos(angle)-muzzle[3]*math.sin(angle)
  z=.39+muzzle[2]*math.sin(angle)+muzzle[3]*math.cos(angle)
 end
 x,z=rotate(x,z,yaw)
 return {at[1]+x*scale,at[2]+y*scale,at[3]+z*scale}
end
local function horseStance(m,index,age)
 local motionBank=require('scheme1.ProductionMotion').Bank(m.kind)
 local stations=motionBank and motionBank.animalStations and motionBank.animalStations[tostring(index)]
 local authored=stations and stations[tostring(age)]
 if authored then return authored end
 local known=stallStances[m]or{};stallStances[m]=known
 local key=index..'/'..age
 if known[key]~=nil then return known[key]or nil end
 local floor=m.anchors.animals[index][2];local scale=.5+.125*age
 local point=horsePoint(m,index,scale,0,true);local height=point[2]-floor
 local seat=height<.92 and math.max(.31,math.min(.42,height-.26))or nil
 local forward=axes[m.facing];local dx,dz=forward[1],forward[2]
 local brush=C.equipment.tools.brush.tip;local shoulders=1.16+(seat and seat-.60 or 0)
 local candidates={m.anchors.work}
 local function propose(reach,side)
  candidates[#candidates+1]={point[1]-dx*reach-dz*side,floor,point[3]-dz*reach+dx*side}
 end
 propose(.37,.16);propose(.32,.18);propose(.28,.21);propose(.38,.21)
 for _,at in ipairs(candidates)do
  local x,z=point[1]-at[1],point[3]-at[3]
  local lateral=x*dz-z*dx-brush[1]-.265
  local depth=x*dx+z*dz-brush[3]
  local dy=height-brush[2]-shoulders
  if math.sqrt(lateral*lateral+depth*depth+dy*dy)<.495 then
   local route=require('scheme1.Navigation').Route(C.navigation[m.kind],m.anchors.work,at)
   if route then
    known[key]={feet=at,route=route,seat=seat};return known[key]
   end
  end
 end
 known[key]=false
end
function M.AnimalPose(w,b,m,view,time,selectedIndex)
 if not(m and m.animalWork and b.beasts and #b.beasts>0)then return end
 -- The production ledger feeds the next animal at tick 30. Keep the brush
 -- with that same animal for the whole cycle, including the approach.
 local cursor=b.beastCursor or 0
 local target=b.workflowInputsConsumed and cursor or cursor%#b.beasts+1
 local preferred=selectedIndex or target
 local indices={preferred}
 if not selectedIndex then
  for i in ipairs(m.anchors.animals)do if i~=preferred then indices[#indices+1]=i end end
 end
 local originX=(b.x+(m.width-1)*.5)*C.cellSize
 local originZ=(b.y+(m.height-1)*.5)*C.cellSize
 if b.nativePlacement then originX,originZ=b.nativePlacement.origin[1],b.nativePlacement.origin[3]end
 for _,index in ipairs(indices)do
  local animal=b.beasts[index]
  if animal and not animal.removed and not animal.empty and animal.alive~=false and m.anchors.animals[index]then
   local age=math.max(0,math.min(4,animal.age or 0))
   local stance=horseStance(m,index,age)
   if stance then
    local scale=.5+.125*age
    local localPoint=stance.contact or horsePoint(m,index,scale,time or 0,false)
    local contact={originX+localPoint[1],localPoint[2],originZ+localPoint[3]}
    local item=view and view.animals and view.animals[index]
    local node=item and(index%2==1 and item.head or item.root)
    if not stance.contact and node and math.abs(node.worldScale.x-scale)<.0001 then
     local p=index%2==1 and muzzle or m.animalWork.offset
     local at=node.worldPosition+node.worldRotation*Vector3(p[1]*scale,p[2]*scale,p[3]*scale)
     contact={at.x,at.y,at.z}
    end
    local feet=stance.feet;local route={}
    for _,at in ipairs(stance.route)do route[#route+1]={originX+at[1],at[2],originZ+at[3]}end
    local main=m.anchors.work
    return {index=index,age=age,feet={originX+feet[1],feet[2],originZ+feet[3]},contact=contact,
     facing=m.facing,yawDeg=stance.yawDeg,crouch=stance.seat~=nil,crouchHeight=stance.seat,route=route,
     needsApproach=math.abs(feet[1]-main[1])+math.abs(feet[3]-main[3])>.001}
   end
  end
 end
end

local function transformed(node,p)
 local size=node.worldScale
 return node.worldPosition+node.worldRotation*Vector3(p.x*size.x,p.y*size.y,p.z*size.z)
end
-- The model exports a hinge pivot. A grip specified in the room's rest frame follows the real lever.
function M.MachineGrip(view,m,point)
 local item=view and m.machine and view.motion and view.motion[m.machine.node]
 if not item or not view.container then return end
 local n=item.node;local parent=n.parent
 local source=point or m.machine.grip
 local mark=transformed(view.container,Vector3(source[1],source[2],source[3]))
 local restPivot=transformed(parent,item.position)
 local offset=(parent.worldRotation*item.rotation):Inverse()*(mark-restPivot)
 local ps=parent.worldScale;local size=item.scale
 local localMark=Vector3(offset.x/(size.x*ps.x),offset.y/(size.y*ps.y),offset.z/(size.z*ps.z))
 local current=transformed(n,localMark)
 return {current.x,current.y,current.z}
end
function M.MachineWorkGrip(view,m)
 if m.kind=='htSaltWell' then return M.MachineGrip(view,m,m.anchors.contact)end
end
return M

-- Player commands and placement guides. All costs and work belong to Game.
local G=require('reborn.Game')
local C=require('reborn.Catalog')
local W=require('scheme1.World')
local A=require('scheme1.Assets')
local Stroke=require('scheme1.RoadStroke')
local N={}
function N.SelectedTroops(s,ids)
 local w=s.native and s.native.authority or s.world
 local army=require('scheme1.ArmyOrders')
 s.selectedTroops=army.LiveSelection(w,s.selectedTroops)
 return ids and army.LiveSelection(w,ids)or s.selectedTroops
end
function N.SourceCommand(s,command)
 if type(command)~='table'then return require('scheme1.NativeSession').SourceCommand(s.native,command)end
 if command.unitIds then
  local copy={};for key,value in pairs(command)do copy[key]=value end
  copy.unitIds=N.SelectedTroops(s,command.unitIds)
  if #copy.unitIds==0 then return false,'所选队伍已无存活士兵，请重新选择。'end
  command=copy
 end
 return require('scheme1.NativeSession').SourceCommand(s.native,command)
end
local function guidePatch(s,root,name,cx,cy,width,depth,ink)
 local node=root:CreateChild(name,LOCAL)
 local g=node:CreateComponent('CustomGeometry')
 g:BeginGeometry(0,TRIANGLE_LIST)
 for _,p in ipairs({{-1,-1},{-1,1},{1,-1},{1,-1},{-1,1},{1,1}})do
  local x,z=cx+p[1]*width*.5,cy+p[2]*depth*.5
  g:DefineVertex(Vector3(x,W.Ground(s.world,x,z)+.075,z));g:DefineNormal(Vector3(0,1,0))
 end
 g:Commit();g.material=ink;g.castShadows=false
 return node
end
function N.RoadMode(s)return s.placement and s.placement.kind=='road' and s.placement.value~='erase'end
function N.StrokeMode(s)return N.RoadMode(s)or s.placement and s.placement.kind=='field'end
function N.CancelStroke(s)
 if s.roadStroke then s.roadStroke.guide:Remove();s.roadStroke=nil end
end
local function roadCell(s,x,y)
 local w=s.native and s.native.authority or s.world
 if s.placement.kind=='field'then
  local existing=w.fields[x..','..y]
  if existing then return existing.kind==s.placement.value and'existing'or'blocked','此处已有其他田地'end
 elseif w.roads[x..','..y]then return'existing'end
 local valid,why
 if s.native then valid,why=require('scheme1.NativeSession').Preview(s.native,s.placement,x,y)
 elseif s.placement.kind=='field'then valid,why=G.CanField(w,x,y,s.placement.value)
 else valid,why=G.CanRoadStamp(w,x,y,'stone')end
 return valid and 'new'or'blocked',why
end
function N.ExtendStroke(s,x,y)
 local stroke=s.roadStroke
 if not stroke or stroke.blocked then return end
 local function visit(cx,cy)
  local key=cx..','..cy
  if stroke.seen[key]then return true end
  local status,why=roadCell(s,cx,cy)
  stroke.seen[key]=true
  local at={x=cx,y=cy,status=status}
  at.node=guidePatch(s,stroke.guide,'RoadPlan',cx*W.cell,cy*W.cell,W.cell*.82,W.cell*.82,stroke.inks[status])
  stroke.cells[#stroke.cells+1]=at
  if status=='blocked'then stroke.blocked=why or'此格无法修路';s.message=stroke.blocked;return false end
  return true
 end
 Stroke.Append(stroke,x,y,visit,function(cx,cy)return roadCell(s,cx,cy)~='blocked'end)
end
function N.StartStroke(s,x,y)
 if s.placementGuide then s.placementGuide:Remove();s.placementGuide=nil end
 s.placementKey=nil;s.guideKey=nil
 if not s.roadStroke then
  s.roadStroke={cells={},seen={},guide=s.scene:CreateChild('PlannedRoadStroke',LOCAL),
   inks={new=A.Material({.40,.74,.34},true),existing=A.Material({.46,.68,.40},true),blocked=A.Material({.86,.24,.18},true)}}
 end
 s.roadStroke.active=true
 N.ExtendStroke(s,x,y)
end
function N.EndStroke(s)
 if s.roadStroke then s.roadStroke.active=false end
end
function N.UndoStroke(s)
 local stroke=s.roadStroke;if not stroke then return end
 local last=table.remove(stroke.cells)
 if last then stroke.seen[last.x..','..last.y]=nil;last.node:Remove()end
 stroke.blocked=nil
 local at=stroke.cells[#stroke.cells]
 stroke.x,stroke.y=at and at.x,at and at.y
 if not at then N.CancelStroke(s)else stroke.revision=nil;N.RefreshStroke(s)end
 s.message=nil
end
function N.RefreshStroke(s)
 local stroke=s.roadStroke;if not stroke then return end
 local revision=tostring(s.world.navigationRevision)..':'..tostring(s.world.heightRevision)
 if stroke.revision==revision then return end
 stroke.revision=revision;stroke.blocked=nil
 for _,at in ipairs(stroke.cells)do
  local status,why=roadCell(s,at.x,at.y)
  at.node:Remove();at.status=status
  at.node=guidePatch(s,stroke.guide,'RoadPlan',at.x*W.cell,at.y*W.cell,W.cell*.82,W.cell*.82,stroke.inks[status])
  if status=='blocked'then stroke.blocked=why or'此格无法修路'end
 end
end
function N.FinishStroke(s)
 local stroke=s.roadStroke
 if not stroke or #stroke.cells==0 then return false end
 -- A pending plan is UI state. Reject an invalid path before creating work.
 for _,c in ipairs(stroke.cells)do
  local status,why=roadCell(s,c.x,c.y)
  if status=='blocked'then
   s.message=why or'请撤回被占用的格子';s.messageUntil=nil
   stroke.revision=nil;N.RefreshStroke(s);return false
  end
 end
 local count=0;local blocked
 for _,c in ipairs(stroke.cells)do
  local status,why=roadCell(s,c.x,c.y)
  if status=='blocked'then blocked=why or stroke.blocked;break end
  if status=='new'then
   local p=s.placement;local args={x=c.x,y=c.y,fieldKind=p.kind=='field'and p.value or nil}
   local ok,message=N.Command(s,p.kind,args)
   if not ok then blocked=message;break end
   count=count+1
  end
 end
 local field=s.placement.kind=='field';local name=field and(s.placement.value=='wine'and'葡萄田'or'农田')or'道路'
 s.message=blocked and('已规划 '..count..' 格 · '..blocked)or(count==0 and(field and'田地已存在'or'已连接现有道路')or'已规划 '..count..' 格'..name)
 s.messageUntil=s.world.tick+60
 if blocked then N.CancelStroke(s)else N.Cancel(s)end
 return not blocked
end
function N.Cancel(s)
 N.CancelStroke(s)
 if s.placementGuide then s.placementGuide:Remove();s.placementGuide=nil end
 s.placement=nil;s.placementKey=nil;s.guideKey=nil
end
function N.Begin(s,kind,value)
 N.Cancel(s);s.placement={kind=kind,value=value};s.message=N.StrokeMode(s)and'选好后确认'or kind=='build'and'旗标为道路接入口'or'点击地图选址';s.messageUntil=nil
end
function N.Preview(s,x,y)
 local p=s.placement;if not p then return end
 local key=p.kind..':'..tostring(p.value)..':'..x..','..y..':'..tostring(s.world.nextId)..':'..tostring(s.world.roadRevision)..':'..tostring(s.world.resourceRevision)
 if s.native then key=key..':'..s.native.authority.tick end
 if s.placementKey==key then return end;s.placementKey=key
 p.x,p.y=x,y
 local cells,okay,why={{x=0,y=0}},false,nil
 if s.native then
  okay,why,cells=require('scheme1.NativeSession').Preview(s.native,p,x,y)
 elseif p.kind=='build'then
  okay,why=G.CanBuilding(s.world,p.value,x,y)
  cells=C.Layout({type=p.value,geometryVersion=43}).cells
 elseif p.kind=='road'then okay,why=G.CanRoadStamp(s.world,x,y,p.value=='erase'and'erase'or'stone')
 else okay,why=G.CanField(s.world,x,y,p.value)end
 p.valid=not not okay;p.reason=why
 local guideKey=p.kind..':'..tostring(p.value)..':'..x..','..y..':'..tostring(p.valid)..':'..tostring(s.world.heightRevision)
 if s.placementGuide and s.guideKey==guideKey then return end
 s.guideKey=guideKey
 if s.placementGuide then s.placementGuide:Remove()end
 local root=s.scene:CreateChild('PlacementGuide',LOCAL);s.placementGuide=root
 local material=A.Material(okay and{.34,.70,.34}or{.85,.24,.18},true)
 local occupied={};for _,q in ipairs(cells)do occupied[q.x..','..q.y]=true end
 for _,q in ipairs(cells)do
  local xx,yy=x+q.x,y+q.y
  for _,d in ipairs({{-1,0},{1,0},{0,-1},{0,1}})do
   if not occupied[(q.x+d[1])..','..(q.y+d[2])]then
    guidePatch(s,root,'CellEdge',(xx+d[1]*.5)*W.cell,(yy+d[2]*.5)*W.cell,
     d[1]~=0 and .055 or W.cell,d[2]~=0 and .055 or W.cell,material)
   end
  end
 end
 N.EntranceGuide(s,root,p,x,y,material)
end
function N.EntranceGuide(s,root,p,x,y,material)
 if p.kind~='build'then return end
 local candidate={type=p.value,x=x,y=y}
 local nav=s.native and require('sim.Navigation')or nil
 local entry=nav and nav.Entrance(s.native.authority,candidate)or C.Layout(candidate).door
 local xx,yy=entry.x,entry.y
 if not nav then xx,yy=x+xx,y+yy end
 guidePatch(s,root,'EntranceConnection',xx*W.cell,yy*W.cell,W.cell*.72,W.cell*.72,material)
 A.EntranceFlag(root,{xx*W.cell+.48,W.Ground(s.world,xx*W.cell+.48,yy*W.cell),yy*W.cell},p.valid)
 p.entrance={x=xx,y=yy}
end
function N.Command(s,kind,args)
 local okay,why,result
 if s.native and(kind=='moveTroops'or kind=='stopTroops')then
  local copy={};for key,value in pairs(args or{})do copy[key]=value end
  if copy.unitIds then copy.unitIds=N.SelectedTroops(s,copy.unitIds)end
  args=copy
 end
 if s.native then okay,why,result=require('scheme1.NativeSession').Command(s.native,kind,args)
 else okay,why,result=G.Command(s.world,kind,args) end
 s.message=why or(okay and'已执行'or'无法执行')
 s.messageUntil=s.world.tick+60
 s.visualDirty=true;s.rosterDirty=true;s.placementKey=nil
 return okay,why,result
end
function N.Place(s,x,y)
 local p=s.placement;if not p then return false end
 if p.kind=='armyPoint'then
  local okay,why=N.SourceCommand(s,{kind=p.value.order,unitIds=p.value.unitIds,x=x,y=y})
  s.message=okay and'军令已下达。'or require('ui.Labels').Translate(why)
  s.messageUntil=s.world.tick+60;s.visualDirty=true
  if okay or #N.SelectedTroops(s,p.value.unitIds)==0 then N.Cancel(s)end
  return okay,why
 end
 N.Preview(s,x,y)
 local args={x=x,y=y}
 if p.kind=='moveTroops'then args.unitIds=p.value
 elseif p.kind=='build'then args.buildingType=p.value
 elseif p.kind=='road'then args.erase=p.value=='erase'
 else args.fieldKind=p.value end
 local okay,why,result=N.Command(s,p.kind,args)
 if not okay and p.kind=='moveTroops'and #N.SelectedTroops(s,p.value)==0 then N.Cancel(s)end
 if okay then
  s.message=p.kind=='moveTroops'and'已下达移动命令'or p.kind=='build'and'已安排建房，等待营造匠与建材'or p.kind=='road'and'已安排道路施工'or'已规划田地'
  if p.kind=='moveTroops'then N.Cancel(s)end
  if p.kind=='build'then s.selectedId=result and result.id or s.selectedId;N.Cancel(s)end
 end
 return okay,why,result
end
function N.Action(s,kind,value)
 if not s.world.normalVersion then return false end
 if s.native and kind=='selectArmy'then
  N.Cancel(s);s.selectedTroops=N.SelectedTroops(s,value)
 elseif s.native and kind=='placeArmy'then
  local ids=N.SelectedTroops(s)
  local okay,why=require('scheme1.ArmyOrders').Selection(s.native.authority,ids)
  if not okay then s.message=why else N.Begin(s,'moveTroops',ids);s.message='点击地图选择行军目的地'end
 elseif s.native and kind=='stopArmy'then
  N.Cancel(s);N.Command(s,'stopTroops',{unitIds=N.SelectedTroops(s)})
 elseif kind=='placeBuilding'then N.Begin(s,'build',value)
 elseif kind=='placeRoad'then N.Begin(s,'road',value)
 elseif kind=='placeField'then N.Begin(s,'field',value)
 elseif kind=='cancelPlacement'then N.Cancel(s);s.message='已取消选址'
 elseif kind=='confirmRoadPlan'then N.FinishStroke(s)
 elseif kind=='undoRoadPlan'then N.UndoStroke(s)
 elseif kind=='cancelRoadPlan'then N.Cancel(s);s.message='已取消规划'
 elseif kind=='recruit'then
  local order=type(value)=='table'and value or{unitType=value}
  local count=math.max(1,math.min(20,math.floor(order.count or 1)));local completed=0
  for _=1,count do
   local ok=N.Command(s,'recruit',{unitType=order.unitType,buildingId=order.buildingId})
   if not ok then break end;completed=completed+1
  end
  if completed==count then s.message='已安排 '..count..' 名'..(require('ui.Labels').units[order.unitType]or'工人')..'培训'end
 elseif kind=='cancelRecruit'then N.Command(s,'cancelRecruit',value)
 elseif kind=='toggleBuilding'then N.Command(s,'toggleBuilding',{buildingId=s.selectedId})
 elseif kind=='nextRecipe'then
  local b=s.world.buildings[s.selectedId];local recipes=b and C.buildings[b.type].recipes
  if recipes and #recipes>0 then N.Command(s,'recipe',{buildingId=b.id,recipeIndex=(b.recipeIndex or 1)%#recipes+1})end
 elseif kind=='trainTroop'then N.Command(s,'train',{troopType=value})
 elseif kind=='orderRecipe'then N.Command(s,'recipe',value)
 elseif kind=='stockTarget' and s.native then N.Command(s,'stockTarget',value)
 elseif kind=='sell' or kind=='buy'then N.Command(s,kind,value)
 elseif kind=='exchange'then N.Command(s,'exchange',{})
 else return false end
 return true
end
return N

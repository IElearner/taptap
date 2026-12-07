-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
local G=assert(loadfile('Tools/graphics_recording.lua'))();__mk_graphics=G
local host=assert(loadfile('Tools/frontend_adapter.lua'))();assert(loadfile('Tools/interface_adapter.lua'))()(host)
local N=require('scheme1.NativeSession');local Codec=require('platform.Codec');local W=require('scheme1.World')
local s=N.New{mode='peace',difficulty='normal',seed=17};local state={native=s,world=s.view,buildings={}}
for id,b in pairs(state.world.buildings)do state.buildings[id]={building=b,definition=W.Definition(b)}end
host.StartTown(state,1280,960,1)
local function decode(bytes)
 assert(bytes:sub(1,4)=='MKG2');local count,at=string.unpack('<I4',bytes,5);local result={}
 local function text()local n;n,at=string.unpack('<I4',bytes,at);local value=bytes:sub(at,at+n-1);at=at+n;return value end
 for _=1,count do
  local name=text();assert(not result[name],'Repeated drawable key: '..name)
  local flags,groups;flags,groups,at=string.unpack('<I4I4',bytes,at);local row={enabled=flags%2==1,groups={}};result[name]=row
  for _=1,groups do local material=text();local n;n,at=string.unpack('<I4',bytes,at);row.groups[#row.groups+1]={material=cjson.decode(material),count=n,vertices=bytes:sub(at,at+n*64-1)};at=at+n*64 end
 end
 assert(at==#bytes+1);return result
end
local function position(kind,value)
 for y=1,s.authority.height do for x=1,s.authority.width do if N.Preview(s,{kind=kind,value=value},x,y)then return x,y end end end
end
host.TownAction('placeBuilding','htWoodcutters');local x,y=position('build','htWoodcutters');host.TownPointer('preview',x,y)
local rows=decode(host.TownGeometry());local edges,flag,pole=0,0,0
for key,row in pairs(rows)do if row.enabled then
 if key:find('CellEdge',1,true)then edges=edges+1;assert(row.groups[1].count==6)end
 if key:find('FlagCloth',1,true)then flag=flag+1;assert(row.groups[1].count==12)end
 if key:find('FlagPole',1,true)then pole=pole+1;assert(row.groups[1].count==36)end
end end
assert(edges>4 and flag==1 and pole==1,'Full footprint edges and entrance flag must all survive export')
assert(#G.InteractionGeometry()==8,'Stable previews must emit no duplicate geometry')
host.TownAction('cancelPlacement');for _,row in pairs(decode(host.TownGeometry()))do assert(not row.enabled)end
-- Roads have same-named RoadPlan nodes; every staged cell must remain visible.
host.TownAction('placeRoad','stone');x,y=position('road','stone');host.TownPointer('startStroke',x,y);host.TownPointer('extendStroke',x+1,y);host.TownPointer('endStroke')
local path=state.roadStroke.cells[2].node.path
local first=decode(host.TownGeometry());local count=0
for name,row in pairs(first)do if row.enabled and name:find('RoadPlan',1,true)then count=count+1;assert(row.groups[1].count==6)end end
assert(count==2,'Every staged road cell must have its own render key')
host.TownAction('undoRoadPlan');local removed=decode(host.TownGeometry());assert(removed[path]and not removed[path].enabled)
-- The erase tool uses the original four red/green cell edges, not a new UX.
host.TownAction('placeRoad','erase');host.TownPointer('preview',-10,-10)
local erase=decode(host.TownGeometry());local red=0
for name,row in pairs(erase)do if row.enabled then local c=row.groups[1].material.parameters.MatDiffColor;if c and c[1]>.8 and c[2]<.3 then red=red+1 end end end
assert(red==4)
local okay,errors=N.Check(s);assert(okay,table.concat(errors,'; '))
print('Original interaction geometry PASS: all footprint edges unique, full entrance flag, unchanged delta, cancellation/undo disabled geometry, original red erase preview; authority integrity')

-- SPDX-License-Identifier: AGPL-3.0-only
-- Calls the frozen MeadowTufts/RiverMeadow modules with the actual terrain,
-- paving, parcel and original Environment tree/occupancy state. No new plants.
local M={};local data;local current;local pending={}
local Tufts=require('scheme1.MeadowTufts');local River=require('scheme1.RiverMeadow');local Resources=require('scheme1.ViewResources')
local function copy(t)local row={};for k,v in pairs(t or{})do row[k]=v end;return row end
local function textFile(raw)local f={};function f:ReadString()return raw end;function f:Close()end;return f end
local function scoped(fn)
 local get,file,existing,async,count=cache.GetResource,cache.GetFile,cache.GetExistingResource,cache.GetResourceAsync,cache.GetNumBackgroundLoadResources
 local function resource(_,kind,path)
  assert(data.files[path]or(kind=='Material'and data.materials[path]),'Unprepared original meadow resource '..kind..':'..path)
  local key=kind..':'..path;local value=current.resources[key]
  if not value then value=assert(get(cache,kind,path),'Original meadow input unavailable '..path);current.resources[key]=value end
  return value
 end
 cache.GetResource=resource;cache.GetExistingResource=resource
 cache.GetResourceAsync=function(self,kind,path,done)done(resource(self,kind,path));return true end
 cache.GetNumBackgroundLoadResources=function()return 0 end
 cache.GetFile=function(self,path)local raw=data.textFiles[path];if raw then return textFile(raw)end;return file(self,path)end
 local result={pcall(fn)};cache.GetResource,cache.GetFile,cache.GetExistingResource,cache.GetResourceAsync,cache.GetNumBackgroundLoadResources=get,file,existing,async,count
 if not result[1]then error(result[2],0)end;return table.unpack(result,2)
end
function M.Configure(value)data=assert(value);assert(data.textFiles['river-meadow-v2/forms.json']);current=nil;pending={}end
local function rootFor(terrain)
 -- Reuse G's actual recorder Node/CustomGeometry implementation, in an
 -- independent tree/namespace. It is never added to G's terrain publication.
 return setmetatable({path='OriginalNearMeadow',children={},geometry={},enabled=true,position=Vector3(),scale=Vector3(1,1,1),rotation=Quaternion()},getmetatable(terrain.scene))
end
local function visit(root,fn)fn(root);for _,n in ipairs(root.children)do visit(n,fn)end end
local function accumulate(delta)
 assert(delta:sub(1,4)=='MKG2');local count,at=string.unpack('<I4',delta,5)
 for _=1,count do
  local first=at;local length;length,at=string.unpack('<I4',delta,at);local key=delta:sub(at,at+length-1);at=at+length
  assert(key:sub(1,#'OriginalNearMeadow/')=='OriginalNearMeadow/','Meadow geometry namespace escaped')
  local flags,groups;flags,groups,at=string.unpack('<I4I4',delta,at)
  for _=1,groups do
   length,at=string.unpack('<I4',delta,at);at=at+length
   local vertices;vertices,at=string.unpack('<I4',delta,at);at=at+vertices*64;assert(at<=#delta+1,'Truncated meadow vertex data')
  end
  pending[key]=delta:sub(first,at-1)
 end
 assert(at==#delta+1,'Trailing meadow geometry data')
end
function M.Frame(state,terrain,foliage,graphicsRecorder)
 assert(data,'Configure original meadow files first');assert(terrain and foliage,'Render original terrain and environment instances before meadow')
 local original=foliage.world;local projection=getmetatable(original)
 assert(terrain.world==state.world and(original==state.world or(projection and projection.__index==state.world)),'Original meadow environment belongs to another world')
 assert(foliage.meadowOccupied and foliage.treeWork and terrain.clip and terrain.roads,'Original environment occupancy/tree/paving/parcel state missing')
 if not current or current.world~=state.world then pending={};current={world=state.world,scene=rootFor(terrain),viewResources=Resources.New(),resources={}}end
 local e=current.environment
 if not e then e={scene=current.scene};current.environment=e end
 -- Fields are identities from the existing original views, never copies of
 -- terrain decisions, reservation rules, road masks or tree placement.
 e.world=state.world;e.heights=terrain.heights;e.terrainMaterials=terrain.terrainMaterials;e.waterY=terrain.waterY;e.relief=terrain.relief
 e.atmosphereStyle=foliage.atmosphereStyle;e.riverMeadowV2=foliage.riverMeadowV2;e.waterV2=terrain.waterV2
 e.meadowOccupied=foliage.meadowOccupied;e.treeWork=foliage.treeWork;e.parcelClip=terrain.clip;e.stoneRoads=terrain.roads
 local s=copy(state);s.environment=e;s.viewResources=current.viewResources
 return scoped(function()
  -- Scene.updateView order: both decorators run even when poses are reusable.
  Tufts.Update(s);River.Update(s);local loading=Resources.Pump(s.viewResources,s.cameraMoving)
  accumulate(graphicsRecorder.InteractionGeometry(current.scene))
  local materials={}
  if e.tuftMaterial then materials[e.tuftMaterial.path]={parameters=copy(e.tuftMaterial.parameters)}end
  for _,material in ipairs(e.riverMaterials or{})do materials[material.path]={parameters=copy(material.parameters)}end
  local tufts,stands,ribbons,panels=0,0,0,0
  for _,c in pairs(e.tuftChunks or{})do tufts=tufts+1;stands=stands+(c.count or 0);ribbons=ribbons+(c.ribbons or 0);panels=panels+(c.panels or 0)end
  return{materials=materials,audit={tuftChunks=tufts,stands=stands,ribbons=ribbons,panels=panels,fade=e.tuftFade or 0,river=River.Sample(e),loading=loading,sourceOrder={'MeadowTufts.Update','RiverMeadow.Update','ViewResources.Pump'}}}
 end)
end
function M.Geometry()local keys={};for key in pairs(pending)do keys[#keys+1]=key end;table.sort(keys);local rows={};for _,key in ipairs(keys)do rows[#rows+1]=pending[key]end;pending={};return'MKG2'..string.pack('<I4',#rows)..table.concat(rows)end
-- For renderer recreation only. Keep source chunk budgets/history and authority;
-- republish every surviving chunk because the new renderer has no mesh history.
function M.Reset()
 if current then visit(current.scene,function(n)n.exportTransform=nil;for _,g in ipairs(n.geometry)do g.dirty=true;g.publishedEnabled=nil end end)end
 pending={}
end
function M.State()return current and current.environment end
return M

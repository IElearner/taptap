-- SPDX-License-Identifier: AGPL-3.0-only
-- Tiny read-only buffer bridge for the frozen AtmosphereBuildings.innLantern.
-- That original function chooses all index runs; no triangles/vertices are invented.
local M={};local modelKey='@OriginalNight/InnLantern';local originalPath='scheme1-v5/buildings/htInn/Meshes/FlameLantern.mdl'
function M.WithBuffers(SDK,data,fn)
 local reference=SDK.Reference('Model',originalPath);local oldGeometry,oldCenter,oldBounds=reference.GetGeometry,reference.GetGeometryCenter,reference.boundingBox
 local originalModel,originalGeometry,originalIndex,originalBuffer=Model,Geometry,IndexBuffer,VectorBuffer
 local native=assert(data.inn);local sourceIndices=native.indices
 local function buffer(values)
  return{values=values or{},cursor=0,Seek=function(self,at)assert(at%2==0);self.cursor=at//2 end,
   ReadUShort=function(self)self.cursor=self.cursor+1;return assert(self.values[self.cursor])end,
   WriteUShort=function(self,value)self.values[#self.values+1]=value end}
 end
 local sourceBuffer={indexSize=native.indexSize,GetData=function()return buffer(sourceIndices)end}
 local whole={indexCount=native.indexCount,indexStart=native.indexStart,vertexStart=native.vertexStart,vertexCount=native.vertexCount,numVertexBuffers=native.numVertexBuffers,primitiveType=native.primitiveType,
  GetIndexBuffer=function()return sourceBuffer end,GetVertexBuffer=function(_,index)return{originalModel=originalPath,index=index}end}
 reference.GetGeometry=function(_,geometry,lod)assert(geometry==0 and lod==0);return whole end
 reference.GetGeometryCenter=function(_,geometry)assert(geometry==0);return native.center end;reference.boundingBox=native.bounds
 VectorBuffer=function()return buffer()end
 IndexBuffer=function()return{SetSize=function(self,count,large,dynamic)assert(count==180 and not large and not dynamic);self.count=count;return true end,SetData=function(self,bytes)assert(#bytes.values==self.count);self.indices=bytes.values;return true end}end
 Geometry=function()return{SetNumVertexBuffers=function(self,count)self.numVertexBuffers=count;return true end,
  SetVertexBuffer=function(self,index,source)self.streams=self.streams or{};self.streams[index+1]=source;return true end,
  SetIndexBuffer=function(self,indices)self.indices=indices end,
  SetDrawRange=function(self,primitive,start,count,vstart,vcount)self.primitive=primitive;self.first=start;self.count=count;self.vertexStart=vstart;self.vertexCount=vcount;return true end}end
 Model=function()return{name=modelKey,path=modelKey,SetNumGeometries=function(self,count)self.numGeometries=count;self.geometries={}end,
  SetBoundingBox=function(self,bounds)self.boundingBox=bounds end,
  SetGeometry=function(self,index,lod,geometry)assert(lod==0);self.geometries[index+1]=geometry;return true end,
  SetGeometryCenter=function(self,index,center)self.centers=self.centers or{};self.centers[index+1]=center;return true end}end
 local result={pcall(fn)};reference.GetGeometry,reference.GetGeometryCenter,reference.boundingBox=oldGeometry,oldCenter,oldBounds
 Model,Geometry,IndexBuffer,VectorBuffer=originalModel,originalGeometry,originalIndex,originalBuffer
 if not result[1]then error(result[2],0)end;return table.unpack(result,2)
end
M.ModelKey=modelKey;M.SourcePath=originalPath
return M

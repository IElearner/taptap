-- SPDX-License-Identifier: AGPL-3.0-only
-- Rest/dining/military/worker/cargo decisions follow frozen SkinnedActors.Update.
-- Military add selection is retained; bow-body/string setup runs once after real bones.
local M=require('scheme1.SkinnedActors')
local A=require('scheme1.Assets')
local Stations=require('scheme1.CastStations')
local function upvalue(fn,key)
 for i=1,100 do local name,value=debug.getupvalue(fn,i);if name==key then return value end;if not name then break end end
 error('Frozen attachment contract changed: '..key)
end
local fieldAction=upvalue(M.Update,'fieldAction')
local held=upvalue(M.Update,'held')
local fraction=upvalue(M.CargoRotation,'carriedFraction')
local function xyz(p)return{p.x,p.y,p.z}end
local function xyzw(p)return p and{p.x,p.y,p.z,p.w}or nil end
local function add(a,key,name,bone,grip,scale,item,localRotation,authored)
 if not name or not bone then return end
 assert(A.PropDefinition(name),'Missing original prop '..name)
 assert(a.definition.sockets[bone],'Missing original socket '..bone)
 local correction=a.definition.sockets[bone].nativeCorrectionXYZW or{0,0,0,1}
 if type(scale)~='table'then scale={scale or 1,scale or 1,scale or 1}end
 a.recordedAttachments[key]={key=key,prop=name,socket=bone,correction=correction,grip=grip or{0,0,0},scale=scale,
  localRotation=xyzw(localRotation),authored=authored==true,SourceNodeKey=item and item.tool and item.tool.key,rootBlend=key=='cargo'and not authored and a.pose.carry=='wtTrunk'and fraction(a.pose)or 0}
end
local function prop(a,key,name)
 local record={key=key,prop=name,world=true};a.recordedAttachments[key]=record
 return setmetatable({SetEnabled=function()end,SetDeepEnabled=function()end,ResetDeepEnabled=function()end}, {__newindex=function(_,property,value)
  if property=='worldPosition'then record.position=xyz(value)
  elseif property=='worldScale'then record.scale=xyz(value)
  elseif property=='worldRotation'then record.rotation=xyzw(value)
  elseif property~='enabled'then error('Unmapped world prop property '..property)end
 end})
end
return function(a,s,d,clip,sockets)
 a.pose=s;a.recordedAttachments={}
 if s.visible==false then M.ReleaseDining(a);return a.recordedAttachments end
 if a.diningSetting and(s.mode~='dine'or s.diningItem~=a.diningSetting)then M.ReleaseDining(a)end

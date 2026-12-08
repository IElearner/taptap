-- SPDX-License-Identifier: AGPL-3.0-only
local nativeFloat32=rawget(_G,'__mk_float32');if type(nativeFloat32)~='function'then nativeFloat32=nil end
-- Float32 vector/quaternion command-host math, with Urho's Z-X-Y Euler order.
local function f(v)return(string.unpack('<f',string.pack('<f',v or 0)))end
if nativeFloat32 then f=function(v)return nativeFloat32(v or 0)end end
local V={};local v
V.__index=function(self,key)
 if key=='length'then return self:Length()end
 if key=='normalized'then
  local lengthSquared=self:DotProduct(self)
  if math.abs(f(lengthSquared-1))<.000001 or lengthSquared<=0 then return v(self.x,self.y,self.z)end
  local inverse=f(1/f(math.sqrt(lengthSquared)))
  return v(self.x*inverse,self.y*inverse,self.z*inverse)
 end
 return V[key]
end
v=function(x,y,z)return setmetatable({x=f(x),y=f(y),z=f(z)},V)end
function V:DotProduct(other)return f(f(f(self.x*other.x)+f(self.y*other.y))+f(self.z*other.z))end
function V:CrossProduct(other)return v(f(self.y*other.z)-f(self.z*other.y),f(self.z*other.x)-f(self.x*other.z),f(self.x*other.y)-f(self.y*other.x))end
function V:Length()return f(math.sqrt(self:DotProduct(self)))end
function V:Normalized()
 local n=f(f(f(self.x*self.x)+f(self.y*self.y))+f(self.z*self.z));if n<=0 then return v(0,0,0)end
 local inverse=f(1/math.sqrt(n));return v(self.x*inverse,self.y*inverse,self.z*inverse)
end
V.__add=function(a,b)return v(a.x+b.x,a.y+b.y,a.z+b.z)end
V.__sub=function(a,b)return v(a.x-b.x,a.y-b.y,a.z-b.z)end
V.__mul=function(a,b)if type(a)=='number'then a,b=b,a end;assert(type(b)=='number');return v(a.x*b,a.y*b,a.z*b)end
V.__div=function(a,b)return v(a.x/b,a.y/b,a.z/b)end
V.__unm=function(a)return v(-a.x,-a.y,-a.z)end
Vector3=setmetatable({UP=v(0,1,0),RIGHT=v(1,0,0),FORWARD=v(0,0,1)},{__call=function(_,...)return v(...)end})
local Q={};Q.__index=Q
local function q(x,y,z,w)return setmetatable({x=f(x),y=f(y),z=f(z),w=f(w)},Q)end
function Q:Inverse()
 local n=self.x*self.x+self.y*self.y+self.z*self.z+self.w*self.w
 assert(n>0,'Invalid zero quaternion');return q(-self.x/n,-self.y/n,-self.z/n,self.w/n)
end
function Q:Slerp(other,t)
 local dot=self.x*other.x+self.y*other.y+self.z*other.z+self.w*other.w
 local sign=dot<0 and -1 or 1;dot=math.min(1,math.abs(dot))
 local left,right=1-t,t
 if dot<1-.000001 then local angle=math.acos(dot);local inverse=1/math.sin(angle);left=math.sin((1-t)*angle)*inverse;right=math.sin(t*angle)*inverse end
 right=right*sign
 return q(left*self.x+right*other.x,left*self.y+right*other.y,left*self.z+right*other.z,left*self.w+right*other.w)
end
Q.__mul=function(a,b)
 if b.w==nil then
  local x,y,z=a.x,a.y,a.z
  local cx=f(y*b.z-z*b.y);local cy=f(z*b.x-x*b.z);local cz=f(x*b.y-y*b.x)
  local dx=f(y*cz-z*cy);local dy=f(z*cx-x*cz);local dz=f(x*cy-y*cx)
  return v(b.x+2*f(a.w*cx+dx),b.y+2*f(a.w*cy+dy),b.z+2*f(a.w*cz+dz))
 end
 return q(a.w*b.x+a.x*b.w+a.y*b.z-a.z*b.y,a.w*b.y+a.y*b.w+a.z*b.x-a.x*b.z,
  a.w*b.z+a.z*b.w+a.x*b.y-a.y*b.x,a.w*b.w-a.x*b.x-a.y*b.y-a.z*b.z)
end
Quaternion=function(x,y,z,w)
 if w~=nil then return q(y,z,w,x)end
 if x==nil then return q(0,0,0,1)end
 local half=f(math.pi/360)
 -- Urho3D Quaternion::FromRotationTo (Math/Quaternion.cpp), float32 operations.
 if type(x)=='table'and type(y)=='table'then
  local start,finish=x.normalized,y.normalized;local dot=start:DotProduct(finish)
  if dot>f(-1+.000001)then
   local cross=start:CrossProduct(finish);local size=f(math.sqrt(f(f(1+dot)*2)));local inverse=f(1/size)
   return q(cross.x*inverse,cross.y*inverse,cross.z*inverse,f(.5*size))
  end
  local axis=Vector3.RIGHT:CrossProduct(start)
  if axis.length<.000001 then axis=Vector3.UP:CrossProduct(start)end
  return Quaternion(180,axis)
 end
 if type(y)=='table'then
  local axis=y:Normalized();local angle=f(f(x)*half);local s=f(math.sin(angle));return q(axis.x*s,axis.y*s,axis.z*s,f(math.cos(angle)))
 end
 local ax,ay,az=f(f(x)*half),f(f(y)*half),f(f(z)*half)
 local sx,cx,sy,cy,sz,cz=f(math.sin(ax)),f(math.cos(ax)),f(math.sin(ay)),f(math.cos(ay)),f(math.sin(az)),f(math.cos(az))
 return q(cy*sx*cz+sy*cx*sz,sy*cx*cz-cy*sx*sz,cy*cx*sz-sy*sx*cz,cy*cx*cz+sy*sx*sz)
end
return {Vector=v,Quaternion=q}

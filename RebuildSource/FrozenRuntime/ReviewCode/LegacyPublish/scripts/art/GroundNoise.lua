-- World-space variation independent of logical terrain cells and camera.
local N={}
function N.Hash(seed,x,y,salt)
 local h=((seed or 1)~(x*374761393)~(y*668265263)~((salt or 0)*1442695041))&0xffffffff
 h=((h~(h>>13))*1274126177)&0xffffffff
 return(h~(h>>16))&0xffffffff
end
function N.Value(seed,x,y,scale,salt)
 local xx,yy=x/scale,y/scale;local ix,iy=math.floor(xx),math.floor(yy);local a,b=xx-ix,yy-iy
 a=a*a*(3-2*a);b=b*b*(3-2*b)
 local function v(dx,dy)return N.Hash(seed,ix+dx,iy+dy,salt)/4294967295 end
 local top=v(0,0)*(1-a)+v(1,0)*a;local bottom=v(0,1)*(1-a)+v(1,1)*a
 return top*(1-b)+bottom*b
end
return N

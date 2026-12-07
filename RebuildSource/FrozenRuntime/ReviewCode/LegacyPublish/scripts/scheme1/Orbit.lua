-- Camera math stays independent of the engine and the simulation clock.
local O={}
-- Modest front angles preserve facade and face readability at both front stops.
O.defaultYaw=30
O.defaultPitch=32
O.stops={0,30,90,150,180,210,270,330}
O.names={'正面','左前','左侧','左后','背面','右后','右侧','右前'}
function O.StopIndex(yaw)
 local best,gap=1,math.huge
 for i,angle in ipairs(O.stops)do
  local d=math.abs(((yaw-angle+180)%360)-180)
  if d<gap then best,gap=i,d end
 end
 return best
end
function O.Step(yaw,delta)return O.stops[(O.StopIndex(yaw)-1+(delta or 1))%#O.stops+1]end
function O.Name(yaw)return O.names[O.StopIndex(yaw)]end
function O.Clamp(value,low,high)return math.max(low,math.min(high,value))end
function O.Angles(yaw,pitch)return(yaw or 0)%360,O.Clamp(pitch or 45,25,75)end
function O.Basis(yaw,pitch)
 local y,p=math.rad(yaw),math.rad(pitch)
 local sy,cy,sp,cp=math.sin(y),math.cos(y),math.sin(p),math.cos(p)
 return{-cy,0,sy},{-sp*sy,cp,-sp*cy},{cp*sy,sp,cp*cy}
end
function O.Dot(a,b)return a[1]*b[1]+a[2]*b[2]+a[3]*b[3]end
function O.Frame(focus,yaw,pitch,span,side,height)
 local right,up,back=O.Basis(yaw,pitch)
 local offset=(side or 0)*.5*span/math.max(1,height)
 local target={focus[1]+right[1]*offset,focus[2],focus[3]+right[3]*offset}
 local radius=math.sqrt(2)*math.max(25,span*1.4)
 return{right=right,up=up,back=back,target=target,radius=radius,
  eye={target[1]+back[1]*radius,target[2]+back[2]*radius,target[3]+back[3]*radius}}
end
function O.Project(point,frame)
 local delta={point[1]-frame.target[1],point[2]-frame.target[2],point[3]-frame.target[3]}
 return O.Dot(delta,frame.right),O.Dot(delta,frame.up)
end
function O.InView(point,frame,span,aspect,radius)
 local x,y=O.Project(point,frame)
 return math.abs(x)<=span*aspect*.5+radius and math.abs(y)<=span*.5+radius
end
function O.Fit(bounds,yaw,pitch,aspect)
 local center={};for i=1,3 do center[i]=(bounds.min[i]+bounds.max[i])*.5 end
 local right,up=O.Basis(yaw,pitch)
 local minX,maxX,minY,maxY=math.huge,-math.huge,math.huge,-math.huge
 for _,x in ipairs({bounds.min[1],bounds.max[1]})do
  for _,y in ipairs({bounds.min[2],bounds.max[2]})do
   for _,z in ipairs({bounds.min[3],bounds.max[3]})do
    local delta={x-center[1],y-center[2],z-center[3]}
    local u,v=O.Dot(delta,right),O.Dot(delta,up)
    minX,maxX=math.min(minX,u),math.max(maxX,u);minY,maxY=math.min(minY,v),math.max(maxY,v)
   end
  end
 end
 return center,math.max(6,maxY-minY+2.2,(maxX-minX+2.2)/math.max(.4,aspect))
end
-- Both fingers are sampled together once per frame, avoiding event-order wobble.
function O.Gesture(before,after,dpr)
 local ax,ay=before[3]-before[1],before[4]-before[2]
 local bx,by=after[3]-after[1],after[4]-after[2]
 local oldDistance,newDistance=math.sqrt(ax*ax+ay*ay),math.sqrt(bx*bx+by*by)
 if math.min(oldDistance,newDistance)<12*math.max(.5,dpr)then return nil end
 local twist=(math.deg(math.atan(by,bx)-math.atan(ay,ax))+180)%360-180
 local vertical=(after[2]+after[4]-before[2]-before[4])*.5/math.max(.5,dpr)
 return{yaw=-twist,pitch=-vertical*.20,zoom=O.Clamp(oldDistance/newDistance,.5,2)}
end
return O

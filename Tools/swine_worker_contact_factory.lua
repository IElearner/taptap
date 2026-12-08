-- Display-only original contact corridor; all source pose curves/events retained.
return function(Base)
 local A=require('scheme1.Assets');local M={};for k,v in pairs(Base)do M[k]=v end
 M.WorkerStation={southOffset=.25,sideSpeed=.75,raiseSeconds=.65,lowerSeconds=.65}
 function M.Apply(view,b,time,far)
  if not b or b.type~='htSwine'then return Base.Apply(view,b,time,far)end
  local s=Base.Apply(view,b,time,far);local o=s and s.owner;local offset=0
  if o and o.pose and o.stage~='route'then
   if o.stage=='raise'then offset=math.min(.25,.75*o.elapsed)
   elseif o.stage=='lower'then offset=math.min(.25,.75*math.max(0,.65-o.elapsed))
   else offset=.25 end
   local near=view.animals and view.animals[o.i];local low=view.distantAnimals and view.distantAnimals[o.i]
   if near then local p=near.root.position;A.SetTransform(near.root,Vector3(p.x,p.y,p.z+offset))end
   if low then local p=low.position;A.SetTransform(low,Vector3(p.x,p.y,p.z+offset))end
  end
  view.safeSwineWorkerStation={owner=o and o.i,stage=o and o.stage,offset=offset}
  return s
 end
 return M
end

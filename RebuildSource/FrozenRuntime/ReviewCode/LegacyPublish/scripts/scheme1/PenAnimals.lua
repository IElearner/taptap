local A=require('scheme1.Assets')
local AnimalModels=require('scheme1.AnimalModels')
local PenAnimals={}
local legNames={'LegFrontL','LegFrontR','LegHindL','LegHindR'}

local function showFeed(view,scene,amount)
 if view.shownPenFeed==amount then return end
 view.shownPenFeed=amount
 if not view.penFeed and amount>0 then
  view.penFeed={}
  -- Five overlapping authored granular heaps cover the long, narrow bed.
  -- Inner faces are x -2.57/-2.11, lower bed .34, side rail .77.
  for i=1,5 do
   local heap=A.Prop(scene,'troughFeed',view.container)
   heap.position=Vector3(-2.34,.341,-1.74+(i-1)*.38)
   view.penFeed[i]=heap
  end
 end
 for _,heap in ipairs(view.penFeed or {}) do
  A.SetCompositeEnabled(heap,amount>0)
  if amount>0 then heap.scale=Vector3(.86+.22*amount,7.35*amount,1.06+.32*amount) end
 end
end

local function ensureNodes(view,scene,i,anchor)
 local low=view.distantAnimals[i]
 if not low then
  local definition=AnimalModels.Pen('pig')
  low=view.container:CreateChild('Distant-pig'..i,LOCAL)
  local model=low:CreateComponent('StaticModel')
  model.model=assert(cache:GetResource('Model',definition.lodModel))
  model.material=assert(cache:GetResource('Material',definition.lodMaterial))
  model.castShadows=false
  view.distantAnimals[i]=low
 end
 local animal=view.animals[i]
 if not animal and view.nearLoaded then
  local root=A.Prefab(scene,AnimalModels.Pen('pig').prefab,view.detail,'pig'..i)
  animal={root=root,head=root:GetChild('Head',true),at=anchor}
  view.animals[i]=animal
 end
 return low,animal
end

local function mix(previous,current,alpha)
 return previous and previous+(current-previous)*alpha or current
end

function PenAnimals.Update(view,scene,b,time,far,paused)
 if b.type~='htSwine' then return end
 -- Scene's clock is tick/10 + the fixed-step accumulator in seconds.
 local alpha=paused and 1 or ((time*10+.0000001)%1)
 local amount=mix(b.previousTroughFeed,b.troughFeed or 0,alpha)
 showFeed(view,scene,amount)
 for i,anchor in ipairs(view.definition.anchors.animals) do
  local pig=b.beasts and b.beasts[i]
  if pig or view.distantAnimals[i] then
   local low,animal=ensureNodes(view,scene,i,anchor)
   local alive=pig and not pig.removed and not pig.empty and pig.alive~=false
   A.SetEnabled(low,not not (far and alive))
   if animal then A.SetCompositeEnabled(animal.root,not not (not far and alive)) end
   if alive then
    local p=pig.pen
    local x,z,yaw=anchor[1],anchor[3],i%2==0 and 90 or -90
    local stride,eat=0,0
    if p then
     x=mix(p.previousX,p.x,alpha);z=mix(p.previousZ,p.z,alpha)
     local old=p.previousYaw or p.yaw
     yaw=old+((p.yaw-old+180)%360-180)*alpha
     local phase=mix(p.previousStride,p.stride or 0,alpha)
     local moving=p.mode=='approach' or p.mode=='roam'
     stride=moving and math.sin(phase) or 0
     eat=mix(p.previousMode=='eat' and 1 or 0,p.mode=='eat' and 1 or 0,alpha)
    end
    local size=.93+math.min(3,pig.age or 0)*.085
    -- Raise the forequarters around the hind feet to reach over the trough lip.
    local height=anchor[2]+eat*size*.19+.014*math.abs(stride)
    local rotation=Quaternion(0,yaw,0)*Quaternion(-32*eat,0,0)
    local node=far and low or animal and animal.root
    A.SetTransform(node,Vector3(x,height,z),rotation,Vector3(size,size,size))
    if animal and not far then
     if animal.head then
      local nod=eat*(18+9*math.sin(time*8+i))+(1-eat)*stride*4
      A.SetTransform(animal.head,nil,Quaternion(nod,0,0))
     end
     if not animal.penLegs then
      animal.penLegs={}
      for j,name in ipairs(legNames) do animal.penLegs[j]=animal.root:GetChild(name,true) end
     end
     for j,leg in pairs(animal.penLegs) do
      local phase=(j==1 or j==4) and 1 or -1
      local pitch=eat*(j<=2 and -36 or 31)+(1-eat)*stride*phase*24
      A.SetTransform(leg,nil,Quaternion(pitch,0,0))
     end
    end
   end
  end
 end
end
return PenAnimals

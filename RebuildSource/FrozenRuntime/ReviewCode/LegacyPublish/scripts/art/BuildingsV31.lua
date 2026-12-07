-- Registered components all originate in ONE master. Reassembly is pixel-exact.
-- This renders the architectural review; it does not invent production events.
local Data=require('data.BuildingsV31')
local Space=require('reborn.Space')
local P=require('art.Draw')
local Art={}
function Art.Applies(b)return(b.geometryVersion==31 or b.geometryVersion==32)and Data.buildings[b.type]~=nil end
function Art.Items(b)
 local height=b.geometryVersion==32 and require('data.BuildingTownV32').layouts[b.type].height or Data.buildings[b.type].footprint[2]
 return {{kind='building',entity=b,layer='design31',depth=b.y+height-.48}}
end
local function actor(view,role,x,y,z,aperture)
 if aperture then nvgSave(view.vg);nvgIntersectScissor(view.vg,aperture[1],aperture[2],aperture[3],aperture[4])end
 local image=P.Image(view,'art/people-clarity-v14/'..role..'-idle.png')
 local left,top=x-32*z,y-56*z
 nvgBeginPath(view.vg);nvgRect(view.vg,left,top,64*z,64*z)
 nvgFillPaint(view.vg,nvgImagePattern(view.vg,left-2*64*z,top,256*z,64*z,0,image,1));nvgFill(view.vg)
 if aperture then nvgRestore(view.vg)end
end
function Art.Draw(view,b,w)
 local d=Data.buildings[b.type];local z=view.zoom;local anchor=Space.Door(w.spatial.buildings[b.id])
 local x,y=view.project(anchor.x,anchor.y)
 local ratio=view.dpr or 1
 local left=math.floor((x-d.siteEntrance[1]*z)*ratio+.5)/ratio
 local top=math.floor((y-d.siteEntrance[2]*z)*ratio+.5)/ratio
 if w.buildingTownReview then
  -- This static inspection needs one continuous outline at fractional zoom.
  P.Sprite(view,d.path..'master.png',left,top,256*z,256*z)
 else
  P.Sprite(view,d.path..'base.png',left,top,256*z,256*z)
  for name,r in pairs(d.cuts)do
   if r then P.Sprite(view,d.path..name..'.png',left+r[1]*z,top+r[2]*z,r[3]*z,r[4]*z)end
  end
 end
 local review=w.buildingDesignReview
 if review then
  local placement=review.placement or'entrance'
  local point=d[placement]
  local clip=d[placement..'Aperture']
  if clip then clip={left+clip[1]*z,top+clip[2]*z,clip[3]*z,clip[4]*z}end
  local person=w.units[b.designPersonId or b.workerId]
  if not review.worldActors and person and person.alive then actor(view,person.type,left+point[1]*z,top+point[2]*z,z,clip)end
  if review.sockets then
   for _,key in ipairs({'door','work','rest'})do local p=d[key]
    local c=key=='door'and{232,203,120}or key=='work'and{211,132,94}or{143,182,188}
    P.Line(view.vg,left+(p[1]-4)*z,top+p[2]*z,left+(p[1]+4)*z,top+p[2]*z,c,z)
    P.Line(view.vg,left+p[1]*z,top+(p[2]-4)*z,left+p[1]*z,top+(p[2]+4)*z,c,z)
   end
  end
  if not review.worldActors or review.labels then P.Text(view,left+128*z,top+(d.entrance[2]+19)*z,d.name,12*z,{247,231,192})end
 end
end
return Art

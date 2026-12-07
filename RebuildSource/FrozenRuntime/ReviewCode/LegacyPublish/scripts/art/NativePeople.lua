-- Approved 64px canvases / 40px bodies, also used in the walking review room.
local Walk=require('art.AllWalkV6')
local Clarity=require('art.PeopleClarity')
local N={NativeHeight=40}
local roles={};for _,r in ipairs(Walk.roster)do roles[r.unitId]=r end
local headings={N='up',NE='right',E='right',SE='right',S='down',SW='left',W='left',NW='left'}
function N.Has(uid)return roles[uid]~=nil end
function N.Draw(view,u,w,resolved,x,y,scale)
 if u.workplaceId and w.buildings and(w.buildings[u.workplaceId]or{}).geometryVersion==43 then
  if require('art.WorkflowsV43').Outdoor(view,u,w,resolved,x,y,scale)then return true end
 end
 if require('reborn.WoodcutterChop').Active(w,u,resolved)then return require('art.WoodcutterChop').Draw(view,u,w,x,y,scale)end
 local role=roles[u.type];if not role then return false end
 local refined=view.peopleClarity~=false
 local key=u.type..(refined and':clarity-v14'or'')
 local outfit=require('reborn.WoodcutterRest').Outfit(w,u)
 if outfit then key=key..':'..outfit..'-v17'end
 view.nativePeopleImages=view.nativePeopleImages or{};local e=view.nativePeopleImages[key]
 if not e then
  local full,_,idle=Clarity.Paths(role,refined)
  if outfit then
   full='art/buildings/woodcutters-v17/'..outfit..'-walk.png'
   idle='art/buildings/woodcutters-v17/'..outfit..'-idle.png'
  end
  e={full=nvgCreateImage(view.vg,full,NVG_IMAGE_NEAREST),idle=nvgCreateImage(view.vg,idle,NVG_IMAGE_NEAREST)}
  assert(e.full>0 and e.idle>0,'missing approved people art '..u.type)
  view.nativePeopleImages[key]=e
 end
 local walking=resolved.action=='walk'or resolved.action=='carry'
 local phase=walking and Walk.FrameForTime(view.animationTime or(w.tick or 0)*.1)or-1
 Walk.Draw(view.vg,e,phase,true,x,y,scale,headings[resolved.direction]or'down',view.dpr or 1)
 return true
end
function N.Release(view)
 for _,e in pairs(view.nativePeopleImages or{})do nvgDeleteImage(view.vg,e.full);nvgDeleteImage(view.vg,e.idle)end
 view.nativePeopleImages=nil
end
return N

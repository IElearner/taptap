-- Commands use the source army's actual unit IDs and preserve its formation rules.
local catalog=require('data.KamCatalog')
local nav=require('sim.Navigation')
local A={}
local regular={}
for _,kind in ipairs(catalog.barracksMenu)do regular[kind]=true end
local function eligible(u)return u and u.alive and(u.team or'player')=='player'and regular[u.type]end
function A.Roster(w)
 local ids={}
 for id,u in pairs(w.units)do if eligible(u)then ids[#ids+1]=id end end
 table.sort(ids)
 return ids
end
-- UI selections outlive the frame in which they were made. Revalidate them
-- at the click boundary; authoritative commands still reject invalid lists.
function A.LiveSelection(w,ids)
 local result,seen={},{}
 local combat=require('sim.Combat')
 for _,id in ipairs(type(ids)=='table'and ids or{})do
  local u=w.units[id]
  if u and u.alive and(u.team or'player')=='player'and combat.IsSoldier(u)and not seen[id]then
   seen[id]=true;result[#result+1]=id
  end
 end
 return result
end
function A.Selection(w,ids)
 if type(ids)~='table'or#ids==0 then return false,'请先选择士兵'end
 for _,id in ipairs(ids)do if not eligible(w.units[id])then return false,'只能指挥当前存活的己方正规军'end end
 return true
end
function A.Destination(w,x,y)
 if type(x)~='number'or type(y)~='number'or x%1~=0 or y%1~=0 or x<1 or y<1 or x>w.width or y>w.height then return false,'目的地超出地图'end
 if not nav.Passable(w,x,y,false)then return false,'目的地不可通行'end
 return true
end
return A

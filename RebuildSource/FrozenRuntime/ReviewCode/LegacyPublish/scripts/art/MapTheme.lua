-- Match the unchanged 40px people. These are node sprites, never a scene poster.
local assets=require('art.MapAssetsV3')
local newer=require('art.MapAssetsV6')
local styled=require('data.MapStyleV23')
local M={cellPixels=40,bodyHeight=40,canvas=128,anchorX=64,anchorY=120}
function M.Active(w)return w and w.schema=='reborn-world-1'end
function M.Material(w,name)
 if M.Active(w)then local a=assets[name];if a then return a.path,a.pixels end end
 return 'art/terrain/'..name..'.png',128
end
function M.Surface(w,name)
 if M.Active(w)and(name=='grass'or name=='grass_shade'or name=='meadow')then return assets[name].base,0 end
end
function M.Node(w,r)
 if not M.Active(w)or r.removed then return nil end
 local kind=r.kind or r.type;local id=kind
 if kind=='brine'then return(r.quantity or 0)>0 and newer.brine or assets.depleted,'brine'end
 if kind=='tree'then
  id=r.state=='growing'and'sapling'or(r.quantity or 0)<=0 and'stump'or((r.artVariant or(r.id or 0)%2+1)==1 and'conifer'or'broadleaf')
 elseif kind=='stone'or kind=='coal'or kind=='iron'or kind=='gold'then
  if(r.quantity or 0)<=0 then id='depleted'end
 elseif kind=='fish'then if(r.quantity or 0)<=0 then return nil end
 else return nil end
 return styled[id]or assets[id],id
end
function M.Position(r)return r.x+(r.artOffsetX or 0)/40,r.y+(r.artOffsetY or 0)/40 end
function M.Decoration(w,d)
 if not M.Active(w)then return nil end
 return styled[d.kind]or assets[d.kind]
end
return M

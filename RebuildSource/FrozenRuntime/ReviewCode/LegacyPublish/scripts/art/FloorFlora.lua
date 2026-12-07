-- Exact pixel cache of cosmetic ground flora. Live resources never enter it.
-- CPU Image -> Texture2D is portable; no render-target nesting or disk writes.
local Theme=require('art.MapTheme')
local Geo=require('reborn.Geography')
local Exploration=require('sim.Exploration')
local F={chunkSize=256,maxChunks=128}
local function key(x,y)return x..':'..y end
local function release(c,vg)
 if not c then return end
 for _,tile in pairs(c.tiles)do
  if tile.image and tile.image>0 then nvgDeleteVideo(vg,tile.image)end
  if tile.texture then tile.texture:Dispose()end
 end
end
function F.Release(view)
 release(view.floorFlora,view.vg);view.floorFlora=nil;view.floraVisibleItems=nil
end
local function source(c,asset)
 local cached=c.sources[asset.path];if cached then return cached end
 local image=assert(cache:GetResource('Image',asset.path),'missing flora image '..asset.path)
 local box=asset.bbox;local pixels={}
 for y=box[2],box[4]-1 do for x=box[1],box[3]-1 do
  local color=image:GetPixelInt(x,y)
  if(color>>24)&255~=0 then pixels[#pixels+1]={x=x-box[1],y=y-box[2],color=color}end
 end end
 assert(#pixels>0,'empty flora sprite')
 cached={width=box[3]-box[1],height=box[4]-box[2],pixels=pixels};c.sources[asset.path]=cached;return cached
end
local function create(view,w)
 local c={world=w,decorations=w.decorations,tiles={},sources={},count=0,bakes=0,uploads=0}
 local size=F.chunkSize
 for _,d in ipairs(w.decorations or{})do local a=Theme.Decoration(w,d)
  if a and a.bbox then
   local x=d.x+(d.offsetX or 0)/40;local y=d.y+(d.offsetY or 0)/40
   local left=math.floor(x*40-64+a.bbox[1]+.5);local top=math.floor((y-Geo.HeightAt(w,x,y))*40-120+a.bbox[2]+.5)
   local entry={entity=d,source=source(c,a),left=left,top=top,depth=d.y+(d.offsetY or 0)/40,kind='decoration'}
   for cy=math.floor(top/size),math.floor((top+entry.source.height-1)/size)do
    for cx=math.floor(left/size),math.floor((left+entry.source.width-1)/size)do
     local k=key(cx,cy);local tile=c.tiles[k]
     if not tile then tile={x=cx*size,y=cy*size,entries={}};c.tiles[k]=tile end
     tile.entries[#tile.entries+1]=entry
    end
   end
  end
 end
 for _,tile in pairs(c.tiles)do table.sort(tile.entries,function(a,b)return a.depth==b.depth and tostring(a.entity.id)<tostring(b.entity.id)or a.depth<b.depth end)end
 return c
end
local function over(src,dest)
 local a=(src>>24)&255;if a==255 or dest==0 then return src end
 local da=(dest>>24)&255;local out=a+math.floor(da*(255-a)/255+.5)
 if out==0 then return 0 end
 local function channel(shift)
  return math.floor((((src>>shift)&255)*a+((dest>>shift)&255)*da*(255-a)/255)/out+.5)
 end
 return(out<<24)|(channel(16)<<16)|(channel(8)<<8)|channel(0)
end
local function bake(view,c,tile)
 local size=F.chunkSize
 local image=Image();assert(image:SetSize(size,size,4),'flora cache image allocation failed');image:ClearInt(0)
 for _,entry in ipairs(tile.entries)do if entry.active then
  local ox,oy=entry.left-tile.x,entry.top-tile.y
  for _,p in ipairs(entry.source.pixels)do local x,y=ox+p.x,oy+p.y
   if x>=0 and x<size and y>=0 and y<size then
    local color=p.color
    if(color>>24)&255~=255 then color=over(color,image:GetPixelInt(x,y))end
    image:SetPixelInt(x,y,color)
   end
  end
 end end
 if not tile.texture then tile.texture=Texture2D();tile.texture:SetNumLevels(1);c.count=c.count+1 end
 assert(tile.texture:SetData(image),'flora texture upload failed');tile.texture:SetFilterMode(FILTER_NEAREST)
 image:Dispose()
 if not tile.image then tile.image=nvgCreateVideo(view.vg,tile.texture);assert(tile.image>0,'flora texture sampling failed')end
 c.bakes=c.bakes+1;c.uploads=c.uploads+size*size*4
end
local function draw(view,w,occupied)
 local c=view.floorFlora
 if not c or c.world~=w or c.decorations~=w.decorations then F.Release(view);c=create(view,w);view.floorFlora=c end
 local visibleItems,seen={},{};view.floraVisibleItems=visibleItems
 local size=F.chunkSize;local z=view.zoom;local vg=view.vg
 for _,tile in pairs(c.tiles)do
  local x,y=view.flatProject(tile.x/40,tile.y/40,0);local wh=size*z
  if x+wh>view.left and x<view.left+view.viewportWidth and y+wh>view.top and y<view.top+view.viewportHeight then
   local signature={};local active=false
   for _,entry in ipairs(tile.entries)do local d=entry.entity;local k=d.x..','..d.y;local sk=key(d.x,d.y)
    entry.active=not w.roads[k]and not w.fields[k]and not occupied[sk]and not w.spatial.blocked[sk]and Exploration.IsExplored(w,d.x,d.y)
    signature[#signature+1]=entry.active and'1'or'0'
    if entry.active then active=true;if not seen[d.id]then visibleItems[#visibleItems+1]=entry;seen[d.id]=true end end
   end
   signature=table.concat(signature)
   if active then
    if c.count>=F.maxChunks and not tile.texture then return false end
    if tile.signature~=signature then bake(view,c,tile);tile.signature=signature end
    nvgBeginPath(vg);nvgRect(vg,x,y,wh,wh);nvgFillPaint(vg,nvgImagePattern(vg,x,y,wh,wh,0,tile.image,1));nvgFill(vg)
   end
  end
 end
 return true
end
function F.Draw(view,w,occupied)
 if (w.mapArtVersion or 0)<6 or view.floraCacheDisabled then return false end
 if not(_G.Image and _G.Texture2D and _G.nvgCreateVideo and _G.nvgDeleteVideo and _G.cache and cache.GetResource)then return false end
 local okay,result=pcall(draw,view,w,occupied)
 if not okay then
  F.Release(view);view.floraCacheDisabled=true;print('FLORA_CACHE_FALLBACK '..tostring(result));return false
 end
 return result
end
return F

-- Reuse settled town HUD panels at device resolution. Buttons, scrolling, text
-- layout and hit testing remain on the ordinary widget tree throughout.
local UI=require('urhox-libs/UI')
local Cache={}

local function changed(region)
 local cursor,different=0,false
 local snapshot=region.snapshot
 local function compare(value)
  cursor=cursor+1
  if snapshot[cursor]~=value then snapshot[cursor]=value;different=true end
 end
 local function visit(widget)
  compare(widget);compare(widget:IsVisible())
  if not widget:IsVisible()then return end
  local state,props=widget.state,widget.props
  compare(props.text);compare(props.fontFamily);compare(props.fontWeight);compare(props.fontSize)
  compare(props.fontColor);compare(props.textColor);compare(props.backgroundColor);compare(props.borderColor)
  compare(props.disabled);compare(state.hovered);compare(state.pressed)
  if widget.scrollbarOpacity_~=nil then
   compare(state.scrollX);compare(state.scrollY)
   -- The interactive thumb clamps its rendered opacity to .5 even while
   -- ScrollView's internal fade timer keeps advancing below that point.
   local opacity=widget.scrollbarOpacity_
   compare(math.floor((props.scrollbarInteractive and math.max(.5,opacity) or opacity)*200))
   compare(widget.isDraggingScrollbarV_);compare(widget.isDraggingScrollbarH_)
  end
  if #widget.transitions_>0 or (widget.animation_ and widget.animation_.active)then different=true end
  for _,child in ipairs(widget.children)do visit(child)end
 end
 visit(region.widget)
 if snapshot.count~=cursor then
  for i=cursor+1,snapshot.count or 0 do snapshot[i]=nil end
  snapshot.count=cursor;different=true
 end
 return different
end

function Cache.Attach(root,...)
 local regions={}
 for _,widget in ipairs({...})do regions[widget]={widget=widget,snapshot={},stable=0}end
 local painter,display,bound,scale,fontVersion,fontScale,theme
 local paths,loaded={},{}
 local reset,requestPainter=false,false
 local eventNode=Node()
 local events=eventNode:CreateScriptObject('LuaScriptObject')
 events:SubscribeToEvent('DeviceReset',function()reset=true end)

 local function release(r)
  if r.image and r.image~=0 then nvgDeleteVideo(display,r.image)end
  r.image=nil
  if bound==r then nvgSetRenderTarget(painter,nil);bound=nil end
  if r.texture then r.texture:Dispose();r.texture=nil end
  r.stable=0;r.failed=false
 end
 local function discard()
  requestPainter=false
  for _,r in pairs(regions)do release(r)end
  if painter then nvgDelete(painter);painter=nil end
 end
 local function createPainter()
  if not theme.fonts then return end
  local context=nvgCreate(1)
  if not context then return end
  nvgFontSizeMethod(context,nvgGetFontSizeMethod(display))
  paths,loaded={},{}
  for _,font in ipairs(theme.fonts)do
   if font.weights then
    paths[font.family]=font.weights.normal
    paths[font.family..'-bold']=font.weights.bold or font.weights.normal
   end
  end
  return context
 end
 -- Context creation allocates renderer state. Do this between UI paint passes.
 events:SubscribeToEvent('Update',function()
  if requestPainter then
   requestPainter=false;painter=createPainter()
   if not painter then for _,r in pairs(regions)do r.failed=true end end
  end
 end)
 local function fontsReady(widget)
  if not widget:IsVisible()then return true end
  local p=widget.props
  if p.text and p.text~=''then
   local face=UI.Theme.FontFace(p.fontFamily,p.fontWeight)
   if not loaded[face] then
    if not paths[face] or nvgCreateFont(painter,face,paths[face])<0 then return false end
    loaded[face]=true
   end
  end
  for _,child in ipairs(widget.children)do if not fontsReady(child)then return false end end
  return true
 end
 local function bake(r,renderChild)
  if not fontsReady(r.widget)then return false end
  if not r.texture then
   r.texture=Texture2D:new();r.texture:SetNumLevels(1)
   if not r.texture:SetSize(r.width,r.height,Graphics:GetRGBAFormat(),TEXTURE_RENDERTARGET)then return false end
   r.texture:SetFilterMode(FILTER_NEAREST)
   r.image=nvgCreateVideo(display,r.texture)
   if not r.image or r.image==0 then return false end
  end
  nvgSetRenderTarget(painter,r.texture);bound=r
  local w,h=r.width/scale,r.height/scale
  nvgBeginFrame(painter,w,h,scale)
  nvgGlobalCompositeOperation(painter,NVG_COPY)
  nvgBeginPath(painter);nvgRect(painter,0,0,w,h);nvgFillColor(painter,nvgRGBA(0,0,0,0));nvgFill(painter)
  nvgGlobalCompositeOperation(painter,NVG_SOURCE_OVER)
  nvgTranslate(painter,-r.x/scale,-r.y/scale)
  renderChild(r.widget,painter);nvgEndFrame(painter)
  return true
 end
 root.CustomRenderChildren=function(self,nvg,renderChild)
  local dpi,version,currentTheme=UI.GetScale(),UI.GetFontVersion(),UI.Theme.GetTheme()
  local textScale=UI.Theme.GetFontScale()
  if reset or display~=nvg or scale~=dpi or fontVersion~=version or fontScale~=textScale or theme~=currentTheme then
   discard();reset=false;display,scale,fontVersion,fontScale,theme=nvg,dpi,version,textScale,currentTheme
  end
  local baked=false
  for _,widget in ipairs(self:GetRenderChildren())do
   local r=regions[widget]
   if not r then
    -- The 3D scene surface and any subsequently inserted overlays draw live.
    renderChild(widget,nvg)
   elseif widget:IsVisible()then
    local box=r.widget:GetAbsoluteLayout()
    -- The target begins on a physical pixel. Subpixel Yoga coordinates and
    -- padding for antialiased borders are preserved inside it.
    local x,y=math.floor(box.x*dpi)-3,math.floor(box.y*dpi)-3
    local width,height=math.ceil((box.x+box.w)*dpi)+3-x,math.ceil((box.y+box.h)*dpi)+3-y
    if r.width~=width or r.height~=height then release(r);r.width,r.height=width,height end
    if changed(r) or r.left~=box.x or r.top~=box.y or r.w~=box.w or r.h~=box.h then r.stable=0 end
    r.x,r.y,r.left,r.top,r.w,r.h=x,y,box.x,box.y,box.w,box.h
    if r.stable<3 then
     renderChild(r.widget,nvg)
     if r.stable<2 then r.stable=r.stable+1
     elseif not painter and not r.failed then requestPainter=true
     elseif not baked and not r.failed then
      -- Use one context and one bake per frame. The live draw keeps a new or
      -- changed panel visible until its target has finished rendering.
      baked=true
      if bake(r,renderChild)then r.stable=3 else release(r);r.failed=true end
     end
    else
     local left,top,w,h=x/dpi,y/dpi,width/dpi,height/dpi
     nvgBeginPath(nvg);nvgRect(nvg,left,top,w,h)
     nvgFillPaint(nvg,nvgImagePattern(nvg,left,top,w,h,0,r.image,1));nvgFill(nvg)
    end
   else r.stable=0 end
  end
 end
 local setVisible=root.SetVisible
 root.SetVisible=function(self,value)
  if not value and self:IsVisible() then discard()end
  return setVisible(self,value)
 end
 local destroy=root.Destroy
 root.Destroy=function(self)
  if events then
   events:UnsubscribeFromAllEvents();eventNode:RemoveAllComponents();events=nil
   discard()
  end
  destroy(self)
 end
end
return Cache

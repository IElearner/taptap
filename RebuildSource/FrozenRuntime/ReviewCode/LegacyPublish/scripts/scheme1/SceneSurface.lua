-- Keep a stable high-definition town image while dragging and zooming. UI
-- and touch coordinates remain at native display resolution; the camera is
-- shared by rendering and picking.
local Widget=require('urhox-libs/UI/Core/Widget')
local M={}
local SurfaceWidget=Widget:Extend('TownSceneSurface')
function SurfaceWidget:Init(props)
 self.surfaceState=props.surfaceState
 Widget.Init(self,props)
end
local function releaseImage(s)
 if s.image then nvgDeleteVideo(s.context,s.image)end
 s.image,s.context=nil,nil
end
function SurfaceWidget:Render(nvg)
 local s=self.surfaceState
 if not s or not s.texture then return end
 local r=self:GetAbsoluteLayout()
 if r.w<=0 or r.h<=0 then return end
 if s.context~=nvg then releaseImage(s)end
 if not s.image then
  local image=nvgCreateVideo(nvg,s.texture)
  if image==0 then return end
  s.image,s.context=image,nvg
 end
 nvgSave(nvg)
 nvgBeginPath(nvg);nvgRect(nvg,r.x,r.y,r.w,r.h)
 -- Sample the active viewport rectangle; diagnostic overrides may request a
 -- smaller target without changing UI coordinates.
 nvgFillPaint(nvg,nvgImagePattern(nvg,r.x,r.y,r.w*s.targetWidth/s.width,r.h*s.targetHeight/s.height,0,s.image,1));nvgFill(nvg)
 nvgRestore(nvg)
end
function M.Size(width,height,limit)
 local scale=math.min(1,limit/math.max(width,height))
 return math.max(1,math.floor(width*scale+.5)),math.max(1,math.floor(height*scale+.5))
end
function M.Resize(s,inspection,moving)
 if not s or s.disposed then return end
 local width,height=graphics:GetWidth(),graphics:GetHeight()
 local limit=s.detailLimit or(inspection and 2160 or 1920)
 local _,detailHeight=M.Size(width,height,limit)
 s.detailHeight=detailHeight
 local targetWidth,targetHeight=M.Size(width,height,s.limit or limit)
 local x,y=targetWidth,targetHeight
 if targetWidth==s.targetWidth and targetHeight==s.targetHeight then
  if x~=s.width or y~=s.height then
   s.viewport:SetRect(IntRect(0,0,x,y));s.width,s.height=x,y
  end
  return
 end
 releaseImage(s)
 if s.surface then s.surface:SetNumViewports(0)end
 if s.texture then s.texture:Dispose()end
 local texture=Texture2D:new();texture:SetNumLevels(1)
 -- Keep the tone-mapped linear colors at half precision until the final
 -- display encoding. Eight-bit linear values lose visible detail in shadows.
 if not texture:SetSize(targetWidth,targetHeight,Graphics:GetRGBAFloat16Format(),TEXTURE_RENDERTARGET)then
  assert(texture:SetSize(targetWidth,targetHeight,Graphics:GetRGBAFormat(),TEXTURE_RENDERTARGET),'town render target unavailable')
 end
 texture:SetFilterMode(FILTER_BILINEAR)
 s.texture=texture;s.surface=texture:GetRenderSurface();s.width,s.height=x,y
 s.targetWidth,s.targetHeight=targetWidth,targetHeight
 s.viewport:SetRect(IntRect(0,0,x,y))
 s.surface:SetViewport(0,s.viewport);s.surface:SetUpdateMode(SURFACE_UPDATEALWAYS)
end
function M.Create(viewport,root,limit)
 -- The direct framebuffer supplies this transfer when presenting a scene.
 -- NanoVG treats video texture samples as display-encoded RGB.
 local original=viewport:GetRenderPath()
 local displayPath=original:Clone()
 local pass=XMLFile()
 assert(pass:FromString([[<renderpath><command type="quad" vs="GammaCorrection" ps="GammaCorrection" output="viewport">
  <texture unit="diffuse" name="viewport" /></command></renderpath>]]))
 assert(displayPath:Append(pass))
 viewport:SetRenderPath(displayPath)
 -- Diagnostic resolution overrides change s.limit only. Keep the nominal
 -- detail density stable so their render-only measurements remain comparable.
 local s={viewport=viewport,limit=limit,detailLimit=limit,originalPath=original}
 M.Resize(s,false)
 s.widget=SurfaceWidget{surfaceState=s,position='absolute',left=0,right=0,top=0,bottom=0,pointerEvents='none'}
 root:InsertChild(s.widget,1)
 renderer:SetViewport(0,nil)
 return s
end
function M.Dispose(s)
 if not s or s.disposed then return end
 s.disposed=true;releaseImage(s)
 if s.surface then s.surface:SetNumViewports(0)end
 if s.texture then s.texture:Dispose()end
 s.viewport:SetRenderPath(s.originalPath)
 if s.widget then
  s.widget.surfaceState=nil
  s.widget:Destroy()
 end
 s.surface,s.texture,s.widget,s.viewport,s.originalPath=nil,nil,nil,nil,nil
end
return M

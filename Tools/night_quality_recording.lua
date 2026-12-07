-- SPDX-License-Identifier: AGPL-3.0-only
-- Execute actual VisualQuality.Create against read-only original engine preset data.
-- Renderer/Zone/Light setters are recorded; this does not claim GPU shader parity.
local M={}
function M.Create(SDK,data,scene)
 local globals={'renderer','XMLFile','BoundingBox','BiasParameters','QUALITY_HIGH','FILTER_ANISOTROPIC','SHADOWQUALITY_PCF_24BIT','AMBIENT_COLOR','TONEMAP_MODE_ACES'}
 local saved={};for _,key in ipairs(globals)do saved[key]=_G[key]end
 local get,load,component=cache.GetResource,SDK.SDKNode.LoadXML,SDK.SDKNode.GetComponent
 local rendererState={};renderer=rendererState
 for _,key in ipairs({'QUALITY_HIGH','FILTER_ANISOTROPIC','SHADOWQUALITY_PCF_24BIT','AMBIENT_COLOR','TONEMAP_MODE_ACES'})do _G[key]=key end
 BoundingBox=function(lo,hi)return{min={lo.x,lo.y,lo.z},max={hi.x,hi.y,hi.z}}end;BiasParameters=function(constant,slope)return{constant=constant,slope=slope}end
 XMLFile=function()return{FromString=function(self,text)self.text=text;return true end,GetRoot=function(self)return{nightPreset=true,text=self.text}end}end
 local textures={}
 cache.GetResource=function(self,kind,path)
  if kind=='XMLFile'and path=='LightGroup/Daytime.xml'then return{ToString=function()return data.preset.xml end}end
  if kind=='Texture2D'then
   if not textures[path]then textures[path]={levels=1,GetLevels=function(t)return t.levels end,SetNumLevels=function(t,v)t.levels=v end,SetData=function()return true end,SetFilterMode=function(t,v)t.filter=v end,GetFilterMode=function(t)return t.filter end,SetAnisotropy=function(t,v)t.anisotropy=v end}end
   return textures[path]
  end
  if kind=='Image'then return{path=path}end
  return get(self,kind,path)
 end
 SDK.SDKNode.GetComponent=function(self,kind,recursive)
  local own=component(self,kind);if own or not recursive then return own end
  for _,child in ipairs(self.children)do local found=child:GetComponent(kind,true);if found then return found end end
 end
 SDK.SDKNode.LoadXML=function(self,root)
  if not root.nightPreset then return load(self,root)end
  assert(not root.text:find('Vignetting.png',1,true),'Original Create must strip optional editor vignette')
  local zone=self:CreateComponent('Zone');zone.originalPreset=data.preset.zone
  local attrs=data.preset.zone;zone.envTextureDiffIntensity=tonumber(attrs['Env texture diff intensity']);zone.envTextureSpecIntensity=tonumber(attrs['Env texture spec intensity']);zone.envCubeAngle=tonumber(attrs['Env Cube Angle']);zone.envSpecTexture=attrs['Env Spec Texture'];zone.sphericalHarmonics=attrs.SphericalHarmonicsL2
  local light=self:CreateChild('Directional Light'):CreateComponent('Light');light.originalPreset=data.preset.sun
  return true
 end
 local result={pcall(function()return require('scheme1.VisualQuality').Create(scene)end)}
 cache.GetResource=get;SDK.SDKNode.LoadXML=load;SDK.SDKNode.GetComponent=component
 for _,key in ipairs(globals)do _G[key]=saved[key]end
 if not result[1]then error(result[2],0)end;return result[2],result[3],rendererState
end
return M

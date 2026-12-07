-- SPDX-License-Identifier: AGPL-3.0-only
-- Controlled original SDK rig/material probe, not the complete game scene.
local scene
function Start()
 cache:AddResourceDir('assets')
 scene=Scene();scene:CreateComponent('Octree');renderer.hdrRendering=true
 local zone=scene:CreateChild('ReferenceZone',LOCAL):CreateComponent('Zone');zone.boundingBox=BoundingBox(Vector3(-1000,-1000,-1000),Vector3(1000,1000,1000));zone.ambientSource=AMBIENT_COLOR;zone.ambientColor=Color(.25,.25,.25);zone.envTextureSpecIntensity=0;zone.envTextureDiffIntensity=0;zone.bloomWeight=0;zone.fxaaEnabled=false;zone.tonemapMode=TONEMAP_MODE_NONE;zone.fogColor=Color(.18,.18,.18);zone.depthFogStart=100;zone.depthFogEnd=200
 local lightNode=scene:CreateChild('ReferenceLight',LOCAL);lightNode.direction=Vector3(.35,-1,-.45);local light=lightNode:CreateComponent('Light');light.lightType=LIGHT_DIRECTIONAL;light.color=Color(1,1,1);light.brightness=1;light.castShadows=false
 local body=scene:CreateChild('OriginalReferenceRig',LOCAL);local model=body:CreateComponent('AnimatedModel');model.model=assert(cache:GetResource('Model',__MODEL__));for i,path in ipairs(__MATERIALS__)do model:SetMaterial(i-1,assert(cache:GetResource('Material',path)))end
 local controller=body:CreateComponent('AnimationController');assert(controller:PlayExclusive(__ANIMATION__,0,true,0));controller:SetSpeed(__ANIMATION__,0);controller:SetTime(__ANIMATION__,__SOURCE_TIME__)
 local cameraNode=scene:CreateChild('ReferenceCamera',LOCAL);cameraNode.position=Vector3(2.5,1.8,3.5);cameraNode:LookAt(Vector3(0,.9,0));local camera=cameraNode:CreateComponent('Camera');camera.orthographic=true;camera.orthoSize=2.8;camera.nearClip=.1;camera.farClip=100;renderer:SetViewport(0,Viewport:new(scene,camera));SubscribeToEvent('EndRendering','LegacyReferenceFrame');print('LEGACY_REFERENCE_READY actual MDL/UANI/material; original EndRendering capture subscription')
end
local frame=0;local captureImage;local captured=false
function LegacyReferenceFrame()
 frame=frame+1;if captured or frame<2 then return end
 captureImage=captureImage or Image()
 if captureImage.width==0 then graphics:TakeScreenShot(captureImage)end
 if captureImage.width>0 and captureImage.height>0 then
  local saved=captureImage:SavePNG('capture/native-reference.png')
  print('LEGACY_REFERENCE_IMAGE_POLL',frame,captureImage.width,captureImage.height,saved,fileSystem:GetCurrentDir())
  captured=saved;if saved then print('LEGACY_REFERENCE_PNG_SAVED')end
 elseif frame==2 or frame==10 then print('LEGACY_REFERENCE_READBACK_EMPTY',frame,captureImage.width,captureImage.height)end
end
function Stop()renderer:SetViewport(0,nil);scene=nil end

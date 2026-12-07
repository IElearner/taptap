-- SPDX-License-Identifier: AGPL-3.0-only
-- Read-only native-engine reference for the same controlled Unity calibration shot.
-- Run from an isolated folder whose assets link points at the frozen source assets.
local scene
function Start()
    cache:AddResourceDir('assets')
    scene=Scene();scene:CreateComponent('Octree')
    renderer.hdrRendering=true
    local zone=scene:CreateChild('CalibrationZone',LOCAL):CreateComponent('Zone')
    zone.boundingBox=BoundingBox(Vector3(-1000,-1000,-1000),Vector3(1000,1000,1000))
    zone.ambientSource=AMBIENT_COLOR;zone.ambientColor=Color(.25,.25,.25)
    zone.envTextureSpecIntensity=0;zone.envTextureDiffIntensity=0
    zone.bloomWeight=0;zone.fxaaEnabled=false;zone.tonemapMode=TONEMAP_MODE_NONE
    zone.fogColor=Color(.18,.18,.18);zone.depthFogStart=100;zone.depthFogEnd=200
    local lightNode=scene:CreateChild('CalibrationLight',LOCAL);lightNode.direction=Vector3(.35,-1,-.45)
    local light=lightNode:CreateComponent('Light');light.lightType=LIGHT_DIRECTIONAL;light.color=Color(1,1,1);light.brightness=1;light.castShadows=false
    local file=assert(cache:GetResource('XMLFile','building-roofs-v1/finished/htMill/Prefab.xml'))
    assert(scene:InstantiateXML(file:GetRoot(),Vector3(0,0,0),Quaternion(),LOCAL))
    local cameraNode=scene:CreateChild('CalibrationCamera',LOCAL)
    local center=Vector3(-3.38,4,1.59735)
    cameraNode.position=center+Vector3(15,10,18);cameraNode:LookAt(center)
    local camera=cameraNode:CreateComponent('Camera');camera.orthographic=true;camera.orthoSize=18;camera.nearClip=.1;camera.farClip=100
    renderer:SetViewport(0,Viewport:new(scene,camera))
    print('VISUAL_REFERENCE_READY original mill prefab, no source modifications')
end
function Stop() renderer:SetViewport(0,nil);scene=nil end

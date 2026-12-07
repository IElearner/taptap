-- Blender exports are the only source of building/character art in scheme one.
local A={}
local Library=require('scheme1.Library')
function A.V(p)return Vector3(p[1],p[2],p[3])end
function A.Prefab(scene,path,parent,name)
 local xml=assert(cache:GetResource('XMLFile',path),'missing prefab '..tostring(path))
 local node=assert(scene:InstantiateXML(xml:GetRoot(),Vector3(0,0,0),Quaternion(),LOCAL),'invalid prefab '..path)
 if parent then node:SetParent(parent);node.position=Vector3(0,0,0);node.rotation=Quaternion();node.scale=Vector3(1,1,1)end
 if name then node.name=name end
 return node
end
function A.Building(scene,m,parent)
 if m.prefab then return A.Prefab(scene,m.prefab,parent,m.kind)end
 local source=Scene();assert(source:LoadXML(cache:GetFile(m.scene)))
 local root=parent:CreateChild(m.kind,LOCAL)
 for _,child in ipairs(source:GetChildren(false))do
  if child.name~='Zone'and not child:GetComponent('Light')and not child:GetComponent('Camera')then
   local copy=child:Clone(LOCAL);copy:SetParent(root);copy.position=child.position;copy.rotation=child.rotation;copy.scale=child.scale
  end
 end
 return root,source
end
function A.Material(color,unlit)
 local material=Material:new()
 material:SetTechnique(0,cache:GetResource('Technique',unlit and'Techniques/NoTextureUnlit.xml'or Library.version>=3 and'Techniques/NoTexture.xml'or'Techniques/PBR/PBRNoTexture.xml'))
 material:SetShaderParameter('MatDiffColor',Variant(Color(color[1],color[2],color[3],color[4]or 1)))
 if not unlit then
  material:SetShaderParameter('Roughness',Variant(.96));material:SetShaderParameter('Metallic',Variant(0))
  if Library.version>=3 then material:SetShaderParameter('MatSpecColor',Variant(Vector4(.02,.02,.02,8)))end
 end
 return material
end
function A.Box(parent,name,position,scale,material,shadow)
 local node=parent:CreateChild(name,LOCAL);node.position=A.V(position);node.scale=A.V(scale)
 local model=node:CreateComponent('StaticModel');model.model=cache:GetResource('Model','Models/Box.mdl');model.material=material
 model.castShadows=not not shadow
 return node
end
-- Shared placement/site marker. It is visual only and leaves the entrance
-- tile available for roads, workers and material deliveries.
local flagMaterials
function A.EntranceFlag(parent,position,valid)
 if not flagMaterials then flagMaterials={pole=A.Material({.34,.23,.13}),cloth=A.Material({.68,.27,.13},true),invalid=A.Material({.65,.16,.12},true)}end
 local pole=parent:CreateChild('EntranceFlag',LOCAL);pole.position=A.V(position)
 A.Box(pole,'FlagPole',{0,.76,0},{.07,1.52,.07},flagMaterials.pole,false)
 local cloth=pole:CreateChild('FlagCloth',LOCAL):CreateComponent('CustomGeometry')
 cloth:BeginGeometry(0,TRIANGLE_LIST)
 for _,q in ipairs({{0,1.45,0},{0,.95,0},{.63,1.08,0},{0,1.45,0},{.63,1.08,0},{.68,1.43,0},
                    {0,1.45,0},{.63,1.08,0},{0,.95,0},{0,1.45,0},{.68,1.43,0},{.63,1.08,0}})do
  cloth:DefineVertex(A.V(q));cloth:DefineNormal(Vector3(0,0,1))
 end
 cloth:Commit();cloth.material=valid==false and flagMaterials.invalid or flagMaterials.cloth;cloth.castShadows=false
 return pole
end
local wares={wtTrunk='log',wtTimber='plank',wtStone='stone',wtCoal='coal',wtIronOre='ironOre',wtGoldOre='goldOre',
 wtRawStone='rawStone',wtBrine='brine',wtGrapes='grapes',wtSausage='sausage',
 wtIron='ingot',wtGold='gold',wtCopper='copper',wtCorn='sack',wtFlour='flour',wtBread='bread',wtRawMeat='meat',wtCuredMeat='sausage',
 wtFish='fish',wtSaltFish='fish',wtSalt='salt',wtWine='wineBarrel',wtBeer='beerBarrel',wtSkin='skin',wtLeather='leather',
 wtAxe='axe',wtSword='sword',wtLance='lance',wtPike='pike',wtBow='bow',wtCrossbow='crossbow',wtWoodenShield='woodenShield',
 wtIronShield='shield',wtLeatherArmor='leatherArmor',wtIronArmor='armor'}
function A.WareName(ware)return Library.wares[ware]or wares[ware]or'crate'end
function A.PropDefinition(name)return Library.Prop(name) or require('scheme1.CastStations').Prop(name)end
function A.Prop(scene,name,parent)
 local p=A.PropDefinition(name)or Library.Prop('crate')
 if not p then return nil end
 if p.prefab then return A.Prefab(scene,p.prefab,parent,name)end
 if p.scene then return A.Building(scene,p,parent)end
 if p.model then
  local node=parent:CreateChild(name,LOCAL)
  local model=node:CreateComponent('StaticModel');model.model=assert(cache:GetResource('Model',p.model))
  if p.material then model.material=cache:GetResource('Material',p.material)end
  for i,material in ipairs(p.materials or{})do model:SetMaterial(i-1,assert(cache:GetResource('Material',material)))end
  model.castShadows=true;return node
 end
 return nil
end
function A.SetEnabled(node,enabled)if node and node.enabled~=enabled then node:SetEnabled(enabled)end end
-- Instance transforms dirty their shared GPU buffer even when assigned the
-- same values. Cache scalar values rather than reading native node properties.
local transforms=setmetatable({},{__mode='k'})
function A.SetTransform(node,position,rotation,scale)
 if not node then return end
 local old=transforms[node]
 if not old then old={};transforms[node]=old end
 if position and(old.x~=position.x or old.y~=position.y or old.z~=position.z)then
  node.position=position;old.x,old.y,old.z=position.x,position.y,position.z
 end
 if rotation and(old.qx~=rotation.x or old.qy~=rotation.y or old.qz~=rotation.z or old.qw~=rotation.w)then
  node.rotation=rotation;old.qx,old.qy,old.qz,old.qw=rotation.x,rotation.y,rotation.z,rotation.w
 end
 if scale and(old.sx~=scale.x or old.sy~=scale.y or old.sz~=scale.z)then
  node.scale=scale;old.sx,old.sy,old.sz=scale.x,scale.y,scale.z
 end
end
-- UrhoX drawables inherit only their immediate node's enabled flag. A jointed
-- actor therefore needs a deep visibility transition. Restore each child's
-- previous state so an unused tool stays hidden when the actor reappears.
local compositeVisibility=setmetatable({},{__mode='k'})
function A.SetCompositeEnabled(node,enabled)
 if not node then return end
 if compositeVisibility[node]==enabled then
  if node.enabled~=enabled then node:SetEnabled(enabled)end
  return
 end
 local previous=compositeVisibility[node];compositeVisibility[node]=enabled
 if not enabled then node:SetDeepEnabled(false)
 elseif previous==false then node:ResetDeepEnabled();node:SetEnabled(true)
 else node:SetEnabled(true)end
end
return A

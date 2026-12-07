-- Actual source resolvers, including mounted RiderLOD overrides.
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
local function read(p)local f=assert(io.open(p,'rb'));local t=f:read('a');f:close();return t end
local catalog=cjson.decode(read('.local-fixtures/native-editable-binding-keys.json'))
local Skin=require('scheme1.SkinnedActors');local Animals=require('scheme1.AnimalModels')
local function definition(role,building)
 local d=assert(Skin.Definition(role,building));local lod=Animals.RiderLOD(d)
 local clips={};for name,c in pairs(d.clips)do if type(c.file)=='string'then clips[name]={file=c.file,duration=c.duration}end end
 return{role=d.role,model=d.model,materials=d.materials,lodModel=lod.lodModel,lodMaterials=lod.lodMaterials or{lod.lodMaterial},seatedModel=d.seatedModel,clips=clips,sourceSHA256=d.sourceSHA256,mount=d.mount,mounted=not not Skin.Mounted(d)}
end
local output={mobile={},byBuilding={},source='actual SkinnedActors.Definition + AnimalModels.RiderLOD'}
for _,role in ipairs(catalog.mobile)do output.mobile[role]=definition(role)end
for building,role in pairs(catalog.byBuilding)do output.byBuilding[building]=definition(role,building)end
local f=assert(io.open('.local-fixtures/native-editable-selected-bindings.json','wb'));f:write(cjson.encode(output));f:close()
print('NATIVE_EDITABLE_ACTUAL_BINDINGS exported')

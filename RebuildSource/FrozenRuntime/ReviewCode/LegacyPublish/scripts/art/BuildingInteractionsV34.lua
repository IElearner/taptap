-- Compatibility adapter for the existing geometry/save binding.
local D=require('data.BuildingInteractionsV34')
local Art={}
function Art.Applies(b)return b.geometryVersion==34 and D.buildings[b.type]~=nil end
function Art.Items(b)return{{kind='building',entity=b,layer='interaction34',depth=b.y+D.buildings[b.type].footprint[2]-.45}}end
function Art.Draw(view,b,w)return require('art.BuildingScenesV35').Draw(view,b,w)end
return Art

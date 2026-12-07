-- Measured against the existing InteriorsV1 mesh; the furnishings stay put.
-- Weapon smithy rack: x[-2.36,-1.38], z[.665,.964], y[.428,1.858].
-- Walk cells include the worker's 0.18m shoulder/torso clearance.
local rack={}
for row=32,34 do for col=30,37 do rack[#rack+1]={1,row,col}end end
-- Pike rack upright and its boards, measured after the straight-route audit.
for row=36,44 do for col=39,41 do rack[#rack+1]={1,row,col}end end
-- Upper vineyard room: wall piers leave a real doorway at x[-2.47,-1.48].
-- Expanded by 0.18m; retain the doorway centres -2.2, -2.0 and -1.8.
local vineyard={{2,34,32},{2,34,33},{2,34,34},{2,34,35},{2,34,36},{2,34,37},{2,34,38},{2,34,42},{2,34,43},{2,34,44},{2,34,45},{2,34,46},{2,34,47},{2,34,48},{2,35,32},{2,35,33},{2,35,34},{2,35,35},{2,35,36},{2,35,37},{2,35,38},{2,35,42},{2,35,43},{2,35,44},{2,35,45},{2,35,46},{2,35,47},{2,35,48},{2,36,32},{2,36,33},{2,36,34},{2,36,35},{2,36,36},{2,36,37},{2,36,38},{2,36,42},{2,36,43},{2,36,44},{2,36,45},{2,36,46},{2,36,47},{2,36,48}}
-- Existing stair treads/rails occupy the ground underneath their flight.
-- Keep the authored bottom landing at (-4.05,0,5.4) and upper link intact.
for row=33,54 do for col=25,34 do vineyard[#vineyard+1]={1,row,col}end end
local corrections={htWeaponSmithy=rack,htVineyard=vineyard}
-- Full-open leaves remain solid beside the passage. Measured on actual MDL
-- triangles at waist/chest heights with a 0.15m walking clearance.
local openLeaves={htBakery={{1,50,45},{1,50,46},{1,50,54},{1,50,55},{1,51,45},{1,51,46},{1,51,54},{1,51,55},{1,52,45},{1,52,46},{1,52,54},{1,52,55},{1,53,45},{1,53,46},{1,53,54},{1,53,55},{1,54,45},{1,54,46},{1,54,54},{1,54,55},{1,55,45},{1,55,46},{1,55,54},{1,55,55}},htStables={{1,50,34},{1,50,35},{1,51,34},{1,51,35},{1,52,34},{1,52,35},{1,53,34},{1,54,33},{1,54,34},{1,55,33},{1,55,34},{1,56,33},{1,56,34},{1,57,33},{1,57,34}},htSwine={{1,36,32},{1,36,33},{1,37,32},{1,37,33},{1,38,33},{1,39,33},{1,39,34},{1,40,33},{1,40,34},{1,41,33},{1,41,34},{1,42,33},{1,42,34}},htTownHall={{1,50,52},{1,50,53},{1,51,52},{1,51,53},{1,52,52},{1,52,53},{1,53,52},{1,53,53},{1,54,52},{1,54,53},{1,55,53}},htVineyard={{1,50,44},{1,50,45},{1,50,55},{1,50,56},{1,51,44},{1,51,45},{1,51,55},{1,51,56},{1,52,44},{1,52,45},{1,52,55},{1,52,56},{1,53,44},{1,53,45},{1,53,55},{1,53,56},{1,54,44},{1,54,45},{1,54,55},{1,54,56},{1,55,44},{1,55,45},{1,55,55},{1,55,56},{1,56,45},{1,56,55}},htWeaponWorkshop={{1,50,21},{1,50,22},{1,51,21},{1,51,22},{1,51,23},{1,52,22},{1,52,23},{1,52,24},{1,53,22},{1,53,23},{1,53,24},{1,53,25},{1,54,23},{1,54,24},{1,54,25},{1,54,26},{1,55,25},{1,55,26},{1,56,26}}}
for kind,cells in pairs(openLeaves)do
 local target=corrections[kind]or{};corrections[kind]=target
 for _,cell in ipairs(cells)do target[#target+1]=cell end
end
return corrections

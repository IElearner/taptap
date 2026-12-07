-- One role-specific palette across every heading, phase and standing pose.
-- Approved originals remain available for same-frame comparisons.
local C={version=14,root='art/people-clarity-v14/'}
function C.Paths(role,refined)
 if refined==false then return role.atlas,role.plainAtlas,role.idle end
 local base=C.root..role.unitId
 return base..'.png',base..'-plain.png',base..'-idle.png'
end
return C

-- Logical collision and placement use the cells measured from the shipped geology.
local sites={}
for kind,profile in pairs(require('data.DepositsV1'))do
 sites[kind]={resourceKind=profile.resourceKind,oreTile=profile.oreTile,
  collisionCells=profile.collisionCells,coreCollisionCells=profile.coreCollisionCells}
end
return sites

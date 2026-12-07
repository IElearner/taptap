-- New-project catalog adapter. Visual identities and frozen recipes come from the art archive.
local D=require('data.Definitions')
local Space=require('reborn.Space')
local C={definitions=D,buildings={},troops={},wares={}}
local names={htArmorSmithy='铠甲锻造坊',htArmorWorkshop='皮甲工坊',htBarracks='军营',htCoalMine='煤矿',htFarm='农场',htFishermans='渔舍',htInn='旅店',htIronMine='铁矿',htIronSmithy='炼铁坊',htMarket='集市',htMill='磨坊',htSawmill='锯木坊',htSiegeWorkshop='攻城工坊',htStables='马厩',htStore='仓库',htSwine='养猪场',htTannery='制革坊',htTownHall='市政厅',htWatchTower='哨塔',htWeaponSmithy='武器锻造坊',htWeaponWorkshop='木制武器坊'}
local troopNames={utMilitia='民兵',utAxeFighter='斧兵',utSwordFighter='剑士',utLanceCarrier='长矛兵',utPikeman='长枪兵',utBowman='弓手',utCrossbowman='弩手',utScout='轻骑兵',utKnight='骑士',utRogue='游侠',utBarbarian='蛮族战士',utVagabond='游骑兵',utRebel='义军',utWarrior='重装战士'}
function C.Keys(t)local a={}for k in pairs(t)do a[#a+1]=k end;table.sort(a);return a end
for _,kind in ipairs(C.Keys(D.houses))do
 if kind~='htMarket' then
  local d=D.houses[kind];local rows={}
  for y=1,d.height do local row='';for x=1,d.width do local n=d.footprint and d.footprint[y]and d.footprint[y][x]or 1;row=row..(n==0 and'.'or n==2 and'D'or'#')end;rows[y]=row end
  local outputs={}
  for _,r in ipairs(d.recipes or{})do for ware in pairs(r.outputs or{})do outputs[ware]=true end end
  C.buildings[kind]={outputs=outputs,kind=kind,name=names[kind]or d.name,layout=Space.Layout(rows),recipes=d.recipes or{},worker=d.worker,source=d.gather and d.gather.resource,cost=d.cost or{wtTimber=4,wtStone=3}}
 end
end
-- New huts reserve room for the cabin, physical stock and a full-size rest bay.
-- Historical saves keep their original occupied cells and entrance.
C.legacyWoodcuttersLayout=C.buildings.htWoodcutters.layout
C.woodcuttersLayoutV18=Space.Layout({'######','######','###D##'})
C.buildings.htWoodcutters.layout=Space.Layout({'######','######','##D###'})
C.legacySawmillLayout=C.buildings.htSawmill.layout
C.buildings.htSawmill.layout=Space.Layout({'######','##D###'})
function C.Layout(b)
 if b.legacyWarehouseLayout then return b.legacyWarehouseLayout end
 if b.geometryVersion==43 then return require('reborn.WorkflowLayout43').For(b.type)end
 if b.geometryVersion==34 then return require('reborn.BuildingAnimationReview').Layout(b.type)end
 if b.geometryVersion==32 then return require('reborn.BuildingTownReview').Layout(b.type)end
 if b.geometryVersion==31 then return require('reborn.BuildingDesignReview').Layout(b.type)end
 if b.type=='htSawmill'and b.id and b.geometryVersion~=30 then return C.legacySawmillLayout end
 if b.type=='htWoodcutters'and b.id then
  if b.geometryVersion==18 then return C.woodcuttersLayoutV18 end
  if b.geometryVersion~=23 then return C.legacyWoodcuttersLayout end
 end
 return C.buildings[b.type].layout
end
function C.Size(b)local p=C.Layout(b);return p.width,p.height end
for kind,name in pairs(troopNames)do C.troops[kind]={name=name,equipment=D.units[kind].equipment or{wtCopper=10}}end
for kind,d in pairs(D.wares)do C.wares[kind]=d.name or kind end
function C.Recipe(b)return C.buildings[b.type].recipes[b.recipeIndex or 1]end
return C

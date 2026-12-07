-- Read-only mineral inspection. Discovery and quantities remain simulation-owned.
local R={}
local minerals={
 stone={name='石料矿',icon='stone'},coal={name='煤矿',icon='coal'},
 iron={name='铁矿',icon='iron'},gold={name='金矿',icon='gold'},
}
local aliases={rawStone='stone',ironOre='iron',goldOre='gold'}
function R.Resolve(w,id)
 local resource=w.resources[id]
 if not resource or resource.removed then return end
 local kind=resource.kind or resource.type;kind=aliases[kind]or kind
 local mineral=minerals[kind]
 if not mineral or not require('sim.Exploration').IsExplored(w,resource.x,resource.y)then return end
 local building=resource.boundBuildingId and w.buildings[resource.boundBuildingId]
 if building and building.state=='destroyed'then building=nil end
 local amount=resource.quantity or 0
 if building and building.boundDepositIds then amount=require('sim.DepositBinding').Amount(w,building)end
 return {id=id,kind=kind,name=mineral.name,icon='deposit-outcrops-v1/icons/'..mineral.icon..'.png',
  amount=math.max(0,math.floor(amount)),buildingId=building and building.id,
  amountLabel=building and'矿场余量'or'余量',
  status=amount<=0 and'已耗尽'or building and'已设矿场'or'尚未开采'}
end
return R

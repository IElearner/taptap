-- SPDX-License-Identifier: AGPL-3.0-only
-- c24539fd KM_HandLogistics + KM_Points/KM_Utils, not an elapsed-time forecast.
local B={candidateLimit=5,accurateDistance=40,pathCompensation=.9}
function B.Distance(a,b)local dx,dy=math.abs(a.x-b.x),math.abs(a.y-b.y);return math.max(dx,dy)+.41*math.min(dx,dy)end
function B.PathLength(from,path)local total=0;local last=from;for _,p in ipairs(path or{})do total=total+B.Distance(last,p);last=p end;return total end
function B.RouteCost(from,to,path,accurate)if accurate and B.Distance(from,to)<40 then return B.PathLength(from,path)*.9 end;return B.Distance(from,to)end
-- The project shares this persisted generator with World/Economy; it is not
-- claimed to be bit-identical to Delphi KaMRandom. Bounds/formulas are original.
function B.Random(w,n)assert(n>0 and n%1==0,'invalid logistics random bound');w.randomState=((w.randomState or w.seed or 1)*48271)%2147483647;return w.randomState%n end
local distribution={wtIron={htWeaponSmithy=5,htArmorSmithy=5},wtCoal={htIronSmithy=3,htMetallurgists=5,htWeaponSmithy=3,htArmorSmithy=3},wtTimber={htArmorWorkshop=2,htWeaponWorkshop=5},wtCorn={htMill=4,htSwine=5,htStables=3}}
function B.Distribution(w,ware,house)
 local saved=w.wareDistribution and w.wareDistribution[ware] and w.wareDistribution[ware][house]
 if saved~=nil then assert(saved>=0 and saved<=5 and saved%1==0,'invalid ware distribution');return saved end
 return distribution[ware] and distribution[ware][house] or 5
end
function B.HasDistribution(ware,house)return distribution[ware] and distribution[ware][house]~=nil end
function B.Addition(w,bid,random)
 -- A new reserve-only haul does not draw from the shared gameplay RNG.
 if bid.reserveTransfer then return 1250-math.min(200,bid.reserveDeficit*2)end
 random=random or B.Random
 local d,s=bid.d,bid.s;local ware=bid.ware;local addition=0
 local house=not bid.soldier and not bid.worker and d.type~=nil
 local stock=house and ((d.inventory or{})[ware]or 0)or 0
 local distr=house and B.Distribution(w,ware,d.type)or 5
 local rare=house and d.state=='complete' and (bid.doesOrders or d.type=='htIronSmithy') and bid.offerCount<=2 and stock<=1
 -- Scarce iron/timber is ratio-randomized instead of distance prioritized.
 local replacement
 if rare then replacement=5+(5-distr)*4+random(w,16-3*distr)
 elseif house then addition=addition+random(w,16-3*distr) end
 if house and d.state~='complete' then
  local c=d.construction or{};local count,delivered=0,0
  for id,n in pairs(c.required or{})do count=count+n;delivered=delivered+((c.consumed or{})[id]or 0)+((d.inventory or{})[id]or 0)end
  addition=addition-4*(count>0 and math.min(1,delivered/count)or 0)
  if ware=='wtStone' then addition=addition+.1 end
 else addition=addition+random(w,10) end
 if bid.storage or(s.type=='htStore' and not bid.warfare and not bid.emergencyFood)then addition=addition+1000 end
 -- Restocking a warehouse from another warehouse can circulate the same item
 -- forever while a producer remains full. Prefer fresh output when available.
 if bid.storage and s.type=='htStore'then addition=addition+250 end
 -- Restocking affects only warehouse bids in the original low-priority tier.
 if bid.storage and bid.reserveDeficit then addition=addition-math.min(200,bid.reserveDeficit*2)end
 if not bid.basic and house and not bid.storage and not bid.warfare and d.type~='htTownHall'then addition=addition+20*stock end
 if not bid.basic and house and d.type=='htTownHall'then addition=addition+(stock>500 and 5000 or 2)end
 if not bid.basic and house and d.type=='htBarracks'and s.type=='htStore'and stock>50 then addition=addition+10000 end
 if not bid.basic and bid.soldier then addition=addition+random(w,5+(bid.offerCount>0 and math.floor(100/bid.offerCount)or 150))end
 return addition,replacement
end
function B.Less(a,b)
 if a.importance~=b.importance then return a.importance>b.importance end
 if a.cost~=b.cost then return a.cost<b.cost end
 return a.key<b.key -- stable final tie only; random terms already came from source.
end
return B

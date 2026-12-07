local D=require('data.Definitions')
local W={}
local function id(w) local n=w.nextId;w.nextId=n+1;return n end
function W.AddUnit(w,kind,x,y)
 assert(D.units[kind],'unknown unit '..tostring(kind))
 w.randomState=((w.randomState or w.seed or 1)*48271)%2147483647
 local initial=math.floor((D.constants.conditionMax or 2700)*((D.constants.UNIT_CONDITION_BASE or .6)+(D.constants.UNIT_CONDITION_RANDOM or .1)*(w.randomState/2147483647)))
 local u={id=id(w),type=kind,x=x,y=y,alive=true,state='idle',action='idle',direction='S',condition=initial}
 if w.settlementVersion then require('sim.Settlements').Stamp(w,u)end
 w.units[u.id]=u;w.events[#w.events+1]={tick=w.tick,kind='birth',unitId=u.id};return u
end
function W.AddBuilding(w,kind,x,y,completed)
 local d=assert(D.houses[kind],'unknown house '..tostring(kind))
 if not completed then assert(d.cost,'unverified construction cost: '..kind) end
 local b={id=id(w),type=kind,x=x,y=y,state=completed and 'complete' or 'planned',inventory={},reservedIn={},reservedOut={},progress=0,enabled=true,orders={},queue={}}
 if not completed then b.construction={required={},delivered={},consumed={},phase='prepare'};for k,n in pairs(d.cost) do b.construction.required[k]=n end end
 if w.settlementVersion then require('sim.Settlements').Stamp(w,b)end
 w.buildings[b.id]=b;require('sim.Navigation').Invalidate(w);return b
end
function W.New(options)
 options=options or {}
 local layout=not options.empty and options.map~='foundation-v1' and (options.mode=='peace' or options.mode=='conquest')
 local difficulty=layout and options.mode=='peace' and 'normal' or options.difficulty
 local authored=options.mode and require('data.GameModes').Rules(options.mode,difficulty)
 local w={version=1,depositGeometryVersion=1,tick=0,nextId=1,width=options.width or(authored and authored.width)or (options.empty and 64 or 128),height=options.height or(authored and authored.height)or (options.empty and 48 or 96),seed=options.seed or (layout and require('sim.StartingLayout').NextSeed()) or 1,buildings={},units={},resources={},fields={},roads={},terrain={},events={},messages={},stats={},paused=false,speed=1}
 if options.empty then return w end
 -- Explicit new scenario stock, not a universal KaM campaign starting allocation.
 w.scenario='remake-solo-foundation-v1'
 local store=W.AddBuilding(w,'htStore',8,7,true)
 W.AddBuilding(w,'htSchool',15,7,true);local inn=W.AddBuilding(w,'htInn',21,7,true)
 W.AddBuilding(w,'htMoneyHouse',26,7,true)
 -- Opening food is physically stocked at the inn; subtract it from the
 -- scenario warehouse allocation so the settlement total stays unchanged.
 store.inventory={wtTimber=32,wtStone=20,wtCopper=150,wtBread=24,wtCuredMeat=2}
 inn.inventory={wtBread=4,wtCuredMeat=2}
 local N=require('sim.Navigation')
 for _,b in pairs(w.buildings) do local e=N.Entrance(w,b);for x=6,28 do w.roads[x..','..e.y]={x=x,y=e.y,state='complete'} end end
 for y=8,16 do for x=6,28 do if y==16 or x==6 then w.roads[x..','..y]={x=x,y=y,state='complete'} end end end
 -- Only immediately useful general workers; specialist hiring budget is paid as coins.
 local roster={'utSerf','utSerf','utSerf','utSerf','utSerf','utSerf','utBuilder','utBuilder','utBuilder'}
 for i,k in ipairs(roster) do W.AddUnit(w,k,7+(i%10),16) end
 local function resource(kind,x,y,n) local r={id=id(w),kind=kind,type=kind,x=x,y=y,quantity=n};w.resources[r.id]=require('sim.Minerals').New(r) end
 for i=0,11 do resource('tree',4+i*2,24+(i%3),1) end
 for i=0,7 do resource('stone',35+i,23,40) end
 -- The iron face extends two cells north. Keep a real entrance apron for gold.
 -- This generator runs only for new games. Existing deposits retain saved coordinates.
 for i=0,5 do resource('coal',44+i,8,100);resource('gold',44+i,11,100);resource('iron',44+i,17,100) end
 for x=35,48 do for y=34,40 do w.terrain[x..','..y]='water' end end
 for x=35,48,2 do resource('fish',x,34,50) end
 for x=51,53 do resource('brine',x,26,200)end
 w.economyVersion=1
 if options.map~='foundation-v1' then
  w.scenario='chinese-frontier-standard-v1'
  require('sim.Map').Apply(w)
  require('sim.Exploration').Initialize(w)
  local mode=options.mode and require('data.GameModes').Rules(options.mode,difficulty)
  if layout then w.startingResourceLastId=w.nextId-1;w.layoutVersion=2;w.layoutDifficulty=difficulty or 'normal' end
  require('sim.Map').Frontier(w,difficulty,mode)
 end
 if options.mode then require('sim.Campaign').Initialize(w,options.mode,difficulty)
 else require('sim.Difficulty').Apply(w,options.difficulty)end
 if layout then require('sim.StartingLayout').Apply(w);require('sim.DepositGround').Initialize(w) end
 return w
end
return W

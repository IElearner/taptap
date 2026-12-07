-- Farm graphics follow the real gathering instance and the existing indoor appointments.
local F={}
local function bank()
    local data=require('scheme1.ProductionMotion').Bank('htFarm')
    return data and data.rawCarryBinding and data.fieldStations and data
end

function F.CropYaw(x,y)
    return (x*17+y*23)%2*180
end
local directions={'S','E','N','W'}
local axes={S={0,1},E={1,0},N={0,-1},W={-1,0}}
-- The simulation routes the worker to the source tile. The visual edge approach
-- first moves laterally inside that tile, then steps into the adjacent clear tile.
function F.FieldStation(w,source,preferred,cell,passable)
    local data=bank()
    if not data then return end
    local cropYaw=F.CropYaw(source.x,source.y)
    local cx,cz=source.x*cell,source.y*cell
    local world=require('scheme1.World')
    local floor=world.Ground(w,cx,cz)
    local best,score
    for _,direction in ipairs(directions)do
        local row=data.fieldStations[direction..':'..cropYaw]
        local offset=row.feetFromFieldCentre
        local x,z=cx+offset[1],cz+offset[3]
        local axis=axes[direction]
        local bendX,bendZ=axis[1]==0 and x or cx,axis[1]==0 and cz or z
        if (not passable or passable(math.floor(x/cell+.5),math.floor(z/cell+.5)))
            and (not w.heightMap or require('sim.Terrain').DryStep(w,bendX/cell,bendZ/cell,x/cell,z/cell))then
            local height=world.Ground(w,x,z)
            local rank=math.abs(height-floor)+(direction==preferred and 0 or .008)
            if not score or rank<score then
                local at=row.actorContact
                best={action='harvest',sourceId=source.id,facing=direction,feet={x,0,z},
                    contact={x+axis[2]*at[1]+axis[1]*at[3],at[2]+floor-height,z-axis[1]*at[1]+axis[2]*at[3]},
                    resourceModel='wheat_ripe',resourceScale=1,resourceYaw=cropYaw,resourceOrigin={cx,.014,cz},
                    fieldStation=direction..':'..cropYaw,stemTriangle=row.stemTriangle,bend={bendX,0,bendZ}}
                score=rank
            end
        end
    end
    return best
end

-- Preserve progress along a pre-bank saved visual approach. The gather task,
-- its clock, tile ownership, reservations, and the simulation worker stay put.
function F.RestoreField(session,a,u,ppm)
    local plan=a.outdoorPlan
    if u.type~='utFarmer' or not plan or plan.fieldStation or plan.action~='harvest' or not a.field then return end
    local field=u.task and session.view.fields[u.task.resourceId]
    if not field or field.kind~='corn' or field.age<255 then return end
    local space=require('scheme1.Library').cellSize
    local function clear(x,z)return require('sim.Navigation').Passable(session.authority,x,z,false)end
    local fresh=F.FieldStation(session.view,{id=plan.sourceId,x=field.x,y=field.y},plan.facing,space,clear)
    if not fresh then return end
    local original=plan.waypoints
    local route={original[1]}
    for _,point in ipairs({fresh.bend,fresh.feet})do
        local prev=route[#route]
        if math.abs(prev[1]-point[1])+math.abs(prev[3]-point[3])>1e-8 then route[#route+1]=point end
    end
    fresh.waypoints=route;fresh.bend=nil
    local px,pz=a.field.x/ppm,a.field.y/ppm
    local oldLength,projected,nearest=0,0,math.huge
    for i=2,#original do
        local p,q=original[i-1],original[i]
        local dx,dz=q[1]-p[1],q[3]-p[3];local length=math.sqrt(dx*dx+dz*dz)
        if length>0 then
            local t=math.min(1,math.max(0,((px-p[1])*dx+(pz-p[3])*dz)/(length*length)))
            local error=(px-p[1]-dx*t)^2+(pz-p[3]-dz*t)^2
            if error<nearest then nearest=error;projected=oldLength+t*length end
            oldLength=oldLength+length
        end
    end
    local fraction=oldLength>0 and projected/oldLength or 1
    if not (a.fieldEntering or a.fieldReturning) then fraction=1 end
    local length=0
    for i=2,#route do local x,z=route[i][1]-route[i-1][1],route[i][3]-route[i-1][3];length=length+math.sqrt(x*x+z*z)end
    local step=length*fraction
    for i=2,#route do
        local p,q=route[i-1],route[i];local x,z=q[1]-p[1],q[3]-p[3]
        local size=math.sqrt(x*x+z*z)
        if step<=size or i==#route then
            local t=math.min(1,step/size)
            a.field.x=(p[1]+x*t)*ppm;a.field.y=(p[3]+z*t)*ppm
            a.fieldIndex=a.fieldReturning and i-1 or i
            break
        end
        step=step-size
    end
    a.outdoorPlan=fresh;a.fieldTraversal=nil
end

function F.Raw(u,b)
    local item=u.carry
    return u.type=='utFarmer' and b.type=='htFarm' and type(item)=='table' and item.ware=='wtCorn'
        and item.raw==true and item.fieldHarvestBundle==true and item.destId==b.id and bank()~=nil
end

-- Only the worker bringing the processed item from this bench uses the new cabinet stance.
function F.StockFeet(b,u,ware,slot,fallback)
    if b.type~='htFarm' or u.type~='utFarmer' or ware~='wtCorn' or not slot then return fallback end
    local data=bank()
    local row=data and data.workerOutputStances[slot.index]
    return row and row.group==slot.group and row.feet or fallback
end

function F.BenchOrdinal(kind,mode,ware,n,data)
    if kind~='htFarm' or ware~='wtCorn' or not bank() then return n end
    if mode=='placeMaterial' and not data.fieldHarvestBundle then return end
    -- There is one physical transfer position. Each booked lot uses it once.
    if mode=='collectOutput' then return 1 end
    return n
end

function F.FinishCount(u,b,t)
    if u.type=='utFarmer' and b.type=='htFarm' and bank() then return t.outputs and t.outputs.wtCorn end
end

function F.FinishedVisible(part,a)
    if not part.sequentialFarmOutput or not a or not a.farmOutputCount or not (a.key or ''):match('^finish:')then return end
    local put=(a.outputsPlaced or{}).wtCorn or 0
    return a.materialPlaced and a.carryWare~='wtCorn' and put<a.farmOutputCount
end

local rawSlot={group='fieldBundle',index=1,ware='wtCorn',sourceKind='htFarm',sourceRecipe='wtCorn',
    prop='grainSheaf',scale=1}
function F.ApplyPose(p,u,b,w)
    if not b or b.type~='htFarm' or u.type~='utFarmer' or not bank()then return end
    if p.carry=='wtCorn' and F.Raw(u,b) and not (p.cargoVisual and p.cargoVisual.group=='bench') then
        p.cargoVisual=rawSlot
        if p.mode=='work' and p.outdoorWork and p.fieldAction=='harvest' and u.task and u.task.acquired then
            p.mode='idle';p.outdoorWork=false;p.crouch=false
        elseif p.mode=='work' and p.outdoorWork and p.fieldAction=='harvest' then
            -- A single real sheaf can represent up to three lots on the same trip.
            -- Set it beside the worker while his two hands return to the sickle.
            local axis=axes[p.direction] or axes.N
            local x=p.position[1]-.44*axis[2]-.14*axis[1]
            local z=p.position[3]+.44*axis[1]-.14*axis[2]
            p.farmParkedSheaf={x,require('scheme1.World').Ground(w,x,z),z}
            p.carry=nil
        end
    end
    if p.mode=='work' and not p.outdoorWork and u.inBuildingId==b.id and u.task
        and u.task.kind=='production' and p.stationProfile and p.stationProfile.outputs and p.stationProfile.outputs.wtCorn
        and p.toolsHeld and p.toolsHeld[1]then
        p.productionWorkClip=bank().shortWorkBinding.clip
    end
end

-- Restore visual-only saved appointments without resetting their timer, ownership
-- or ledger. A finished shipment made before this bank opened may contain 1–3 lots.
function F.RestoreQueue(a,u,b)
    if b.type~='htFarm' or u.type~='utFarmer' or not bank() then return end
    if not u.task or not a.queue then return end
    local finishing=(a.key or ''):match('^finish:')~=nil
    if finishing then a.farmOutputCount=F.FinishCount(u,b,u.task) end
    local preparing=(a.key or ''):match('^prepare:')~=nil
    local bundled=F.Raw(u,b) or u.task.script=='gsFarmerCorn' and u.task.acquired and (u.task.fieldTripCount or 0)>0
    local source
    for i,step in ipairs(a.queue)do
        local d=step.data
        if d and d.ware=='wtCorn' and (preparing or finishing) then
            local raw=preparing and step.mode=='placeMaterial' and bundled
            if raw or finishing and step.mode=='collectOutput' then
                local mark=bank().benchBindings[step.mode][1]
                local slot={group='bench',index=1,ware=d.ware,sourceKind=b.type,sourceRecipe='wtCorn',clip=mark.clip,
                    origin=mark.origin,rotation=mark.rotation,scale=mark.scale,prop=mark.prop,
                    handL=mark.handL,handR=mark.handR,yawDeg=mark.yawDeg}
                d.slot=slot
                if raw then d.fieldHarvestBundle=true else d.cargoVisual=slot;source=slot end
                if a.step==i and a.atStep then a.transferSlot=slot end
                if finishing and a.carryWare=='wtCorn' and i<=(a.step or 1)then a.cargoVisual=slot end
                step.at=mark.feet
            elseif finishing and step.mode=='put' then
                step.at=F.StockFeet(b,u,d.ware,d.slot,step.at)
                if i==a.step and a.atStep then a.transferSourceVisual=source end
            end
            if a.step==i then
                local target=step.at
                if a.atStep and target then
                    local p=a.point
                    if p and (p[1]~=target[1] or p[2]~=target[2] or p[3]~=target[3])then
                        a.point={table.unpack(target)};a.path=nil;a.traversal=nil
                    end
                elseif a.path and #a.path>0 and target then
                    local last=a.path[#a.path]
                    if last[1]~=target[1] or last[3]~=target[3]then a.path=nil;a.index=nil end
                end
            end
        end
    end
end
return F

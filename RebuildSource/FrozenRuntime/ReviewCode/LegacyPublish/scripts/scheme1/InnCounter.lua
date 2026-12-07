-- Room coordinates are metres on the inn's continuous porch planks. The
-- seating aisle is in front of the tables; the counter uses their rear aisle.
local C={}
local floorY=.065
local aisleZ=2.23
local westX=-11.25
local function clone(value)
    local copy={};for k,v in pairs(value)do copy[k]=v end;return copy
end
function C.Navigation(original)
    local plan=clone(original);plan.layers=clone(original.layers)
    local layer=clone(original.layers[1]);plan.layers[1]=layer
    layer.rows=clone(layer.rows);layer.heights=clone(layer.heights)
    -- Reopen the single floor row behind the tables which the old projecting
    -- wall cabinets had blocked. Keep the porch posts and chair rows intact.
    local row=math.floor((2.2-plan.z0)/plan.step+.5)+1
    local first=math.floor((-10.6-plan.x0)/plan.step+.5)+1
    local last=math.floor((-4.2-plan.x0)/plan.step+.5)+1
    local line=layer.rows[row]
    for col=first,last do
        if line:sub(col,col)=='#'then layer.heights[#layer.heights+1]={row,col,floorY}end
    end
    layer.rows[row]=line:sub(1,first-1)..string.rep('.',last-first+1)..line:sub(last+1)
    return plan
end
function C.Route(plan,from,to,leaving)
    local nav=require('scheme1.Navigation')
    local rack,door=to,from
    if leaving then rack,door=from,to end
    local stops={door}
    local diagonal={}
    local function add(point,measured)
        stops[#stops+1]=point;diagonal[#stops-1]=measured
    end
    if math.abs(door[1]+9.8)<.0001 and math.abs(door[3]-4.2)<.0001 then
        -- Round the corner of the first dining table. This small flat-floor
        -- turn keeps an unloaded arm clear of the tabletop on departure.
        add({-10.37,floorY,4.14},true)
        add({-10.65,floorY,4.2},true)
    end
    add({westX,floorY,door[3]})
    add({westX,floorY,aisleZ})
    -- Square up gradually along the window. Turning to walk a few centimetres
    -- toward the front post would swing a carried barrel into its timber.
    add({rack[1]-.55,floorY,aisleZ})
    add(rack,true)
    local route={from}
    for i=1,#stops-1 do
        local start=leaving and #stops+1-i or i
        local finish=leaving and start-1 or start+1
        if diagonal[math.min(start,finish)] then
            route[#route+1]=stops[finish]
        else
            local part,reason=nav.Route(plan,stops[start],stops[finish])
            if not part then return nil,reason end
            for j=2,#part do route[#route+1]=part[j]end
        end
    end
    return route
end
return C

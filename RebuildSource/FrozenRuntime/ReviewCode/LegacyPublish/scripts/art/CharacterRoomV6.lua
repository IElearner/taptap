-- Pure review model. The shipped fixture is separate from every gameplay save.
local Walk=require('art.AllWalkV6')
local Movement=require('reborn.Movement')
local R={}
function R.Speed()return Movement.PixelsPerSecond()end
function R.Validate(f)
    assert(f.kind=='character_walk_review_v6'and#f.actors==#Walk.roster,'wrong review fixture')
    assert(#f.route.vertices==4,'rectangle required')
    local a,b,c,d=table.unpack(f.route.vertices)
    assert(a.y==b.y and b.x==c.x and c.y==d.y and d.x==a.x and a.x<b.x and a.y<d.y,'axis aligned clockwise rectangle required')
    local seen={}
    for i,actor in ipairs(f.actors)do
        assert(actor.unit_id==Walk.roster[i].unitId and not seen[actor.unit_id],'duplicate or missing role')
        assert(actor.distance_offset>=0 and actor.phase_offset>=0,'negative offset');seen[actor.unit_id]=true
    end
    return f
end
function R.Load()
    local file=assert(cache:GetFile('test-scenes/character-room-v6.json'),'review fixture missing')
    local lines={};while not file:IsEof()do lines[#lines+1]=file:ReadLine()end;file:Close()
    return R.Validate(cjson.decode(table.concat(lines,'\n')))
end
function R.New(fixture)
    return {fixture=R.Validate(fixture),time=0,paused=false,rate=1,selected=1,secondary=true,showRoute=true}
end
function R.Perimeter(f)
    local a,b,c=f.route.vertices[1],f.route.vertices[2],f.route.vertices[3]
    return 2*(b.x-a.x+c.y-b.y)
end
function R.AtDistance(f,distance)
    local a,b,c,d=table.unpack(f.route.vertices);local width=b.x-a.x;local height=c.y-b.y
    local s=distance%R.Perimeter(f)
    if s<width then return a.x+s,a.y,'right'
    elseif s<width+height then return b.x,b.y+s-width,'down'
    elseif s<width*2+height then return c.x-(s-width-height),c.y,'left'
    else return d.x,d.y-(s-width*2-height),'up'end
end
function R.Actor(state,index)
    local actor=state.fixture.actors[index]
    local x,y,direction=R.AtDistance(state.fixture,actor.distance_offset+state.time*R.Speed())
    return {x=x,y=y,direction=direction,phase=Walk.FrameForTime(state.time+actor.phase_offset),unitId=actor.unit_id,index=index}
end
function R.Tick(state,dt)
    if not state.paused then state.time=state.time+math.max(0,dt)*state.rate end
end
function R.Action(state,action)
    if action=='pause'then state.paused=not state.paused
    elseif action=='step'then state.paused=true;state.time=(math.floor(state.time/Walk.frameSeconds+1e-7)+1)*Walk.frameSeconds
    elseif action=='next'then state.selected=state.selected%#Walk.roster+1
    elseif action=='previous'then state.selected=(state.selected-2)%#Walk.roster+1
    elseif action=='secondary'then state.secondary=not state.secondary
    elseif action=='route'then state.showRoute=not state.showRoute
    elseif action=='reset'then state.time=0;state.paused=false
    elseif action=='corner'then
        -- Jump to the next side for review, retaining the current gait phase.
        local actor=state.fixture.actors[state.selected]
        local f=state.fixture;local a,b,c=table.unpack(f.route.vertices);local width=b.x-a.x;local height=c.y-b.y
        local s=(actor.distance_offset+state.time*R.Speed())%R.Perimeter(f)
        local nextCorner=s<width and width or s<width+height and width+height or s<width*2+height and width*2+height or R.Perimeter(f)
        local jump=(nextCorner-s)/R.Speed()
        state.time=state.time+math.ceil(jump/.5)*.5
    end
end
return R

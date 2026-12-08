-- Real frozen room/tool nodes and source parking pass; no authority edits.
return function(SDK,R,n)
 local function copy(t)local v={};for k,x in pairs(t or{})do v[k]=x end;return v end
 local Codec=require('platform.Codec');local Game=require('sim.Game')
 local function authority()return Codec.Encode({world=Game.Snapshot(n.authority),actors=n.actors,cargo=n.cargo},7)end
 local before=authority();local w=setmetatable({buildings={}},{__index=n.view})
 for id,b in pairs(n.view.buildings)do w.buildings[id]=copy(b)end
 local s={world=w,native=n,buildings={},time=w.tick*.1,options={quality='high'}}
 for id,b in pairs(w.buildings)do s.buildings[id]={building=b,definition=require('scheme1.World').Definition(b)}end
 R.BeforeActors(s)
 local chosen,view
 for id,v in pairs(R.Views())do if v.building.type=='htBrewery'and v.tools[1]then chosen=id;view=v;break end end
 assert(chosen,'Real adopted brewery room/tool required')
 local b=w.buildings[chosen];b.workflowActor=copy(b.workflowActor);b.workflowActor.toolsHeld=copy(b.workflowActor.toolsHeld);b.workflowActor.toolsHeld[1]=true
 local item=view.tools[1];local node=item.tool;local key=node.key;local owner=node.parent
 local station=view.definition.toolStations[1];local prop=station.nativeProp or station.prop
 R.BeforeActors(s);assert(not node.enabled,'Original room pass must hide the held tool parking node')
 local actor={definition={},visible=true};local pose={visible=true,mode='work'}
 local record={tool1={prop=prop,socket='ToolSocketR',SourceNodeKey=key}}
 local shown=SDK.Actor(actor,pose,record,901)
 assert(node.enabled and shown.tool1.graph[key].enabled,'Original Attach toolN enable must reach exported graph')
 assert(actor.objectAttachmentNodes.tool1==node and node.parent==owner and not node.removed,'Borrow original room node; do not clone/reparent/remove it')
 local shownGraph=shown.tool1
 local heldRooms=R.Frame(s,{[901]=actor});local heldRoom={rooms={[tostring(chosen)]=heldRooms.rooms[tostring(chosen)]},heldSourceNodes={}}
 R.BeforeActors(s);assert(not node.enabled,'Room pass hides the borrowed source again on next frame')
 pose.visible=false;SDK.Actor(actor,pose,record,901);assert(not node.enabled,'Invisible actor cannot force tool visible')
 pose.visible=true;SDK.Actor(actor,pose,{cargo=record.tool1},901);assert(not node.enabled,'Non-tool attachment cannot be force enabled')
 SDK.Actor(actor,pose,{dining=record.tool1},901);assert(not node.enabled,'Dining visibility/ownership remains source-controlled')
 shown=SDK.Actor(actor,pose,record,901);assert(node.enabled and shown.tool1.nodeKey==key)
 -- Simulate the completed native frame transform; the original room return
 -- pass must restore its real parked transform without touching authority.
 node.worldPosition=Vector3(100,200,300)
 SDK.Actor(actor,pose,{},901);assert(not node.removed and node.parent==owner)
 b.workflowActor.toolsHeld[1]=false;R.BeforeActors(s)
 assert(node.enabled and(node.position-item.park).length<1e-6 and node.key==key,'Original room pass must return the same node to its parked location')
 assert(before==authority(),'Held-tool presentation must not change world, actors or cargo')
 local parkedRooms=R.Frame(s,{})
 return{building=chosen,prop=prop,nodeKey=key,shown=shownGraph,heldRoom=heldRoom,parkedRoom={rooms={[tostring(chosen)]=parkedRooms.rooms[tostring(chosen)]},heldSourceNodes={}},parked={nodeKey=key,graph=SDK.ExportGraph({node})},authorityUnchanged=true,realRoom=true,hiddenThenBorrowedThenParked=true,nonToolVisibilityPreserved=true,invisibleGuard=true}
end

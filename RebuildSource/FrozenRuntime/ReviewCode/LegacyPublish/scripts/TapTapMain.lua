-- Canonical production entry, shared by direct and default Maker launches.
local Router=require('reborn.ScreenRouter')
local Menu=require('reborn.StartMenu')
local Scene=require('scheme1.Scene')
local Entry={}
local router,node,receiver
function Entry.Start()
    local function home()router:Request('menu')end
    router=Router.New({
        menu={Start=function()
            Menu.Start({only3D=true,
                onNewGame=function(spec)router:Request('world3d',{normalPlay=true,releaseGame=true,campaign=spec.mode,difficulty=spec.difficulty,seed=spec.seed})end,
                onGame=function()router:Request('world3d',{normalPlay=true})end,
                onConstructionReplay=function()router:Request('world3d',{normalPlay=true,constructionReplay=true})end,
                onStoneRoadReview=function()router:Request('world3d',{normalPlay=true,productionScenario=true,roadReview=true,roadCheckpoint='world'})end,
                onProductionScenario=function()router:Request('world3d',{normalPlay=true,productionScenario=true})end,
                onCastReview=function()router:Request('world3d',{castReview=true})end,
                onContinue=function(slot)router:Request('world3d',{normalPlay=true,releaseGame=true,loadSaved=true,saveSlot=slot,campaign='peace'})end,
                onConquestReview=function()router:Request('world3d',{normalPlay=true,releaseGame=true,conquestReview=true,campaign='conquest',difficulty='normal'})end,
                onPeace300Review=function()router:Request('world3d',{normalPlay=true,releaseGame=true,peace300Review=true,campaign='peace',difficulty='normal',environmentAtmosphere=true,environmentDetail=true})end,
                onLegacyContinue=function()router:Request('world3d',{normalPlay=true,releaseGame=true,loadSaved=true,legacySave=true})end})
        end,Stop=Menu.Stop},
        world3d={Start=function(options)options.onExit=home;options.onRestart=function(spec)router:Request('world3d',{normalPlay=true,releaseGame=true,campaign=spec.mode,difficulty=spec.difficulty,seed=spec.seed})end;options.onRoadCheckpoint=function(point)router:Request('world3d',{normalPlay=true,productionScenario=true,roadReview=true,roadCheckpoint=point})end;Scene.Start(options)end,Stop=Scene.Stop}
    })
    router:Open(_G.RebornBootScene or'menu')
    node=Node();receiver=node:CreateScriptObject('LuaScriptObject')
    receiver:SubscribeToEvent('Update',function()router:Update()end)
    _G.RebornApp={router=router,Navigate=function(name,options)router:Request(name,options)end}
end
function Entry.Stop()
    if receiver then receiver:UnsubscribeFromAllEvents();receiver=nil end
    if node then node:Dispose();node=nil end
    if router then router:Stop();router=nil end
    _G.RebornApp=nil
end

-- The engine calls these globals when this file is the direct entry.
function Start() Entry.Start() end
function Stop() Entry.Stop() end
return Entry

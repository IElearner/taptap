-- Opt-in, on-device frame diagnostics. No network upload or GPU-time estimate.
local UI=require('urhox-libs/UI')
local Theme=require('reborn.JrpgTheme')
local P={}
local modes={normal='正常',pause='暂停模拟',no3d='停止3D绘制',low='低分辨率'}
local timer=GetTime()
local function now()return timer:GetElapsedTime()*1000 end
local function enabled(s)return s and s.performance and s.performance.active end
function P.Clock(s)if enabled(s)then return now()end end
function P.Record(s,key,started)
 if started then
  local p=s.performance;p.pending[key]=(p.pending[key]or 0)+now()-started
 end
end
-- Coarse phase timings are enabled only while this panel is open. No
-- per-person timing callbacks or engine hooks are added to ordinary gameplay.
function P.StepProfile(s)
 if not enabled(s)then return nil end
 local p=s.performance
 if not p.stepProfile then
  p.stepProfile={now=now,coarse=true,record=function(name,ms)
   local pending=p.pending
   pending.stages=pending.stages or{};pending.stageCalls=pending.stageCalls or{}
   pending.stages[name]=(pending.stages[name]or 0)+ms
   pending.stageCalls[name]=(pending.stageCalls[name]or 0)+1
  end}
 end
 p.pending.simulationSteps=(p.pending.simulationSteps or 0)+1
 return p.stepProfile
end
local function stats(samples)
 local n,ms,slow,worst,update,sim,view,ui=0,0,0,0,0,0,0,0
 local times,stages,calls={},{},{}
 local simulationSteps=0
 for _,r in ipairs(samples)do
  simulationSteps=simulationSteps+(r.simulationSteps or 0)
  for k,v in pairs(r.stages or{})do stages[k]=(stages[k]or 0)+v end
  for k,v in pairs(r.stageCalls or{})do calls[k]=(calls[k]or 0)+v end
  n=n+1;ms=ms+r.ms;times[n]=r.ms;worst=math.max(worst,r.ms)
  if r.ms>50 then slow=slow+1 end
  update=update+(r.update or 0);sim=sim+(r.sim or 0);view=view+(r.view or 0);ui=ui+(r.ui or 0)
 end
 table.sort(times)
 if n==0 then return {frames=0}end
 local phaseTimings={}
 for k,total in pairs(stages)do phaseTimings[k]={msPerFrame=total/n,callsPerFrame=(calls[k]or 0)/n,msPerCall=total/math.max(1,calls[k]or 0)}end
 return {simulationStepsPerFrame=simulationSteps/n,simulationStageTimings=phaseTimings,frames=n,fps=ms>0 and n*1000/ms or 0,meanMs=ms/n,p95Ms=times[math.ceil(n*.95)],
  longestMs=worst,over50ms=slow,updateMs=update/n,simulationMs=sim/n,viewUpdateMs=view/n,uiMs=ui/n}
end
local function phase(s)
 local p=s.performance
 local row={mode=p.mode,label=modes[p.mode],elapsedMs=now()-p.phaseStart,last5Seconds=stats(p.samples),
  startTick=p.startTick,endTick=s.world.tick,simulationPaused=s.world.paused,
  drawing=p.lastDrawing,resolution=p.lastResolution,resourceCacheBytes=p.cacheBytes,luaHeapKiB=p.luaKiB}
 row.camera={yaw=s.yaw,pitch=s.pitch,span=s.span,focusX=s.focusX,focusZ=s.focusZ,selectedId=s.selectedId}
 local moving={}
 for _,r in ipairs(p.samples)do if r.moving then moving[#moving+1]=r end end
 row.gesturesLast5Seconds=stats(moving)
 return row
end
local function archive(s)
 local p=s.performance
 if #p.samples>0 then
  p.history[#p.history+1]=phase(s)
  if #p.history>16 then table.remove(p.history,1)end
 end
end
function P.Reset(s)
 if not enabled(s)then return end
 local p=s.performance
 archive(s);p.samples={};p.pending={};p.lastEnd=now();p.phaseStart=p.lastEnd
 p.startTick=s.world.tick;p.nextRefresh=0
end
function P.SetMode(s,mode)
 if not enabled(s)or not modes[mode]then return false end
 local p=s.performance
 if mode~='normal'and mode~='pause'and not s.sceneSurface then
  p.notice='当前视图不支持此对照项';return false
 end
 archive(s)
 if p.mode=='pause'then s.world.paused=p.pauseBefore;p.pauseBefore=nil end
 if p.mode=='low'and s.sceneSurface then s.sceneSurface.limit=p.limitBefore;p.limitBefore=nil end
 if s.sceneSurface then s.sceneSurface.surface:SetUpdateMode(SURFACE_UPDATEALWAYS)end
 p.mode=mode;p.freezeTexture=nil
 if mode=='pause'then p.pauseBefore=s.world.paused;s.world.paused=true
 elseif mode=='low'then p.limitBefore=s.sceneSurface.limit;s.sceneSurface.limit=512
 elseif mode=='no3d'then p.freezeTexture=s.sceneSurface.texture end
 p.samples={};p.pending={};p.lastEnd=now();p.phaseStart=p.lastEnd;p.startTick=s.world.tick;p.nextRefresh=0
 p.notice=mode=='no3d'and'三维画面暂时冻结；仍可拖动镜头。'or'保持同一视角，每项拖动约 10 秒。'
 return true
end
function P.BeforeUpdate(s)
 if enabled(s)and s.performance.mode=='pause'then s.world.paused=true end
end
function P.ApplyRenderMode(s)
 if not enabled(s)or s.performance.mode~='no3d'or not s.sceneSurface then return end
 local p,v=s.performance,s.sceneSurface
 if v.surface:GetUpdateMode()~=SURFACE_MANUALUPDATE then v.surface:SetUpdateMode(SURFACE_MANUALUPDATE)end
 if p.freezeTexture~=v.texture then
  -- An inspection or resize replaced the target: produce one valid image.
  p.freezeTexture=v.texture;v.surface:QueueUpdate()
 end
end
function P.Frozen(s)return enabled(s)and s.performance.mode=='no3d'end
function P.BlocksInput(s,x,y)
 if not enabled(s)or not s.performance.panel then return false end
 local r=s.performance.panel:GetAbsoluteLayout();local scale=UI.GetScale()
 x,y=x/scale,y/scale
 return x>=r.x and x<=r.x+r.w and y>=r.y and y<=r.y+r.h
end
local function report(s)
 local p=s.performance;local phases={}
 for _,r in ipairs(p.history)do phases[#phases+1]=r end
 phases[#phases+1]=phase(s)
 return {schema=1,version=require('reborn.StartMenu').Version(),phases=phases,
  quality={fxaa=s.zone and s.zone:GetFXAAEnabled(),textureFilter=s.sceneSurface and s.sceneSurface.texture:GetFilterMode(),textures=require('scheme1.VisualQuality').FilteringState()},
  display={width=graphics:GetWidth(),height=graphics:GetHeight(),dpr=graphics:GetDPR()},
  notes={'Frame intervals are wall-clock time between EndRendering callbacks, not the clamped simulation timestep.',
   'Update, simulation and view are nested main-thread wall-clock sections, not pure CPU or GPU time.',
   'GPU timing and total process/VRAM memory are unavailable. Resource-cache bytes are not total app memory.',
   'All frame and draw metrics include this diagnostic panel. Each mode keeps only its last five seconds.',
   'No-3D mode freezes 3D rendering; simulation and view preparation still run.',
   'Pause also reuses stationary presentation poses; its benefit is not exclusively simulation time.',
   'Simulation phase timings are nested coarse measurements with diagnostics overhead; they are not additive.'}}
end
function P.Report(s)if enabled(s)then return report(s)end end
function P.Export(s)
 if not enabled(s)then return end
 local p=s.performance;local text=cjson.encode(report(s))
 local copied=false
 if _G.ui then
  local ok,value=pcall(function()
   _G.ui.useSystemClipboard=true;_G.ui:SetClipboardText(text)
   return _G.ui:GetClipboardText()==text
  end)
  copied=ok and value
 end
 print('PERFORMANCE_REPORT',text)
 p.notice=copied and'已复制诊断数据，也已输出运行日志。'or'已输出运行日志；也可截图本面板。'
 p.nextRefresh=0
 return text
end
function P.Refresh(s)
 if not enabled(s)then return end
 local p=s.performance;local at=now()
 if at<p.nextRefresh then return end
 p.nextRefresh=at+1000;p.cacheBytes=cache:GetTotalMemoryUse();p.luaKiB=collectgarbage('count')
 local q=stats(p.samples);local d=p.lastDrawing or{};local v=s.sceneSurface
 local text='正在采样，请拖动地图…'
 if q.frames>1 then
  text=string.format('近5秒 %.1f FPS · P95 %.0f ms\n卡顿>50ms %d/%d · 最长 %.0f ms\n更新 %.1f ms · 模拟 %.1f ms (%.1f步)\n显示更新 %.1f ms · UI %.1f ms\n3D绘制 %d · 总绘制 %d · 三角 %.1f万\n资源缓存 %.1f MiB · Lua %.1f MiB\n3D %d×%d · %s · 模拟%s',
   q.fps,q.p95Ms,q.over50ms,q.frames,q.longestMs,q.updateMs,q.simulationMs,q.simulationStepsPerFrame,q.viewUpdateMs,q.uiMs,
   d.worldBatches or 0,d.totalBatches or 0,(d.triangles or 0)/10000,p.cacheBytes/1048576,p.luaKiB/1024,
   v and v.width or graphics:GetWidth(),v and v.height or graphics:GetHeight(),modes[p.mode],s.world.paused and'暂停'or'运行')
 end
 p.readout:SetText(text);p.hint:SetText(p.notice)
 for key,b in pairs(p.buttons)do b:SetDisabled(key==p.mode)end
 local scale=UI.GetScale();local width,height=graphics:GetWidth()/scale,graphics:GetHeight()/scale
 local sizeKey=width..':'..height
 if p.sizeKey~=sizeKey then
  p.sizeKey=sizeKey;p.panel:SetStyle({width=math.min(356,width-12),height=math.min(326,height-110)})
 end
end
function P.EndFrame(s)
 if not enabled(s)then return end
 local p=s.performance;local at=now();local r=p.pending;p.pending={}
 r.ms=at-p.lastEnd;r.at=at;r.moving=s.cameraMoving==true;p.lastEnd=at
 p.samples[#p.samples+1]=r
 while #p.samples>600 or #p.samples>1 and p.samples[1].at<at-5000 do table.remove(p.samples,1)end
 p.lastDrawing={worldBatches=renderer:GetNumBatches(),totalBatches=graphics:GetNumBatches(),triangles=renderer:GetNumPrimitives()}
 local v=s.sceneSurface;p.lastResolution={v and v.width or graphics:GetWidth(),v and v.height or graphics:GetHeight()}
 P.Refresh(s)
end
function P.Close(s)
 if not enabled(s)then return end
 local p=s.performance
 P.SetMode(s,'normal');p.active=false
 if UI.Render==p.renderWrapper then UI.Render=p.renderOriginal end
 if p.panel then p.panel:Destroy();p.panel=nil end
 p.readout,p.hint,p.buttons,p.renderWrapper,p.renderOriginal=nil,nil,nil,nil,nil
end
function P.Toggle(s)
 if enabled(s)then P.Close(s);return end
 local p=s.performance or{history={}};s.performance=p;p.active=true;p.mode='normal';p.samples={};p.pending={};p.buttons={};p.sizeKey=nil
 p.notice='保持同一视角，每项拖动约 10 秒。'
 local function button(id,text,callback,width)
  return UI.Button{id=id,text=text,width=width or'48%',height=28,fontSize=11,backgroundColor=Theme.surface,textColor=Theme.light,onClick=callback}
 end
 local function modeButton(mode)
  local b=button('performance-'..mode,modes[mode],function()P.SetMode(s,mode)end)
  p.buttons[mode]=b;return b
 end
 local function row(a,b)return UI.Panel{height=28,width='100%',flexDirection='row',justifyContent='space-between',children={a,b}}end
 p.readout=UI.Label{text='正在采样，请拖动地图…',fontSize=11,lineHeight=1,verticalAlign='top',width='100%',height=144,fontColor=Theme.light}
 p.hint=UI.Label{text=p.notice,fontSize=10,width='100%',whiteSpace='normal',fontColor=Theme.gold}
 local content=UI.ScrollView{width='100%',height='100%',scrollX=false,padding=8,children={
   UI.Panel{width='100%',gap=5,children={
    UI.Panel{height=28,width='100%',flexDirection='row',justifyContent='space-between',children={
     UI.Label{text='性能检测 · 近5秒',fontSize=13,fontColor=Theme.gold},button('performanceClose','关闭',function()P.Close(s)end,48)}},
    p.readout,row(modeButton('normal'),modeButton('pause')),row(modeButton('no3d'),modeButton('low')),
    row(button('performanceReset','重测本项',function()P.Reset(s)end),button('performanceExport','复制诊断',function()P.Export(s)end)),
    p.hint,UI.Label{text='GPU耗时未直接测量；缓存不是总内存。',fontSize=10,width='100%',whiteSpace='normal',fontColor=Theme.muted}}}}}
 p.panel=UI.Panel{id='performancePanel',position='absolute',left=6,top=54,width=356,height=326,
  backgroundColor=Theme.ink,borderWidth=1,borderColor=Theme.gold,children={content}}
 require('scheme1.HudRenderCache').Attach(p.panel,content)
 s.hud.root:AddChild(p.panel)
 p.renderOriginal=UI.Render
 p.renderWrapper=function(...)
  local began=now();local a,b=p.renderOriginal(...);P.Record(s,'ui',began);return a,b
 end
 UI.Render=p.renderWrapper
 P.Reset(s);P.Refresh(s)
end
return P

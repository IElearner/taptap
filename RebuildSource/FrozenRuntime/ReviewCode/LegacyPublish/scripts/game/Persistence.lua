local Store=require('game.Storage')
local Game=require('sim.Game')
local P={};local slots
local function valid(slot)return slot=='auto'or slot=='quick'or type(slot)=='number'and slot>=1 and slot<=3 and slot%1==0 end
function P.List()
 if not slots then local saved=Store.Read('slots');slots=type(saved)=='table'and saved.version==1 and type(saved.slots)=='table'and saved.slots or{} end
 return slots
end
function P.Write(session,slot,camera)
 if session.bundledReview then return false,'测试城镇不覆盖个人存档。'end
 slot=slot or'quick';if slot=='1'or slot=='2'or slot=='3'then slot=tonumber(slot)end
 if not valid(slot)then return false,'未知存档位置。'end
 local w=session.authority;local ok,why=Game.Check(w)
 if not ok then return false,'当前进度未通过校验，原存档已保留。'end
 local data={version=1,world=Game.Snapshot(w),actors=session.actors,cargo=session.cargo,camera=camera}
 local saved,message=Store.Write('save-'..slot,data);if not saved then return false,message end
 local population=0;for _,u in pairs(w.units)do if u.alive and(u.team or'player')=='player'then population=population+1 end end
 local c=w.campaign
 local info={slot=slot,tick=w.tick,mode=c and c.mode or'frontier',difficulty=w.difficulty or'normal',population=population,seed=w.seed}
 local list=P.List();list[tostring(slot)]=info;list.latest=tostring(slot)
 local indexed,problem=Store.Write('slots',{version=1,slots=list})
 if not indexed then return false,problem end
 return true,slot=='auto'and'已自动保存'or'进度已保存。'
end
function P.Read(slot)
 local list=P.List();slot=slot or list.latest
 if slot=='1'or slot=='2'or slot=='3'then slot=tonumber(slot)end
 if not valid(slot)then return nil,'尚无存档。','missing'end
 local data,_,_,reason=Store.Read('save-'..slot)
 if not data then return nil,reason=='missing'and'尚无存档。'or'此存档无法读取，原文件已保留。',reason end
 if type(data)~='table'or data.version~=1 then return nil,'存档版本不兼容。','invalid'end
 local w,why=Game.Restore(data.world)
 if not w then return nil,'存档无法读取：'..tostring(why),'invalid'end
 local s=require('scheme1.NativeSession').Attach(w,data.actors,data.cargo)
 return s,nil,nil,data.camera
end
function P.ResetCache()slots=nil end
-- Bundled, verified playthrough checkpoint. Opening it never overwrites a
-- personal slot, and grants no completion medal to the reviewing player.
function P.ReadConquestReview()
 local file=cache:GetFile('saves/conquest-normal-v5-victory.json')
 if not file then return nil,'通关城镇存档无法读取。','missing'end
 local bytes=file:ReadString();file:Close()
 local ok,data=pcall(require('platform.Codec').Decode,bytes)
 if not ok or type(data)~='table'or data.domain~='original-sim-3d-normal-v1'then return nil,'通关城镇存档未通过校验。','invalid'end
 local w,why=Game.Restore(data.world)
 if not w then return nil,'通关城镇存档无法读取：'..tostring(why),'invalid'end
 if not(w.campaign and w.campaign.result=='victory'and w.campaign.missionProfileVersion==5)then return nil,'此存档不是普通征服通关进度。','invalid'end
 w.campaign.resultAcknowledged=true;w.paused=false;w.speed=1
 return require('scheme1.NativeSession').Attach(w,data.actors,data.cargo)
end
function P.ReadPeace300Review()
 local file=cache:GetFile('saves/peace-population-300.json')
 if not file then return nil,'300人城镇存档无法读取。','missing'end
 local bytes=file:ReadString();file:Close()
 local ok,data=pcall(require('platform.Codec').Decode,bytes)
 if not ok or type(data)~='table'or data.domain~='original-sim-3d-normal-v1'then return nil,'300人城镇存档未通过校验。','invalid'end
 local w,why=Game.Restore(data.world)
 if not w then return nil,'300人城镇存档无法读取：'..tostring(why),'invalid'end
 if not(w.campaign and w.campaign.mode=='peace'and w.tick==577000)then return nil,'此存档不是已验证的300人城镇。','invalid'end
 local D=require('data.Definitions');local Combat=require('sim.Combat')
 local civilians,military=0,0
 for _,u in pairs(w.units)do
  if u.alive and(u.team or'player')=='player'and(D.units[u.type]or{}).kind~='animal'then
   if Combat.IsSoldier(u)then military=military+1 else civilians=civilians+1 end
  end
 end
 if civilians~=240 or military~=60 then return nil,'300人城镇的人口记录不完整。','invalid'end
 w.campaign.resultAcknowledged=true;w.paused=false;w.speed=1
 local Native=require('scheme1.NativeSession');local session=Native.Attach(w,data.actors,data.cargo)
 local stateOkay,errors=Native.Check(session)
 if not stateOkay then Native.Close(session);return nil,'300人城镇状态未通过校验：'..table.concat(errors,'；'),'invalid'end
 session.bundledReview=true
 return session
end
return P

-- One quiet nearby snore source. Pause, mute, leaving the hut and scene exit stop it.
local Rest=require('reborn.WoodcutterRest')
local A={}
local function stop(view)
 local s=view.woodAudio
 if s and s.playing then s.source:Stop();s.playing=false end
end
function A.Update(view,w)
 if w.paused or view.woodSoundMuted then stop(view);return end
 local nearest
 for _,b in pairs(w.buildings)do if b.type=='htWoodcutters'and Rest.Visible(w,b)then
  local e=b.entrance;local d=math.sqrt((e.x-view.cameraX)^2+(e.y-view.cameraY)^2)
  if d<8 and(not nearest or d<nearest)then nearest=d end
 end end
 if not nearest then stop(view);return end
 if not view.woodAudio then
  if not _G.cache or not cache.GetResource then return end
  local sound=cache:GetResource('Sound','art/buildings/woodcutters-v18/snore.wav');if not sound then return end
  sound.looped=true
  local node=Node();local source=node:CreateComponent('SoundSource');source.soundType=SOUND_EFFECT
  view.woodAudio={node=node,source=source,sound=sound,playing=false}
 end
 local s=view.woodAudio;local gain=.12*(1-nearest/10)
 if not s.playing then s.source:Play(s.sound,0,gain);s.source:Seek((w.tick*.1)%4.4);s.playing=true else s.source.gain=gain end
end
function A.Release(view)
 stop(view);local s=view.woodAudio
 if s then s.node:Remove();view.woodAudio=nil end
end
return A

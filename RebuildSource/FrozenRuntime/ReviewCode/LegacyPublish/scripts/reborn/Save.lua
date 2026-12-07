-- Separate project-stamped test saves. Never reads original game's slot names.
local Codec=require('platform.Codec')
local Game=require('reborn.Game')
local S={filename='reborn-game-progress-v1.json',normalFilename='reborn-game-progress-v1.json',testFilename='reborn-test-progress-v1.json',
 interactionFilename='reborn-fixed-map-progress-v8.json',roadReviewFilename='reborn-road-walk-progress-v12.json',woodcuttersFilename='reborn-woodcutters-progress-v23.json',schema='reborn-test-save-1'}
function S.Encode(w)
 assert(Game.Check(w));return Codec.Encode({schema=S.schema,project=Game.project,world=w},1)
end
function S.Decode(raw)
 local outer=Codec.Decode(raw)
 assert(type(outer)=='table'and outer.schema==S.schema and outer.project==Game.project,'存档项目或格式不匹配')
 Game.Rebind(outer.world);assert(Game.Check(outer.world));return outer.world
end
function S.Write(w)
 local raw=S.Encode(w)
 local f=File(S.filename,FILE_WRITE);if not f or not f:IsOpen()then return false,'无法写入测试档'end
 f:WriteString(raw);f:Flush();f:Close()
 -- Read back and validate before telling the player this save succeeded.
 local read=File(S.filename,FILE_READ);if not read or not read:IsOpen()then return false,'测试档回读失败'end
 local stored=read:ReadString();read:Close()
 local okay,restored=pcall(S.Decode,stored)
 if not okay or restored.tick~=w.tick then return false,'测试档回读校验失败'end
 return true,'测试进度已保存并回读校验'
end
function S.Read()
 local f=File(S.filename,FILE_READ);if not f or not f:IsOpen()then return nil,'还没有保存测试进度','missing'end
 local raw=f:ReadString();f:Close();local okay,w=pcall(S.Decode,raw)
 if not okay then return nil,'测试档校验失败：'..tostring(w),'invalid'end
 w.paused=true;return w
end
function S.Bundled()
 -- Packaged asset is immutable; the player's saved copy uses a separate filename.
 local text=cache:GetFile('saves/full-chain-test.json')
 assert(text,'缺少随包测试档')
 local raw=text:ReadString();text:Close();return S.Decode(raw)
end
function S.Interaction()
 local text=cache:GetFile('saves/fixed-map-interaction-v8.json')
 assert(text,'缺少地形检阅测试档')
 local raw=text:ReadString();text:Close();return S.Decode(raw)
end
function S.RoadReview()
 local text=cache:GetFile('saves/road-walk-review-v12.json');assert(text,'缺少道路行走检阅档')
 local raw=text:ReadString();text:Close();return S.Decode(raw)
end
return S

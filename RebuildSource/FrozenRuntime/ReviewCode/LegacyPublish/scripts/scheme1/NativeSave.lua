-- Alternate generations preserve the prior validated world during a partial write.
local Game=require('sim.Game')
local Codec=require('platform.Codec')
local Session=require('scheme1.NativeSession')
local S={prefix='original-sim-3d-normal-v1-'}
local function read(slot)
    local file=File(S.prefix..slot..'.json',FILE_READ)
    if not file or not file:IsOpen() then return nil,'missing' end
    local bytes=file:ReadString();file:Close()
    local ok,data,generation=pcall(Codec.Decode,bytes)
    if not ok or type(data)~='table' or data.domain~='original-sim-3d-normal-v1' then return nil,'invalid' end
    local w=Game.Restore(data.world)
    if not w then return nil,'invalid' end
    return {world=w,actors=data.actors,cargo=data.cargo,generation=generation},nil
end
local function latest()
    local a,whyA=read(1);local b,whyB=read(2)
    if a and (not b or a.generation>=b.generation) then return a,2 end
    if b then return b,1 end
    return nil,1,whyA=='missing' and whyB=='missing' and 'missing' or'invalid'
end
function S.Read()
    local data,_,why=latest()
    if not data then return nil,why=='missing'and'尚无原版经营3D进度'or'原版经营3D进度未通过校验',why end
    return Session.Attach(data.world,data.actors,data.cargo)
end
function S.Write(session)
    local last,slot,why=latest()
    if why=='invalid' then return false,'现有进度校验失败，已保留文件' end
    local generation=last and last.generation+1 or 1
    local ok,bytes=pcall(Codec.Encode,{domain='original-sim-3d-normal-v1',world=Game.Snapshot(session.authority),
        actors=session.actors,cargo=session.cargo},generation)
    if not ok then return false,'存档编码失败' end
    local f=File(S.prefix..slot..'.json',FILE_WRITE)
    if not f or not f:IsOpen() then return false,'无法写入原版3D进度' end
    f:WriteString(bytes);f:Flush();f:Close()
    local verified=read(slot)
    if not verified or verified.generation~=generation then return false,'新进度回读失败' end
    return true,'原版经营进度已保存'
end
return S

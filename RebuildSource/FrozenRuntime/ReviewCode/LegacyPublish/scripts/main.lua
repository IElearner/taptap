-- Default Maker launches use the same production routes as TapTap.
local Entry=require('TapTapMain')
function Start() Entry.Start() end
function Stop() Entry.Stop() end

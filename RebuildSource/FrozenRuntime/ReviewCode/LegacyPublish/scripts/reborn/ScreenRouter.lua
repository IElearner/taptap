-- Defer transitions until Update, after the button callback has returned.
local R={};R.__index=R
function R.New(screens)return setmetatable({screens=screens,current=nil,pending=nil,stopped=false},R)end
function R:Request(name,options)
    assert(self.screens[name],'unknown screen');self.pending={name=name,options=options or{}}
end
function R:Open(name,options)
    assert(not self.stopped,'router stopped')
    local nextScreen=assert(self.screens[name],'unknown screen')
    if self.current then self.screens[self.current].Stop()end
    self.current=name;nextScreen.Start(options or{})
end
function R:Update()
    local nextScreen=self.pending;self.pending=nil
    if nextScreen then self:Open(nextScreen.name,nextScreen.options)end
end
function R:Stop()
    if self.current then self.screens[self.current].Stop();self.current=nil end
    self.pending=nil;self.stopped=true
end
return R

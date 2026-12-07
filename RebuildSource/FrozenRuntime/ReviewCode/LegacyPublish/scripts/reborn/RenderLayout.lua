-- Reserve the same right-hand command windows used by HUD hit testing.
local L={}
function L.Layout(view)
 return{viewport={x=0,y=0,w=view.width,h=view.height},
  cameraViewport=require('reborn.Hud').GetLayout(view.width,view.height,view.dpr).viewport}
end
return L

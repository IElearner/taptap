-- Pure room camera. Zoom/pan never touches the walking clock or sprite geometry.
local C={minZoom=1,maxZoom=8,width=960,height=640}
local function clamp(x,a,b)return math.max(a,math.min(b,x))end
function C.New()return {x=480,y=320,zoom=1,follow=false}end
function C.Scale(c,v)return math.min(v.w/C.width,v.h/C.height)*c.zoom end
function C.Clamp(c,v)
    local scale=C.Scale(c,v);local hx=v.w/(2*scale);local hy=v.h/(2*scale)
    c.x=hx>=480 and 480 or clamp(c.x,hx,960-hx)
    c.y=hy>=320 and 320 or clamp(c.y,hy,640-hy)
end
function C.Transform(c,v)
    C.Clamp(c,v);local s=C.Scale(c,v)
    return s,v.x+v.w/2-c.x*s,v.y+v.h/2-c.y*s
end
function C.ToWorld(c,v,x,y)
    local s,ox,oy=C.Transform(c,v);return (x-ox)/s,(y-oy)/s
end
function C.Contains(v,x,y)return x>=v.x and x<=v.x+v.w and y>=v.y and y<=v.y+v.h end
function C.ZoomAt(c,v,factor,x,y)
    local wx,wy=C.ToWorld(c,v,x,y)
    c.zoom=clamp(c.zoom*factor,C.minZoom,C.maxZoom)
    local s=C.Scale(c,v)
    c.x=wx-(x-v.x-v.w/2)/s;c.y=wy-(y-v.y-v.h/2)/s;C.Clamp(c,v)
end
function C.Pan(c,v,dx,dy)
    local s=C.Scale(c,v);c.follow=false;c.x=c.x-dx/s;c.y=c.y-dy/s;C.Clamp(c,v)
end
function C.Fit(c)c.x,c.y,c.zoom,c.follow=480,320,1,false end
return C

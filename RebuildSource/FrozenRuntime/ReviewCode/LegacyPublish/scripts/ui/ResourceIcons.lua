-- Original Chinese settlement miniatures. Native 20px raster; no fonts or scene assets.
-- Source geometry below is intentionally editable; compiled rows/runs are public via Get.
local I={Size=20}
local P={o={48,42,35},w={232,219,183},h={255,240,199},b={135,86,47},t={183,129,67},y={215,174,75},r={159,66,52},p={204,132,113},g={94,124,67},l={152,165,95},s={134,143,145},d={77,89,98},u={77,119,143},v={124,90,139},c={177,110,63},k={65,61,58}}
I.Palette=P
local icons={}
local grid
local function dot(x,y,c) if x>=1 and x<=20 and y>=1 and y<=20 then grid[y][x]=c end end
local function rect(x,y,w,h,c) for yy=y,y+h-1 do for xx=x,x+w-1 do dot(xx,yy,c)end end end
local function line(x,y,xx,yy,c,width)
 local n=math.max(math.abs(xx-x),math.abs(yy-y));for j=0,n do local t=n==0 and 0 or j/n;rect(math.floor(x+(xx-x)*t+.5),math.floor(y+(yy-y)*t+.5),width or 1,width or 1,c)end
end
local function oval(x,y,rx,ry,c)
 for yy=y-ry,y+ry do for xx=x-rx,x+rx do if ((xx-x)/rx)^2+((yy-y)/ry)^2<=1 then dot(xx,yy,c)end end end
end
local function make(id,draw)
 grid={};for y=1,20 do grid[y]={};for x=1,20 do grid[y][x]='.'end end;draw()
 local a={rows={},runs={},id=id};local groups={}
 for y=1,20 do a.rows[y]=table.concat(grid[y]);local x=1;while x<=20 do local c=grid[y][x];local start=x;while x<=20 and grid[y][x]==c do x=x+1 end;if c~='.'then groups[c]=groups[c]or{};table.insert(groups[c],{start-1,y-1,x-start,1})end end end
 for c,runs in pairs(groups)do a.runs[#a.runs+1]={color=P[c],quads=runs}end
 table.sort(a.runs,function(a,b)return a.color[1]<b.color[1]end);icons[id]=a
end
local function rock(base,shine)
 rect(4,9,13,7,'o');rect(6,5,8,3,'o');rect(4,8,13,6,base);rect(6,6,8,6,base);line(6,7,12,7,shine,2);line(5,14,14,14,'d')
end
make('wtRawStone',function()rock('s','w');line(11,9,9,13,'d');dot(14,10,'h')end)
make('wtStone',function()
 -- Two offset dressed blocks: bright top planes, broad fronts, dark right faces.
 rect(6,4,11,8,'o');rect(8,3,9,2,'o');rect(7,5,9,5,'s');rect(8,4,8,2,'w');rect(16,5,2,6,'d');line(8,6,14,6,'h');line(7,10,15,10,'d')
 rect(2,10,13,8,'o');rect(4,8,11,3,'o');rect(3,11,10,5,'s');rect(4,9,10,2,'w');rect(13,11,3,6,'d');line(4,12,11,12,'w');line(3,16,12,16,'d');dot(11,14,'d')
end)
make('wtCoal',function()rock('k','d');rect(6,10,4,3,'o');dot(14,9,'s')end)
make('wtIronOre',function()rock('b','t');rect(6,9,4,4,'s');rect(12,11,3,3,'d');dot(13,7,'w')end)
make('wtGoldOre',function()rock('b','t');rect(6,10,4,3,'y');rect(12,8,3,3,'h');dot(12,13,'y')end)
make('wtTrunk',function()line(4,14,14,5,'o',5);line(5,14,14,6,'b',3);line(6,13,14,5,'t');oval(5,15,3,3,'o');oval(5,15,2,2,'t');dot(5,15,'b');line(11,8,8,5,'b',2)end)
make('wtTimber',function()
 -- Three overlapping thick planks, staggered ends and visible end grain.
 rect(2,4,14,5,'o');rect(3,3,12,2,'o');rect(3,4,11,2,'y');rect(3,6,11,2,'b');rect(14,5,2,3,'t');dot(14,6,'h');line(4,5,11,5,'t')
 rect(5,8,14,6,'o');rect(6,8,11,2,'t');rect(6,10,10,3,'b');rect(16,10,3,3,'y');rect(17,11,1,2,'b');line(7,11,13,11,'t')
 rect(2,13,15,5,'o');rect(3,13,12,2,'t');rect(3,15,11,2,'b');rect(14,15,3,2,'y');dot(15,16,'b');line(4,14,10,14,'h')
end)
local function ingot(c)rect(3,10,14,6,'o');rect(5,6,10,3,'o');rect(4,10,12,4,c);rect(6,7,8,3,'h');line(4,10,15,10,'y')end
make('wtIron',function()ingot('s');line(6,7,13,7,'w');line(4,13,15,13,'d')end)
make('wtGold',function()ingot('y');line(6,7,13,7,'h');line(4,13,15,13,'t')end)
make('wtCopper',function()oval(10,10,8,8,'o');oval(10,10,7,7,'c');oval(10,10,5,5,'y');rect(7,7,6,6,'o');rect(8,8,4,4,'.');line(5,5,7,4,'h');line(13,15,15,13,'b')end)
make('wtWine',function()rect(7,3,6,3,'o');rect(6,3,8,2,'r');oval(10,12,6,6,'o');oval(10,11,5,5,'b');rect(6,7,8,3,'t');rect(7,10,6,5,'w');rect(9,11,2,3,'r');dot(6,9,'h')end)
make('wtBrine',function()rect(6,3,8,3,'o');rect(7,4,6,1,'s');oval(10,12,6,6,'o');oval(10,12,5,5,'u');rect(7,6,6,5,'u');line(7,9,13,9,'w');line(7,10,7,14,'s');rect(9,12,3,2,'h')end)
make('wtSalt',function()rect(3,15,15,2,'b');for y=5,14 do local w=math.floor((y-3)*.65);rect(10-w,y,w*2+1,1,'w')end;line(10,5,6,13,'h');rect(11,11,2,2,'s');dot(9,8,'s')end)
make('wtCorn',function()line(9,4,9,17,'b');line(4,16,9,12,'g',2);line(10,15,15,11,'g',2);for y=4,11,3 do line(6,y,8,y+2,'y',2);line(11,y,9,y+2,'h',2)end end)
make('wtFlour',function()rect(7,3,6,2,'b');line(7,5,4,14,'o',2);line(12,5,15,14,'o',2);rect(5,9,10,8,'o');rect(6,8,8,8,'w');rect(7,4,6,3,'t');rect(7,7,6,1,'b');line(10,10,10,14,'t');line(8,11,10,13,'t');line(12,11,10,13,'t')end)
make('wtBread',function()oval(10,12,8,5,'o');oval(10,11,7,4,'w');rect(5,14,11,2,'t');line(6,9,7,11,'h');line(10,8,11,10,'h');line(14,9,15,11,'h')end)
local function fish(c)line(3,7,3,13,'o',2);line(3,8,7,10,c,2);oval(11,10,6,4,'o');oval(11,10,5,3,c);dot(14,9,'o');line(10,6,12,5,'d');line(9,14,12,15,'d')end
make('wtFish',function()fish('s');line(8,9,11,9,'w');line(10,11,12,11,'u')end)
make('wtSaltFish',function()fish('t');line(7,8,9,11,'b');line(10,8,12,11,'b');rect(4,16,12,1,'w');dot(6,14,'h');dot(15,14,'h')end)
make('wtRawMeat',function()oval(10,11,7,6,'o');oval(10,10,6,5,'r');oval(12,10,3,3,'p');oval(12,10,1,1,'w');line(5,9,7,7,'p',2);line(6,13,9,14,'p')end)
make('wtCuredMeat',function()line(8,2,12,2,'b');line(10,2,10,5,'b');rect(5,6,10,11,'o');rect(6,6,8,10,'r');rect(7,6,2,10,'t');rect(11,6,2,10,'p');line(6,9,13,9,'b');line(6,13,13,13,'b')end)
make('wtSausage',function()line(4,4,6,7,'t');line(15,12,17,16,'t');line(6,7,6,12,'o',5);line(7,11,14,13,'o',5);line(7,7,7,12,'r',3);line(8,12,14,13,'r',3);dot(7,8,'p');line(9,12,12,13,'p')end)
make('wtGrapes',function()line(10,3,10,6,'b',2);line(10,4,15,3,'g',2);for _,p in ipairs({{7,7},{12,7},{5,10},{10,10},{14,10},{8,13},{12,13},{10,16}})do oval(p[1],p[2],2,2,'o');oval(p[1],p[2]-1,1,1,'v');dot(p[1],p[2]-1,'p')end end)
make('wtPig',function()oval(10,11,7,5,'o');oval(10,10,6,4,'p');rect(5,14,3,3,'o');rect(12,14,3,3,'o');rect(3,6,3,3,'r');rect(12,5,3,4,'r');rect(2,9,5,4,'p');dot(3,10,'o');dot(5,10,'o');dot(12,9,'o');line(16,9,18,7,'p')end)
make('wtHorse',function()line(6,6,7,15,'o',3);rect(6,8,9,6,'b');rect(13,4,4,9,'o');rect(14,5,3,6,'t');rect(11,5,5,3,'b');rect(14,2,2,3,'b');dot(15,6,'o');line(7,13,5,17,'o',2);line(13,13,15,17,'o',2);line(5,8,3,13,'b',2)end)
make('wtSkin',function()line(5,4,14,15,'o',4);line(14,4,5,15,'o',4);oval(10,10,5,6,'o');oval(10,9,4,5,'t');line(7,6,12,13,'b');rect(8,3,4,3,'t')end)
make('wtLeather',function()rect(4,5,11,12,'o');rect(5,6,9,10,'b');rect(6,4,9,3,'t');line(7,8,7,14,'t');line(9,15,13,15,'t');rect(14,6,3,3,'o');rect(14,7,2,1,'t')end)
local function shield(c)rect(5,4,11,9,'o');for y=12,17 do local w=17-y;rect(10-w,y,2*w+1,1,'o')end;rect(6,5,9,7,c);for y=12,15 do local w=15-y;rect(10-w,y,2*w+1,1,c)end end
make('wtWoodenShield',function()shield('b');line(8,5,8,13,'t');line(12,5,12,13,'t');rect(9,8,3,3,'s')end)
make('wtIronShield',function()shield('s');line(7,5,7,11,'w');rect(9,7,3,7,'d');rect(7,9,7,2,'d')end)
local function armor(c)rect(5,4,3,3,'o');rect(13,4,3,3,'o');rect(3,6,15,5,'o');rect(6,6,9,11,'o');rect(4,7,13,3,c);rect(7,8,7,8,c);rect(8,4,5,3,'o');rect(9,4,3,2,'.');rect(7,13,7,2,'b')end
make('wtLeatherArmor',function()armor('b');line(8,8,13,12,'t');rect(9,13,3,2,'y')end)
make('wtIronArmor',function()armor('s');line(8,8,8,12,'w');line(10,8,10,12,'d');rect(7,15,7,1,'d')end)
make('wtAxe',function()line(5,17,13,4,'o',3);line(6,17,14,4,'b');rect(10,4,7,6,'o');rect(12,5,5,4,'s');rect(15,4,2,6,'w')end)
make('wtSword',function()line(5,17,15,4,'o',3);line(8,13,15,4,'s',2);line(9,12,15,4,'w');line(5,10,11,15,'y',2);rect(4,15,3,3,'b')end)
make('wtLance',function()line(4,18,15,5,'o',2);line(5,18,16,5,'t');line(13,5,17,2,'s',2);line(15,5,17,2,'w')end)
make('wtPike',function()line(9,17,9,6,'o',3);line(10,17,10,6,'t');line(7,7,10,2,'s',2);line(10,2,13,7,'w');rect(7,7,7,2,'d');rect(11,9,4,2,'r')end)
make('wtBow',function()line(6,3,13,6,'o',2);line(13,6,15,10,'o',2);line(15,10,12,15,'o',2);line(12,15,6,18,'o',2);line(7,4,13,7,'t');line(14,10,12,14,'t');line(6,3,6,18,'w');line(3,10,17,10,'b');rect(16,9,2,3,'s')end)
make('wtCrossbow',function()line(4,16,14,5,'o',4);line(5,16,15,5,'b',2);line(3,6,8,4,'o',2);line(8,4,15,11,'o',2);line(15,11,13,16,'o',2);line(4,7,13,15,'w');line(8,11,16,3,'s');rect(9,10,3,3,'t')end)
make('food',function()oval(10,14,8,3,'o');oval(10,13,7,2,'s');oval(9,10,6,4,'w');line(5,10,7,8,'h');line(14,5,14,12,'b');line(16,5,16,12,'b');rect(8,3,1,3,'s');rect(11,2,1,3,'s')end)
make('people',function()oval(6,6,3,3,'o');oval(6,6,2,2,'t');oval(14,6,3,3,'o');oval(14,6,2,2,'t');rect(3,9,6,8,'o');rect(4,10,4,6,'u');rect(11,9,6,8,'o');rect(12,10,4,6,'u');rect(5,3,3,1,'d');rect(13,3,3,1,'d');rect(5,11,2,3,'w');rect(13,11,2,3,'w')end)
function I.Has(id)return icons[id]~=nil end
function I.Get(id)return icons[id]end
-- Caller coordinates and size are logical UI units. Each source cell maps to an
-- integer number of physical pixels; artwork stays centered inside its box.
local colors={}
function I.Draw(view,id,x,y,size)
 local a=icons[id];local vg=view and(view.vg or view.context or view.nvgContext);if not a or not vg then return false end
 local dpr=tonumber(view.pixelRatio or view.dpr)or 1;if dpr<=0 then dpr=1 end
 local step=math.max(1,math.floor((size or 24)*dpr/20))/dpr
 local ox=math.floor((x+((size or 24)-20*step)/2)*dpr+.5)/dpr
 local oy=math.floor((y+((size or 24)-20*step)/2)*dpr+.5)/dpr
 nvgSave(vg);if nvgShapeAntiAlias then nvgShapeAntiAlias(vg,0)end
 for _,g in ipairs(a.runs)do local c=g.color;local col=colors[c];if not col then col=nvgRGBA(c[1],c[2],c[3],255);colors[c]=col end
 nvgBeginPath(vg);for _,q in ipairs(g.quads)do nvgRect(vg,ox+q[1]*step,oy+q[2]*step,q[3]*step,step)end;nvgFillColor(vg,col);nvgFill(vg)end
 nvgRestore(vg);return true
end
return I

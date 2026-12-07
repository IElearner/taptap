local UI=require('urhox-libs/UI')
local Art=require('game.Art')
-- The runtime consumes numeric insets even though the asset manifest names them.
local function slices(v)return{v.top,v.right,v.bottom,v.left}end
local S={ink={49,31,19,255},wood={70,44,27,255},panel={235,219,182,255},raised={114,75,39,255},
 paper={235,219,182,255},text={57,37,23,255},muted={110,82,51,255},gold={130,72,27,255},edge={165,127,77,255},green={77,107,52,255},red={156,56,38,255},buttonText={245,229,191,255}}
S.release='v1.2.29 · 20261206.02'
function S.Scale()
 local dpr=UI.Scale.DPR();local scale=UI.Scale.DEFAULT()
 if math.min(graphics:GetWidth(),graphics:GetHeight())/dpr<600 then return math.max(dpr,scale)end
 return scale
end
function S.Theme()
 return UI.Theme.ExtendTheme(UI.Theme.defaultTheme,{
  fonts={{family='sans',weights={normal='Fonts/Reborn/FusionPixel-12px-Prop-zh_hans.ttf',bold='Fonts/Reborn/FusionPixel-12px-Prop-zh_hans.ttf'}}},
  colors={primary=S.raised,primaryHover={88,78,54,255},primaryPressed={33,35,29,255},background=S.ink,surface=S.panel,text=S.text,textSecondary=S.muted,border=S.edge,borderFocus=S.gold},
  componentDefaults={borderRadius=3},components={Button={borderRadius=5,borderWidth=0,backgroundColor=S.wood,textColor=S.buttonText},Panel={borderWidth=0,borderRadius=0},Label={fontColor=S.text}}})
end
function S.Label(text,size,color,id)
 return UI.Label{id=id,text=text,fontSize=size or 14,fontColor=color or S.text,flexShrink=0,lineHeight=1.2}
end
function S.Paragraph(text,size,color,id)
 return UI.Label{id=id,text=text,fontSize=size or 14,fontColor=color or S.text,width='100%',whiteSpace='normal',wordBreak='break-word',lineHeight=1.25,flexShrink=0}
end
function S.Button(text,fn,opts)
 opts=opts or{};local selected=opts.backgroundColor==S.raised or opts.selected
 local p={text=text,height=42,fontSize=14,backgroundColor=S.wood,textColor=S.buttonText,borderWidth=0,borderRadius=5,onClick=fn,flexShrink=0,
  backgroundImage=selected and Art.buttons.selected or Art.buttons.normal,hoverBackgroundImage=Art.buttons.hover,
  pressedBackgroundImage=Art.buttons.pressed,disabledBackgroundImage=Art.buttons.disabled,backgroundFit='sliced',backgroundSlice=slices(Art.buttonSlice)}
 for k,v in pairs(opts)do p[k]=v end
 if opts.textColor==S.red then p.backgroundImage=Art.buttons.danger;p.textColor=S.buttonText end
 p.backgroundColor={0,0,0,0}
 return UI.Button(p)
end
function S.Icon(id,size)
 return UI.Panel{width=size or 26,height=size or 26,pointerEvents='none',flexShrink=0,backgroundImage=Art.icons[id]or Art.icons.orders,backgroundFit='contain'}
end
function S.Tile(imagePath,title,fn,opts)
 opts=opts or{};local p={width=86,height=82,padding=0,borderRadius=6};for k,v in pairs(opts)do p[k]=v end
 if Art.slots then
  p.backgroundImage=p.selected and Art.slots.selected or Art.slots.normal
  p.hoverBackgroundImage=Art.slots.hover;p.pressedBackgroundImage=Art.slots.pressed;p.disabledBackgroundImage=Art.slots.disabled
  p.backgroundSlice=slices(Art.slotSlice)
 end
 local tile=S.Button('',fn,p)
 local multiline=(p.height or 82)>=70
 tile:AddChild(UI.Panel{position='absolute',left=5,right=5,top=5,bottom=multiline and 35 or 23,backgroundImage=imagePath,backgroundFit='contain',imageTint=p.disabled and{110,111,103,255}or nil,pointerEvents='none'})
 tile:AddChild(UI.Label{position='absolute',left=3,right=3,bottom=5,height=multiline and 30 or 17,text=title,fontSize=p.fontSize or 12,textAlign='center',whiteSpace=multiline and'normal'or'nowrap',maxLines=multiline and 2 or 1,lineHeight=1,fontColor=p.disabled and S.muted or S.text,pointerEvents='none'})
 return tile
end
function S.Rule()return UI.Panel{height=1,width='100%',backgroundColor=S.edge,marginTop=5,marginBottom=5,flexShrink=0}end
function S.Section(label)
 return S.Row({S.Label(label,13,S.gold),UI.Panel{height=1,flexGrow=1,backgroundColor=S.edge}},{width='100%',gap=8,marginTop=4,marginBottom=2})
end
function S.Ledger(label,value,opts)
 local p={width='100%',paddingHorizontal=7,paddingVertical=5,gap=6,borderRadius=4,backgroundColor={124,83,35,12},justifyContent='space-between'}
 for k,v in pairs(opts or{})do p[k]=v end
 local key=S.Label(label,12,S.muted);key:SetStyle({flexShrink=1,minWidth=0})
 local number=S.Label(tostring(value),13,S.text)
 return S.Row({key,number},p),number
end
-- Use the actual laid-out body, including wrapped text. Long bodies retain a
-- definite viewport height and scroll; short bodies do not leave an empty sheet.
function S.FitHeight(panel,body,maximum,chrome,minimum)
 local content=body:GetLayout().h
 if content<=0 then return end
 local desired=math.min(maximum,math.max(minimum or 0,math.ceil(content+chrome)))
 if panel.props.height~=desired then panel:SetStyle({height=desired})end
end
function S.Row(children,opts)
 local p={flexDirection='row',alignItems='center',gap=8,children=children,flexShrink=0};for k,v in pairs(opts or{})do p[k]=v end;return UI.Panel(p)
end
function S.Padding(p)
 p=p.props or p
 return p.paddingTop or p.paddingVertical or p.padding or 0,p.paddingRight or p.paddingHorizontal or p.padding or 0,
  p.paddingBottom or p.paddingVertical or p.padding or 0,p.paddingLeft or p.paddingHorizontal or p.padding or 0
end
function S.FramePadding(p,kind)
 local top,right,bottom,left=S.Padding(p)
 local safe=kind=='strip'and Art.stripInsets or Art.frameInsets
 return math.max(top,safe.top),math.max(right,safe.right),math.max(bottom,safe.bottom),math.max(left,safe.left)
end
function S.Frame(children,opts)
 local kind=opts and opts.frameStyle or'scroll'
 local p={padding=12,gap=8,backgroundColor={0,0,0,0},borderWidth=0,borderRadius=0,
  backgroundImage=kind=='strip'and Art.panels.strip or Art.panels.parchment,backgroundFit='sliced',
  backgroundSlice=slices(kind=='strip'and Art.stripSlice or Art.slice),children=children}
 for k,v in pairs(opts or{})do if k~='frameStyle'then p[k]=v end end
 p.paddingTop,p.paddingRight,p.paddingBottom,p.paddingLeft=S.FramePadding(p,kind)
 return UI.Panel(p)
end
function S.Size()
 local scale=S.Scale();return graphics:GetWidth()/scale,graphics:GetHeight()/scale,scale
end
function S.Time(tick)
 local seconds=math.floor((tick or 0)/10)
 return string.format('%02d:%02d',math.floor(seconds/60),seconds%60)
end
return S

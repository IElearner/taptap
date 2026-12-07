-- PixelForge typography and hard edges, adapted to classic navy/gold RPG windows.
local UI=require('urhox-libs/UI')
local T={ink={35,29,24,250},surface={50,40,31,250},raised={80,63,45,255},
 gold={190,151,99,255},light={243,225,188,255},muted={176,167,141,255},edge={118,92,62,255}}
function T.Create()
 return UI.Theme.ExtendTheme(UI.Theme.defaultTheme,{
  fonts={{family='sans',weights={normal='Fonts/Reborn/FusionPixel-12px-Prop-zh_hans.ttf',bold='Fonts/Reborn/FusionPixel-12px-Prop-zh_hans.ttf'}}},
  colors={primary=T.raised,primaryHover={102,80,56,255},primaryPressed={43,34,26,255},background=T.ink,
   surface=T.surface,text=T.light,textSecondary=T.muted,border=T.gold,borderFocus=T.light},
  componentDefaults={borderRadius=0},
  components={
   Button={borderWidth=2,borderColor=T.edge,backgroundColor=T.surface,textColor=T.light,
    boxShadow={{x=2,y=3,blur=0,color={8,12,24,180}},{x=-1,y=-1,blur=0,color={255,237,188,38}}}},
   Panel={borderWidth=0,borderRadius=0},Label={fontColor=T.light}
  }
 })
end
function T.Icon(id,size)
 return UI.Panel{width=size or 28,height=size or 28,flexShrink=0,pointerEvents='none',
  backgroundImage='art/ui-jrpg-v1/icons/'..id..'.png',backgroundFit='contain'}
end
function T.Window(rect,children,padding)
 return UI.Panel{position='absolute',left=rect.x,top=rect.y,width=rect.w,height=rect.h,
  backgroundColor=T.ink,borderColor=T.gold,borderWidth=2,padding=3,
  children={UI.Panel{flexGrow=1,flexBasis=0,minHeight=0,padding=padding or 8,gap=padding and 6 or 8,
   backgroundColor=T.surface,borderColor=T.edge,borderWidth=1,children=children}}}
end
return T

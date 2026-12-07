"""Lay out unretouched Blender RGB renders at their common orthographic scale."""
from datetime import datetime,timezone
from hashlib import sha256
import json
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont

p=Path(__file__).resolve().parent
font_path='/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc'
def font(size):return ImageFont.truetype(font_path,size,index=2)
kinds=[('htBakery','食坊','石砌筒拱'),('htStables','马厩','双列单坡草棚'),('htMill','磨坊','八角木风帽'),('htWoodcutters','伐木场','错台树皮板棚')]
def place(sheet,name,x,y,w):
    with Image.open(p/name) as im:
        rgb=im.convert('RGB');rgb.thumbnail((w,round(w*700/840)),Image.Resampling.LANCZOS)
        sheet.paste(rgb,(x,y))
sheet=Image.new('RGB',(1656,1508),'#f8f5ef');d=ImageDraw.Draw(sheet)
for i,(k,label,desc) in enumerate(kinds):
    x=16+(i%2)*823;y=14+(i//2)*748
    place(sheet,k+'-after.png',x,y,807)
    d.text((x+12,y+680),label,font=font(31),fill='#242522')
    d.text((x+117,y+686),desc,font=font(22),fill='#565853')
sheet.save(p/'four-roofs-v2.jpg',quality=94,subsampling=0)
sheet=Image.new('RGB',(1804,2215),'#f8f5ef');d=ImageDraw.Draw(sheet)
for j,title in enumerate(['原建筑','屋顶重设计','近景']):d.text((20+595*j,10),title,font=font(30),fill='#242522')
for i,(k,label,_) in enumerate(kinds):
    y=66+i*537
    d.text((21,y),label,font=font(25),fill='#242522')
    for j,shot in enumerate(['before','after','detail']):
        place(sheet,f'{k}-{shot}.png',16+j*595,y+39,585)
sheet.save(p/'before-after-details-v2.jpg',quality=94,subsampling=0)
paths=sorted([p/(k+'-'+s+'.png') for k,_,_ in kinds for s in ('before','after','detail')]+[p/'four-roofs-v2.jpg',p/'before-after-details-v2.jpg'])
spec={'candidateOnly':True,'engine':'Blender 5.1.2 CPU Cycles','samples':128,'denoisingRequested':True,
      'mediumOrthoScale':16.4,'cameraDirectionBlender':[.62,-1.28,.8],
      'postprocessing':'Contact sheets use only image resize, assembly and labels.',
      'files':[{'name':f.name,'bytes':f.stat().st_size,'mtimeUTC':datetime.fromtimestamp(f.stat().st_mtime,timezone.utc).isoformat(),'sha256':sha256(f.read_bytes()).hexdigest()} for f in paths]}
(p/'render-freeze-v2.json').write_text(json.dumps(spec,ensure_ascii=False,indent=2))

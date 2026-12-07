#!/usr/bin/env python3
"""CPU contact sheets for every existing transfer PNG; never edits captures."""
import argparse,hashlib,json
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
ROOT=Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser();parser.add_argument('--source',type=Path,default=ROOT.parent/'Captures/AnimationMatrixComplete');parser.add_argument('--select',default='placeMaterial');parser.add_argument('--report',default='delivery-animation-transfer-contact-sheets.json');args=parser.parse_args()
SOURCE=args.source;OUT=SOURCE/'ReviewSheets/transfer';OUT.mkdir(parents=True,exist_ok=True)
index=json.loads((SOURCE/'index.json').read_text());cases=[c for c in index if any(x in c['id']for x in args.select.split(';'))]
W,H=200,180;LABEL=30;PER=6;result=[]
for start in range(0,len(cases),PER):
 batch=cases[start:start+PER];canvas=Image.new('RGB',(W*10,(H+LABEL)*len(batch)),(20,24,30));draw=ImageDraw.Draw(canvas)
 for row,case in enumerate(batch):
  draw.text((4,row*(H+LABEL)+2),case['id'],fill=(255,255,255))
  for col,s in enumerate(case['samples']):
   path=SOURCE/s['image'];im=Image.open(path).convert('RGB');assert im.size==(960,540)
   # Centered source camera focus; preserve the actor, hands and local work bay.
   crop=im.crop((240,50,740,500));crop=crop.resize((W,H),Image.Resampling.LANCZOS);x=col*W;y=row*(H+LABEL)+LABEL;canvas.paste(crop,(x,y));draw.text((x+3,y+2),str(s['meta']['phase'])+' / '+str(s['yaw']),fill=(255,230,110))
   result.append(dict(case=case['id'],image=s['image'],sha256=hashlib.sha256(path.read_bytes()).hexdigest(),phase=s['meta']['phase'],yaw=s['yaw'],sheet='transfer-'+str(start//PER).zfill(2)+'.jpg',row=row,column=col))
 canvas.save(OUT/('transfer-'+str(start//PER).zfill(2)+'.jpg'),quality=94,subsampling=0)
report=ROOT/'Docs/validation'/args.report;assert report.parent==ROOT/'Docs/validation'and report.suffix=='.json'
report.write_text(json.dumps(dict(schema='animation-transfer-contact-sheet-1',sourceIndexSHA256=hashlib.sha256((SOURCE/'index.json').read_bytes()).hexdigest(),cases=len(cases),images=len(result),sheetCount=(len(cases)+PER-1)//PER,crop=[240,50,740,500],cropIsReviewAidOnly=True,originalPNGsUnchanged=True,visualAcceptance=False,entries=result),indent=2)+'\n')
print(json.dumps(dict(cases=len(cases),images=len(result),sheets=(len(cases)+PER-1)//PER,output=str(OUT))))

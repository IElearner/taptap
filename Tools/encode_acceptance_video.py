#!/usr/bin/env python3
"""Encode actual capture timestamps without changing simulation or video speed."""
import argparse,json,subprocess
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('capture',type=Path);p.add_argument('--ffmpeg',type=Path);a=p.parse_args()
root=a.capture.resolve();rows=json.loads((root/'index.json').read_text());result=json.loads((root/'result.json').read_text());assert result['renderCapturePassed'] and len(rows)>1
end=float(result['capturedSeconds']);assert end>=120
for row in rows:
 name=row['name'];assert Path(name).name==name and (root/name).is_file()
lines=[]
for i,row in enumerate(rows):
 left=0 if i==0 else float(row['seconds']);right=float(rows[i+1]['seconds'])if i+1<len(rows)else end
 assert right>left;lines.extend(["file '"+row['name']+"'",'duration '+format(right-left,'.9f')])
lines.append("file '"+rows[-1]['name']+"'")
concat=root/'actual-timestamps.ffconcat';concat.write_text('\n'.join(lines)+'\n')
ffmpeg=a.ffmpeg or Path(__file__).resolve().parents[2]/'Toolchain/bin/ffmpeg';output=root/'ordinary-hud-120s.mp4'
encoders=subprocess.check_output([str(ffmpeg),'-hide_banner','-encoders'],stderr=subprocess.DEVNULL,text=True)
codec=['-c:v','libx264','-crf','20']if 'libx264' in encoders else ['-c:v','h264_videotoolbox','-b:v','8M','-allow_sw','1']
subprocess.run([str(ffmpeg),'-hide_banner','-loglevel','warning','-y','-f','concat','-safe','0','-i',concat.name,'-fps_mode','vfr',*codec,'-pix_fmt','yuv420p','-movflags','+faststart','-t',str(end),str(output)],cwd=root,check=True)
print(output)

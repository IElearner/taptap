from pathlib import Path
here=Path(__file__).resolve().parent
old=here.parent/'mill-vineyard-v2'/'author.py'
s=old.read_text().replace("root=ST/HOUSE","root=ST").replace("/HOUSE/'v2'","/HOUSE/'v3'").replace("'snip_grapes_v2'","'snip_grapes_v3'")
s=s.replace("[[-.25,.63,.26],[-.21,.60,.26],[-.035,.535,.31],[.003,.521,.32],[-.020,.531,.31],[-.18,.61,.27],[-.25,.63,.26]]","[[-.27,.68,.33],[-.24,.65,.34],[-.12,.591,.347],[-.087,.575,.359],[-.106,.589,.347],[-.23,.65,.34],[-.27,.68,.33]]")
s=s.replace("90 if not mill else 0","0")
s=s.replace("str(root/(HOUSE+'.blend'))","str(root/'actor.blend')")
exec(compile(s,str(old),'exec'),globals())

from pathlib import Path
P=Path(__file__).resolve().parent;OLD=P.parent/'husbandry-meat'
s=(OLD/'author.py').read_text().replace('candidates/husbandry-meat','candidates/husbandry-meat-v2').replace("clipdata={};audit={};neutral=ref.copy()","clipdata=json.load(open(OLD/(house+'-clips.json')));audit=json.load(open(OLD/(house+'-author.json')));neutral=ref.copy()")
s=s.replace("[-.295-.020*f,.64+.052*f,.105+.028*f]","[-.335-.026*f,.812+.070*f,.245+.038*f]").replace("[-.31-.02*f,.76+.026*f,.12+.025*f]","[-.36-.02*f,.82+.035*f,.191+.025*f]")
s=s.replace("chest@np.array([sg*(.47+.07*f),-.84,.09+.08*f])","chest@np.array([sg*(.47+.07*f),-.84,.09+.08*f] if sg==1 else [-.48,.12,1.05+.10*f])")
a=s.index('for t in tools:\n rack=localpoint');b=s.index('def moveIn',a);s=s[:a]+"""t=tools[0];stand=held(arms('carry',0,t))
"""+s[b:]
exec(compile(s,'relaxed assisting arm','exec'))

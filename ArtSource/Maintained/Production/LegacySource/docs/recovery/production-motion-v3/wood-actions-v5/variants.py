"""Bake each real visible material surface into its own work action, sharing the reviewed body mechanics."""
from pathlib import Path
import os,copy
P=Path(__file__).resolve().parent
script=(P/'author.py').read_text();prefix,variantScript=script.split("for row in BANK['recipes']:",1)
exec(compile(prefix,__file__,'exec'),globals())

folder=folder/'stages';folder.mkdir(exist_ok=True)
variantScript=variantScript.replace(" if sew and name=='bind_shield':wp.update(h['phaseStates']['byStage']['#5'][0]['parts'][0])"," wp.update(copy.deepcopy(realPart))\n if name=='plane_haft':wp['origin'][2]+=.115\n if name=='plane_shaft':wp['origin'][2]-=.072")
variantScript=variantScript.replace("pos[0]=.12;pos[2]=2.35-slide;hit=surface.ray_cast(Vector([pos[0],1.5,pos[2]]),Vector([0,-1,0]))[0];assert hit","""pos[0]=.12;pos[2]=2.35-slide
   section=[v for xx in np.linspace(.055,.245,83)if (v:=surface.ray_cast(Vector([xx,1.5,pos[2]]),Vector([0,-1,0]))[0])is not None]
   assert section,(name,pos)
   pos[0]=(section[0].x+section[-1].x)/2
   hit=surface.ray_cast(Vector([pos[0],1.5,pos[2]]),Vector([0,-1,0]))[0]
   pos[0],pos[2]=hit.x,hit.z""")
variantScript=variantScript.replace("   # On a vertical shield", """   if newName=='stitch_leather_leatherArmor':holes=[[-2.075,0,1.92],[-2.075,0,1.945]]
   if newName=='bind_shield_woodenShield':holes=[[-2.075,0,1.91],[-2.075,0,1.935]]
   holes=[np.array(surface.ray_cast(Vector([pt[0],1.65,pt[2]]),Vector([0,-1,0]))[0]) for pt in holes]
   hole=holes[half]
   # On a vertical shield""")
variantScript=variantScript.replace("action=bpy.data.actions.new(name+", "action=bpy.data.actions.new(newName+").replace("events.append(dict(clip=name","events.append(dict(clip=newName").replace("ct.update(tip=t['tip'],phase=u","ct.update(tip=t['tip'],clip=newName,phase=u").replace("out=assets/(name+","out=assets/(newName+").replace('records[name]=','records[newName]=').replace("assets/(name+'-%02d","assets/(newName+'-%02d").replace('reports[name]=','reports[newName]=')
variantScript=variantScript.replace('   second=transform(q2,gr)',"   if newName=='stitch_leather_leatherArmor':gr+=np.array([-.015,.034,-.012])\n   second=transform(q2,gr)")
variantScript=variantScript.replace('pos[2]=2.35-slide','pos[2]=(2.307-.022*(1-phase) if newName=="plane_stave_greenStave" else 2.35)-slide')
variantScript=variantScript.replace('   target=goal@rel', '''   if newName=='stitch_leather_leatherArmor'and side=='Left':
    # Keep the shuttle clear of the left cuff while its fingers feed slack.
    rel=transform(Rot.from_euler('z',-17,degrees=True))@rel
   target=goal@rel''')
variantScript=variantScript.replace('else [.090,.042,-.099]', 'else [.090,.042,-.099]').replace("if sew and side=='Right':\n    reach=", "if sew and side=='Right':\n    reach=")
variantScript=variantScript.replace("turn=swing", "turn=swing")
variantScript=variantScript.replace("towardShoulder[1]=max(.075,towardShoulder[1]+.12)", "if not (newName=='plane_stave_greenStave' and side=='Left'):towardShoulder[1]=max(.075,towardShoulder[1]+.12)")
variantScript=variantScript.replace("   sq=qy.inv()*Rot.from_euler('y',180,degrees=True)", "   if newName=='plane_stave_greenStave':worldTwist(local,'LeftShoulder',Rot.from_euler('y',2.5*(1-phase),degrees=True))\n   sq=qy.inv()*Rot.from_euler('y',180,degrees=True)")
loop,tail=variantScript.split('rig.animation_data.action=actions[0];',1)
targets=[]
for recipe in BANK['recipes']:
 base=recipe['castRecipe'];unique={}
 for stage,vals in base['phaseStates']['byStage'].items():
  part=vals[0]['parts'][0]
  if base['clip']=='bind_shield' and part['prop']=='sawnBlank':part=vals[0]['parts'][1]
  if part['prop'] not in (base['workpiece']['prop'],):unique.setdefault(part['prop'],part)
 for prop,part in unique.items():targets.append((copy.deepcopy(recipe),part,base['clip']+'_'+prop))
for recipe,realPart,newName in targets:
 row=copy.deepcopy(recipe)
 exec(compile('if True:\n'+loop,__file__,'exec'),globals())
exec(compile('rig.animation_data.action=actions[0];'+tail,__file__,'exec'),globals())

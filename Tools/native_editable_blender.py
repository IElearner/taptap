"""Derived-editable ORIGINAL Urho assets. CPU only; never reads Unity meshes.

Import/export preserve original buffers, topology, skeleton and material XML.
Current editor supports moving existing vertices and changing shared vertex UVs.
Topology changes and skeleton rebinds are rejected rather than silently dropped.
"""
import bpy
import bisect
import hashlib
import json
import os
import struct
import sys
from pathlib import Path
from mathutils import Matrix, Quaternion, Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import native_editable_binary as binary
C=Matrix(((-1,0,0,0),(0,0,-1,0),(0,1,0,0),(0,0,0,1)));CI=C.transposed()
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def matrix(position,rotation,scale):return Matrix.LocRotScale(Vector(position),Quaternion(rotation),Vector(scale))
def invbind(b):return Matrix([b['inverseBind'][i*4:i*4+4]for i in range(3)]+[[0,0,0,1]])
def material(root,name,destination):
 import xml.etree.ElementTree as ET
 m=bpy.data.materials.new(name);m.use_nodes=True;m['origin']='derived preview of original Urho XML; original XML is authoritative';m['urho_xml']=name;x=ET.parse(root/'Original/assets'/name).getroot();p=m.node_tree.nodes.get('Principled BSDF')
 color=x.find("parameter[@name='MatDiffColor']")
 if color is not None:
  values=list(map(float,color.get('value').split()));p.inputs['Base Color'].default_value=values if len(values)==4 else values+[1]
 for element in x.findall('texture'):
  channel=element.get('unit');path=root/'Original/assets'/element.get('name');assert path.is_file();image=bpy.data.images.load(str(path),check_existing=True);image.filepath='//'+os.path.relpath(path,destination.parent);image['source_urho_texture']=element.get('name')
  if channel not in ('diffuse','albedo'):image.colorspace_settings.name='Non-Color'
  node=m.node_tree.nodes.new('ShaderNodeTexImage');node.image=image;node.label='Original '+str(channel)
  if channel in ('diffuse','albedo'):m.node_tree.links.new(node.outputs['Color'],p.inputs['Base Color'])
  elif channel=='normal':
   normal=m.node_tree.nodes.new('ShaderNodeNormalMap');m.node_tree.links.new(node.outputs['Color'],normal.inputs['Color']);m.node_tree.links.new(normal.outputs['Normal'],p.inputs['Normal'])
 return m
def native_world(m,anim,time):
 local=[matrix(b['position'],b['rotation'],b['scale'])for b in m['bones']];ids={b['name']:i for i,b in enumerate(m['bones'])}
 for tr in anim['tracks']:
  if tr['bone']not in ids:continue
  j=ids[tr['bone']];keys=tr['keys'];i=min(len(keys)-1,bisect.bisect_left([k[0]for k in keys],time));a,b=keys[max(0,i-1)],keys[i];u=max(0,min(1,(time-a[0])/max(1e-12,b[0]-a[0])));p,q,s=local[j].decompose();at=1
  if tr['mask']&1:p=Vector(a[at:at+3]).lerp(Vector(b[at:at+3]),u);at+=3
  if tr['mask']&2:
   qa,qb=Quaternion(a[at:at+4]),Quaternion(b[at:at+4]);sign=1 if qa.dot(qb)>=0 else -1;q=Quaternion([(1-u)*qa[k]+u*qb[k]*sign for k in range(4)]);q.normalize();at+=4
  if tr['mask']&4:s=Vector(a[at:at+3]).lerp(Vector(b[at:at+3]),u)
  local[j]=Matrix.LocRotScale(p,q,s)
 world=[]
 for j,b in enumerate(m['bones']):world.append(local[j]if b['parent']==j else world[b['parent']]@local[j])
 return world
def create(root,spec,destination):
 assert not destination.exists();m=binary.model(root/'Original/assets'/spec['model']);bpy.ops.wm.read_factory_settings(use_empty=True);scene=bpy.context.scene;scene.render.fps=30;scene['origin']='DERIVED_EDITABLE_FROM_VERIFIED_ORIGINAL_URHO; not recovered Tripo/Blender source';scene['spec_id']=spec['id'];scene['source_mdl_sha256']=sha(root/'Original/assets'/spec['model'])
 mats=[material(root,p,destination)for p in spec['materials']];rig=None
 if m['bones']:
  arm=bpy.data.armatures.new('Original Urho Skeleton');rig=bpy.data.objects.new('Original Urho Rig',arm);scene.collection.objects.link(rig);bpy.context.view_layer.objects.active=rig;rig.select_set(True);bpy.ops.object.mode_set(mode='EDIT')
  for j,b in enumerate(m['bones']):
   bone=arm.edit_bones.new(b['name']);bone.length=.05
   if b['parent']!=j:bone.parent=arm.edit_bones[m['bones'][b['parent']]['name']]
   bone.matrix=C@invbind(b).inverted()@CI;bone.use_connect=False
  bpy.ops.object.mode_set(mode='OBJECT');rig.show_in_front=True
  scene['original_rig_rest']=json.dumps({b.name:[x for row in b.matrix_local for x in row]for b in rig.data.bones})
 for vb,v in enumerate(m['buffers']):
  points=binary.attribute(m,v,0,3);faces=[];slots=[];signature=[]
  for geometry,g in enumerate(m['geometries']):
   lod=next((l for l in g['lods']if l['vb']==vb),None)
   if not lod:continue
   ix=m['indices'][lod['ib']]['values'][lod['start']:lod['start']+lod['count']]
   for at in range(0,len(ix),3):faces.append(tuple(reversed(ix[at:at+3])));slots.append(geometry)
  mesh=bpy.data.meshes.new('OriginalVB'+str(vb));mesh.from_pydata([C.to_3x3()@Vector(p)for p in points],[],faces);mesh.update();ob=bpy.data.objects.new('EditableVB'+str(vb),mesh);scene.collection.objects.link(ob);ob['source_vertex_buffer']=vb;ob['topology']=json.dumps(faces);ob['source_model_spec_id']=spec['id'];ob['source_model_legacy']=spec['model']
  for mat in mats:mesh.materials.append(mat)
  for p,slot in zip(mesh.polygons,slots):p.material_index=min(slot,len(mats)-1);p.use_smooth=True
  if(4,0)in v['attrs']:
   coords=binary.attribute(m,v,4,2);uv=mesh.uv_layers.new(name='Original UV')
   for loop in mesh.loops:uv.data[loop.index].uv=(coords[loop.vertex_index][0],1-coords[loop.vertex_index][1])
  if(1,0)in v['attrs']:
   normals=binary.attribute(m,v,1,3);mesh.normals_split_custom_set_from_vertices([C.to_3x3()@Vector(n)for n in normals])
   # Blender encodes custom loop normals in its own compressed representation.
   # Record its decoded import result, not an arbitrary source-vs-preview epsilon.
   stored=mesh.attributes.new('OriginalPreviewNormal','FLOAT_VECTOR','CORNER')
   for i,n in enumerate(mesh.corner_normals):stored.data[i].vector=n.vector
  if rig:
   ob.parent=rig;modifier=ob.modifiers.new('Original unchanged skin weights','ARMATURE');modifier.object=rig
   for b in m['bones']:ob.vertex_groups.new(name=b['name'])
   if(6,0)in v['attrs']and(7,0)in v['attrs']:
    weights=binary.attribute(m,v,6,4);joints=binary.attribute(m,v,7,4)
    for vertex,(ws,js)in enumerate(zip(weights,joints)):
     for weight,joint in zip(ws,js):
      if weight:ob.vertex_groups[int(joint)].add([vertex],weight,'REPLACE')
 for file in spec.get('animations',[]):
  anim=binary.animation(root/'Original/assets'/file);action=bpy.data.actions.new('Original:'+Path(file).stem);action.use_fake_user=True;action['source_uani']=file;rig.animation_data_create();rig.animation_data.action=action
  times=sorted({0.,anim['duration'],*(k[0]for t in anim['tracks']for k in t['keys'])});rest=[rig.data.bones[b['name']].matrix_local.copy()for b in m['bones']]
  for time in times:
   frame=1+time*30;world=native_world(m,anim,time);pose=[C@w@invbind(b)@CI@r for w,b,r in zip(world,m['bones'],rest)]
   for j,b in enumerate(m['bones']):
    local=rest[j].inverted()@pose[j]if b['parent']==j else rest[j].inverted()@rest[b['parent']]@pose[b['parent']].inverted()@pose[j]
    pb=rig.pose.bones[b['name']];pb.rotation_mode='QUATERNION';pb.location,pb.rotation_quaternion,pb.scale=local.decompose()
    for field in ['location','rotation_quaternion','scale']:pb.keyframe_insert(field,frame=frame,group=b['name'])
  for layer in action.layers:
   for strip in layer.strips:
    for bag in getattr(strip,'channelbags',[]):
     for curve in bag.fcurves:
      for key in curve.keyframe_points:key.interpolation='LINEAR'
  scene.frame_end=max(scene.frame_end,round(1+anim['duration']*30))
 scene.frame_set(1);destination.parent.mkdir(parents=True,exist_ok=True);bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(destination),compress=True)
 return {'id':spec['id'],'origin':'derived-editable-original-Urho','originalAuthoringSourceRecovered':False,'vertexBuffers':len(m['buffers']),'vertices':sum(v['count']for v in m['buffers']),'bones':len(m['bones']),'geometryGroups':len(m['geometries']),'animations':len(spec.get('animations',[])),'sourceMDLSHA256':scene['source_mdl_sha256'],'rendered':False}
def export(root,spec,scene_path,out,edit=False,loaded=False):
 assert not out.exists();out.mkdir(parents=True);before=sha(scene_path)
 if not loaded:bpy.ops.wm.open_mainfile(filepath=str(scene_path),load_ui=False,use_scripts=False)
 assert bpy.context.scene['spec_id']==spec['id'];assert bpy.context.scene['source_mdl_sha256']==sha(root/'Original/assets'/spec['model']);m=binary.model(root/'Original/assets'/spec['model']);raw=bytearray(m['raw']);positions_changed=uv_changed=0
 if m['bones']:
  rig=next(o for o in bpy.data.objects if o.type=='ARMATURE');expected=json.loads(bpy.context.scene['original_rig_rest']);assert set(expected)=={b.name for b in rig.data.bones},'Skeleton edits require an explicit new binding export'
  assert all(max(abs(a-b)for a,b in zip(expected[bone.name],[x for row in bone.matrix_local for x in row]))<1e-7 for bone in rig.data.bones),'Rest/rebind changes are not silently discarded'
 for ob in bpy.context.scene.objects:
  if'source_vertex_buffer'not in ob:continue
  # matrix_local is reconstructed through parent inverse and acquires ULP
  # noise under rotated/nonuniform prefab parents. matrix_basis is the actual
  # authored local TRS; parent inverse must also remain the imported identity.
  assert all(abs(mat[r][c]-(1 if r==c else 0))<1e-7 for mat in (ob.matrix_basis,ob.matrix_parent_inverse)for r in range(4)for c in range(4)),'Apply mesh edits in Edit Mode; object transform edits need explicit conversion'
  assert all(mod.type=='ARMATURE'for mod in ob.modifiers),'Unevaluated topology modifiers are not silently dropped'
  v=m['buffers'][ob['source_vertex_buffer']];mesh=ob.data;assert len(mesh.vertices)==v['count']and[tuple(p.vertices)for p in mesh.polygons]==[tuple(f)for f in json.loads(ob['topology'])],'Topology editing needs an explicit new-buffer export; refusing to drop it'
  assert not mesh.shape_keys or len(mesh.shape_keys.key_blocks)<=1,'Shape-key editing needs an explicit morph conversion'
  if m['bones']and(6,0)in v['attrs']:
   weights=binary.attribute(m,v,6,4);joints=binary.attribute(m,v,7,4)
   for vertex,ws,js in zip(mesh.vertices,weights,joints):
    original={m['bones'][int(j)]['name']:w for w,j in zip(ws,js)if w}
    current={ob.vertex_groups[g.group].name:g.weight for g in vertex.groups if g.weight}
    assert original==current,'Skin-weight editing requires explicit weight-buffer export; not silently dropped'
  source_points=binary.attribute(m,v,0,3)
  moving=edit or any(tuple(CI.to_3x3()@vertex.co)!=tuple(source_points[j])for j,vertex in enumerate(mesh.vertices))
  if(1,0)in v['attrs']and not moving:
   stored=mesh.attributes.get('OriginalPreviewNormal');assert stored
   assert all((mesh.corner_normals[i].vector-n.vector).length<1e-7 for i,n in enumerate(stored.data)),'Custom normal edits need explicit normal/tangent export; not silently dropped'
  if edit and positions_changed==0:mesh.vertices[0].co.x+=.01
  original=binary.attribute(m,v,0,3);at=v['start']+v['attrs'][(0,0)]['offset']
  for j,vertex in enumerate(mesh.vertices):
   value=CI.to_3x3()@vertex.co
   if tuple(value)!=tuple(original[j]):struct.pack_into('<3f',raw,at+j*v['stride'],*value);positions_changed+=1
  if(4,0)in v['attrs']:
   original_uv=binary.attribute(m,v,4,2);per_vertex={};layer=mesh.uv_layers.get('Original UV');assert layer
   for loop in mesh.loops:
    value=tuple(layer.data[loop.index].uv);old=per_vertex.setdefault(loop.vertex_index,value);assert old==value,'Split UV needs explicit vertex duplication; refusing to silently merge'
   for j,value in per_vertex.items():
    initial=struct.unpack('<2f',struct.pack('<2f',original_uv[j][0],1-original_uv[j][1]))
    if value!=initial:struct.pack_into('<2f',raw,v['start']+j*v['stride']+v['attrs'][(4,0)]['offset'],value[0],1-value[1]);uv_changed+=1
 if positions_changed:
  current=binary.model(root/'Original/assets'/spec['model']);all_points=[]
  for v in current['buffers']:
   off=v['attrs'][(0,0)]['offset'];all_points.extend(struct.unpack_from('<3f',raw,v['start']+i*v['stride']+off)for i in range(v['count']))
  bounds=[min(p[k]for p in all_points)for k in range(3)]+[max(p[k]for p in all_points)for k in range(3)];struct.pack_into('<6f',raw,m['boundsAt'],*bounds)
 candidate=out/Path(spec['model']).name;candidate.write_bytes(raw);result={'id':spec['id'],'sourceMDLSHA256':sha(root/'Original/assets'/spec['model']),'exportedMDLSHA256':sha(candidate),'unchangedModelByteExact':bytes(raw)==m['raw'],'positionEdits':positions_changed,'uvEdits':uv_changed,'topologyPreserved':True,'allOtherRawChannelsPreserved':True,'normalTangentPolicy':'original raw normal/tangent channels preserved; regeneration for edited geometry is not implemented','materials':[],'animations':[],'sourceSceneUnchanged':sha(scene_path)==before,'rendered':False}
 for name in spec['materials']:
  path=root/'Original/assets'/name;editable=root/'Editable/Materials'/name;selected=editable if editable.is_file()else path;dest=out/'Materials'/name;dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(selected.read_bytes());result['materials'].append({'path':name,'sourceSHA256':sha(path),'exportedSHA256':sha(dest),'byteExact':sha(path)==sha(dest),'fromEditableXml':editable.is_file()})
 # Bone/UANI validation uses evaluated Blender matrices and the same original
 # native basis contract; the standalone numeric worker writes and compares it.
 if spec.get('animations'):
  import numpy as np
  rig=next(o for o in bpy.data.objects if o.type=='ARMATURE');names=[b['name']for b in m['bones']]
  for file in spec['animations']:
   action=next(a for a in bpy.data.actions if a.get('source_uani')==file);rig.animation_data.action=action
   slots=[s for s in action.slots if s.target_id_type=='OBJECT']
   if len(slots)==1:rig.animation_data.action_slot=slots[0]
   anim=binary.animation(root/'Original/assets'/file);times=sorted({0.,anim['duration'],*(k[0]for t in anim['tracks']for k in t['keys'])});poses=[]
   for time in times:
    frame=1+time*30;bpy.context.scene.frame_set(int(frame),subframe=frame%1);ev=rig.evaluated_get(bpy.context.evaluated_depsgraph_get());poses.append(np.stack([np.asarray(ev.pose.bones[n].matrix)for n in names]))
   target=out/(Path(file).stem+'.npz');np.savez(target,poses=np.asarray(poses),rest=np.stack([np.asarray(rig.data.bones[n].matrix_local)for n in names]),names=np.asarray(names),time=np.asarray(times));result['animations'].append({'source':file,'sample':target.name,'keyTimes':len(times)})
 assert sha(scene_path)==before;return result
def main():
 args=sys.argv[sys.argv.index('--')+1:];mode=args[0];root=Path(args[1]).resolve();spec=json.loads((root/'SPECS.json').read_text())[args[2]];output=Path(args[3]).resolve()
 if mode=='create':result=create(root,spec,output);report=output.with_suffix('.json')
 else:result=export(root,spec,root/'Editable'/(spec['id']+'.blend'),output,mode=='edit-proof');report=output/'roundtrip.json'
 report.write_text(json.dumps(result,indent=2)+'\n');print('DERIVED_EDITABLE',json.dumps(result))
if __name__=='__main__':main()

"""Preserve complete original Urho XML node/component assemblies in Blender.

This is an explicit DERIVED editing bridge, not recovered upstream architecture.
Unchanged prefabs and model buffers export byte-for-byte. Native XML remains
authoritative for non-mesh components and all original component attributes.
"""
import bpy
import hashlib
import json
import os
from pathlib import Path
import xml.etree.ElementTree as ET
from mathutils import Matrix
import native_editable_blender as base

def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def values(text,default):return list(map(float,text.split()))if text else default
def native_local(attrs):return base.matrix(values(attrs.get('Position'),[0,0,0]),values(attrs.get('Rotation'),[1,0,0,0]),values(attrs.get('Scale'),[1,1,1]))
def flatten(m):return [v for row in m for v in row]
def create(root,spec,specs,destination):
 assert not destination.exists();bpy.ops.wm.read_factory_settings(use_empty=True);scene=bpy.context.scene
 scene['origin']='DERIVED_EDITABLE_FROM_VERIFIED_ORIGINAL_URHO; complete original prefab assembly; not recovered architecture source';scene['spec_id']=spec['id'];scene['source_prefab_sha256']=sha(root/'Original/assets'/spec['prefab']);nodes={};templates={};draws=0
 for row in spec['nodes']:
  ob=bpy.data.objects.new('Node-'+str(row['index'])+'-'+row['attributes'].get('Name',''),None);scene.collection.objects.link(ob);ob['source_node_index']=row['index'];ob['source_node_attributes']=json.dumps(row['attributes']);ob['source_node_parent']=-1 if row['parent']is None else row['parent'];ob.empty_display_size=.1
  if row['parent']is not None:ob.parent=nodes[row['parent']]
  ob.matrix_basis=base.C@native_local(row['attributes'])@base.CI;ob['original_local_matrix']=flatten(ob.matrix_basis);nodes[row['index']]=ob
 for i,row in enumerate(spec['components']):
  ob=bpy.data.objects.new('Component-'+str(i)+'-'+row['type'],None);scene.collection.objects.link(ob);ob.parent=nodes[row['node']];ob.matrix_local=Matrix.Identity(4);ob['source_component_index']=i;ob['source_component_attributes']=json.dumps(row['attributes']);ob['source_component_type']=row['type'];ob.empty_display_size=.03
  if 'modelSpec'not in row:continue
  identity=row['modelSpec'];part=specs[identity]
  if identity not in templates:
   path=root/'Editable/Models'/(identity+'.blend');assert path.is_file(),str(path)
   with bpy.data.libraries.load(str(path),link=False)as(src,dst):dst.objects=src.objects
   templates[identity]=[o for o in dst.objects if o and 'source_vertex_buffer'in o]
   assert len(templates[identity])>0
  for template in templates[identity]:
   child=template.copy();child.data=template.data;scene.collection.objects.link(child);child.parent=ob;child.matrix_parent_inverse=Matrix.Identity(4);child.matrix_local=Matrix.Identity(4);child['source_component_index']=i;draws+=1
 for image in bpy.data.images:
  if image.get('source_urho_texture'):image.filepath='//'+os.path.relpath(root/'Original/assets'/image['source_urho_texture'],destination.parent)
 destination.parent.mkdir(parents=True,exist_ok=True);bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(destination),compress=True)
 return {'id':spec['id'],'nodes':len(nodes),'components':len(spec['components']),'meshObjects':draws,'modelSpecs':len(templates),'allOriginalXmlAttributesPreserved':True,'sourcePrefabSHA256':scene['source_prefab_sha256'],'origin':'derived-complete-original-Urho-prefab','rendered':False}

def export(root,spec,specs,scene_path,out,edit=False):
 assert not out.exists();out.mkdir(parents=True);before=sha(scene_path);bpy.ops.wm.open_mainfile(filepath=str(scene_path),load_ui=False,use_scripts=False);scene=bpy.context.scene;assert scene['spec_id']==spec['id'];assert scene['source_prefab_sha256']==sha(root/'Original/assets'/spec['prefab'])
 nodes={o['source_node_index']:o for o in scene.objects if 'source_node_index'in o};assert len(nodes)==len(spec['nodes']),'Node deletion/addition needs explicit XML structure export'
 if edit:nodes[0].location.x+=.025
 components={o['source_component_index']:o for o in scene.objects if o.type=='EMPTY'and'source_component_index'in o};assert len(components)==len(spec['components']),'Component structure changed; refusing to drop it'
 original=ET.parse(root/'Original/assets'/spec['prefab']);xmlnodes=[]
 def visit(n):
  xmlnodes.append(n)
  for child in n.findall('node'):visit(child)
 if original.getroot().tag=='node':visit(original.getroot())
 else:
  for n in original.getroot().findall('node'):visit(n)
 changed=[]
 for row in spec['nodes']:
  ob=nodes[row['index']];parent=ob.parent['source_node_index']if ob.parent else None;assert parent==row['parent'],'Reparenting requires explicit new prefab structure export';assert json.loads(ob['source_node_attributes'])==row['attributes']
  if max(abs(a-b)for a,b in zip(flatten(ob.matrix_basis),ob['original_local_matrix']))>1e-7:
   local=base.CI@ob.matrix_basis@base.C;pos,rot,scale=local.decompose();reconstructed=base.matrix(pos,rot,scale);assert max(abs(a-b)for a,b in zip(flatten(local),flatten(reconstructed)))<1e-5,'Urho TRS cannot encode shear'
   for key,v in [('Position',pos),('Rotation',rot),('Scale',scale)]:
    before_values=values(row['attributes'].get(key),{'Position':[0,0,0],'Rotation':[1,0,0,0],'Scale':[1,1,1]}[key]);v=list(v)
    if key=='Rotation'and sum(a*b for a,b in zip(before_values,v))<0:v=[-x for x in v]
    if max(abs(a-b)for a,b in zip(before_values,v))<1e-7:continue
    item=xmlnodes[row['index']].find("attribute[@name='"+key+"']")
    if item is None:item=ET.SubElement(xmlnodes[row['index']],'attribute',{'name':key})
    item.set('value',' '.join(format(float(x),'.9g')for x in v))
   changed.append(row['index'])
 groups={}
 for row in spec['components']:
  ci=spec['components'].index(row);ob=components[ci];assert ob.parent==nodes[row['node']];assert flatten(ob.matrix_basis)==flatten(Matrix.Identity(4));assert json.loads(ob['source_component_attributes'])==row['attributes']
  if 'modelSpec'in row:
   meshes=[o for o in scene.objects if o.parent==ob and'source_vertex_buffer'in o];expected=specs[row['modelSpec']];assert meshes,'Original mesh component missing';groups.setdefault(row['modelSpec'],[]).append(meshes)
 target=out/'Prefab.xml'
 if not changed:target.write_bytes((root/'Original/assets'/spec['prefab']).read_bytes())
 else:original.write(target,encoding='utf-8',xml_declaration=True)
 reports=[]
 for identity,instances in groups.items():
  canonical=sorted(instances[0],key=lambda o:o['source_vertex_buffer']);expected_indices=[o['source_vertex_buffer']for o in canonical]
  def signature(o):return ([tuple(v.co)for v in o.data.vertices],[tuple(p.vertices)for p in o.data.polygons],[[tuple(d.uv)for d in layer.data]for layer in o.data.uv_layers])
  for objects in instances[1:]:
   objects=sorted(objects,key=lambda o:o['source_vertex_buffer']);assert[o['source_vertex_buffer']for o in objects]==expected_indices
   assert all(a.data==b.data or signature(a)==signature(b)for a,b in zip(canonical,objects)),'Instances of shared original MDL differ; make an explicit new model resource'
  sub=bpy.data.scenes.new('Export-'+identity);sub['spec_id']=identity;sub['source_mdl_sha256']=sha(root/'Original/assets'/specs[identity]['model'])
  for ob in canonical:sub.collection.objects.link(ob)
  bpy.context.window.scene=sub
  result=base.export(root,specs[identity],scene_path,out/'Models'/identity,edit=edit and not reports,loaded=True);reports.append(result)
  bpy.context.window.scene=scene;bpy.data.scenes.remove(sub)
 assert sha(scene_path)==before
 return {'id':spec['id'],'sourcePrefabSHA256':sha(root/'Original/assets'/spec['prefab']),'exportedPrefabSHA256':sha(target),'unchangedPrefabByteExact':not changed,'editedTransformNodes':changed,'nodes':len(nodes),'components':len(components),'models':reports,'sourceSceneUnchanged':True,'allOriginalNonMeshComponentsAndAttributesPreserved':True,'rendered':False}

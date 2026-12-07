"""Use headless Blender to author, export and photograph one building against its actual shell."""
import argparse
from functools import lru_cache
import hashlib
import json
import math
from pathlib import Path
import sys
import xml.etree.ElementTree as ET

import bpy
import bmesh
import numpy as np
from mathutils import Vector

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[3]
ASSETS=ROOT/'assets'
OUT=ASSETS/'building-roofs-v1'
sys.path.insert(0,str(HERE))
sys.dont_write_bytecode=True
import craft
sys.path.insert(0,str(ROOT/'.cli'))
from blend_to_urhox import Vertex, GeometryRange, write_mdl, center_of

parser=argparse.ArgumentParser()
parser.add_argument('kind',choices=['htBakery','htStables','htMill','htInn'])
parser.add_argument('--cache',type=Path,default=Path('/tmp/mk-roofs-v1'))
parser.add_argument('--samples',type=int,default=24)
parser.add_argument('--no-render',action='store_true')
args=parser.parse_args(sys.argv[sys.argv.index('--')+1:])
kind=args.kind
source=json.loads((args.cache/kind/'source.json').read_text())
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
scene.render.engine='CYCLES'
scene.cycles.samples=args.samples
scene.cycles.use_denoising=True
scene.cycles.max_bounces=4
scene.cycles.transparent_max_bounces=4
scene.render.resolution_x=840
scene.render.resolution_y=700
scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG'
scene.world=bpy.data.worlds.new('Soft daylight')
scene.world.use_nodes=True
bg=scene.world.node_tree.nodes.get('Background')
bg.inputs[0].default_value=(.74,.82,.94,1)
bg.inputs[1].default_value=.62
scene.view_settings.view_transform='AgX'
bpy.context.preferences.filepaths.save_version=0
def collection(name):
    c=bpy.data.collections.new(name)
    scene.collection.children.link(c)
    return c
base=collection('Original building • retained')
old=collection('Original roof • before')
new=collection('Replacement • authored meshes')
studio=collection('Daylight studio')

@lru_cache(None)
def material(ref):
    root=ET.parse(ASSETS/ref).getroot()
    params={p.get('name'):p.get('value') for p in root.findall('parameter')}
    m=bpy.data.materials.new(ref.split('/')[0]+' '+Path(ref).stem)
    m.use_nodes=True
    nodes=m.node_tree.nodes;links=m.node_tree.links
    bs=nodes.get('Principled BSDF')
    bs.inputs['Roughness'].default_value=float(params.get('Roughness','.84'))
    bs.inputs['Metallic'].default_value=min(.3,float(params.get('Metallic','0')))
    tex=root.find("texture[@unit='diffuse']")
    if tex is not None:
        im=bpy.data.images.load(str(ASSETS/tex.get('name')),check_existing=True)
        t=nodes.new('ShaderNodeTexImage');t.image=im
        color=t.outputs['Color']
        if 'VCol' in root.find('technique').get('name'):
            attr=nodes.new('ShaderNodeVertexColor');attr.layer_name='Source vertex color'
            mix=nodes.new('ShaderNodeMixRGB');mix.blend_type='MULTIPLY';mix.inputs[0].default_value=1
            links.new(color,mix.inputs[1]);links.new(attr.outputs['Color'],mix.inputs[2])
            bright=nodes.new('ShaderNodeVectorMath');bright.operation='SCALE'
            bright.inputs['Scale'].default_value=float(params.get('MatDiffColor','1').split()[0])
            links.new(mix.outputs[0],bright.inputs[0]);color=bright.outputs[0]
        links.new(color,bs.inputs['Base Color'])
    normal=root.find("texture[@unit='normal']")
    if normal is not None:
        im=bpy.data.images.load(str(ASSETS/normal.get('name')),check_existing=True)
        im.colorspace_settings.name='Non-Color'
        t=nodes.new('ShaderNodeTexImage');t.image=im
        norm=nodes.new('ShaderNodeNormalMap');norm.inputs['Strength'].default_value=.39
        links.new(t.outputs['Color'],norm.inputs['Color']);links.new(norm.outputs[0],bs.inputs['Normal'])
    return m

def coords(v):
    return np.column_stack((v[:,0],-v[:,2],v[:,1])).astype('f4')

def import_object(name,data,spec,coll,mask=None):
    tri=data['tri'];slots=data['mat']
    if mask is not None:tri=tri[mask];slots=slots[mask]
    ids,newtri=np.unique(tri,return_inverse=True)
    faces=newtri.reshape(-1,3)
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(coords(data['vertices'][ids]-np.array(spec['pivot'])).tolist(),[],faces.tolist())
    for ref in spec['materials']:mesh.materials.append(material(ref))
    mesh.polygons.foreach_set('material_index',slots.astype('i4'))
    uv=data['uv'][tri].copy();uv[:,:,1]=1-uv[:,:,1]
    mesh.uv_layers.new(name='Source UV').data.foreach_set('uv',uv.ravel())
    attr=mesh.color_attributes.new(name='Source vertex color',type='FLOAT_COLOR',domain='POINT')
    attr.data.foreach_set('color',data['color'][ids].astype('f4').ravel()/255)
    mesh.polygons.foreach_set('use_smooth',np.ones(len(faces),bool))
    mesh.normals_split_custom_set_from_vertices(coords(data['normal'][ids]).tolist())
    mesh.update()
    obj=bpy.data.objects.new(name,mesh);coll.objects.link(obj)
    x,h,z=spec['pivot'];obj.location=(x,-z,h)
    obj['shipping_model']=spec['model']
    return obj

plans={'htBakery':craft.masonry_arch,'htStables':craft.stable,'htMill':craft.mill,'htInn':craft.inn}
parts=plans[kind]()
targets=set(p.node for p in parts)
for name,spec in source.items():
    with np.load(args.cache/kind/(name+'.npz')) as data:
        obj=import_object(name,data,spec,old if name in targets else base)
        if name in targets and data['keep'].any():
            import_object(name+'Window',data,spec,new,data['keep'])
        if name in ('Workpiece','Embers'):obj.hide_render=True;obj.hide_set(True)
objects=[p.object(new,material(craft.MAT)) for p in parts]
# Engine model positions are source-node local, including original nonzero pivots.
def U(co):return (float(co[0]),float(co[2]),float(-co[1]))
role_segments={}
def export(node):
    spans=[]
    role_segments[node]=spans
    pivot=Vector(source.get(node,source.get('Roof',{}))['pivot'])
    verts=[];index=[];ids={};points=[]
    for obj in (o for o in objects if o['replacement_node']==node):
        mesh=obj.data.copy()
        bm=bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.triangulate(bm,faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        mesh.calc_loop_triangles()
        mesh.calc_tangents()
        obj['triangles_exported']=len(mesh.loop_triangles)
        obj['first_triangle']=len(index)//3
        uv=mesh.uv_layers.active.data
        role_attr=mesh.attributes['Construction role'].data
        for tri in mesh.loop_triangles:
            role=craft.ROLES[role_attr[tri.polygon_index].value]
            first=len(index)//3
            if spans and spans[-1]['role']==role and spans[-1]['object']==obj.name:
                spans[-1]['count']+=1
            else:
                spans.append({'first':first,'count':1,'role':role,'object':obj.name})
            for i in tri.loops:
                loop=mesh.loops[i];co=tuple(Vector(U(mesh.vertices[loop.vertex_index].co))-pivot)
                n=U(loop.normal);t=U(loop.tangent)+(float(-loop.bitangent_sign),)
                tex=uv[i].uv;q=(float(tex.x),1-float(tex.y))
                key=(co,n,t,q)
                if key not in ids:
                    ids[key]=len(verts)
                    verts.append(Vertex(co,n,(255,255,255,255),q,q,t));points.append(co)
                index.append(ids[key])
        bpy.data.meshes.remove(mesh)
    mdl=OUT/kind/(node+'.mdl')
    write_mdl(mdl,verts,index,[GeometryRange(0,0,len(index),center_of(points))],
              [(3,0,0),(3,1,0),(6,5,0),(2,4,0),(4,3,0),(2,8,0)])
    return {'node':node,'model':str(mdl.relative_to(ASSETS)),'materials':[craft.MAT],'pivot':list(pivot),
            'triangles':len(index)//3,'vertices':len(verts),'bytes':mdl.stat().st_size,
            'worldBoundsUm':np.stack([np.min(points,0)+list(pivot),np.max(points,0)+list(pivot)]).round(5).tolist()}

falsework=None
if kind=='htBakery':
    temporary=collection('Construction only • remove once the arch is keyed')
    obj=craft.vault_centering().object(temporary,material(craft.MAT))
    objects.append(obj)
    falsework=export('VaultCentering')
    objects.pop()
    temporary.hide_render=temporary.hide_viewport=True
roles={
 'htBakery':['roof-cover','roof-frame','trim','roof-cover','roof-cover','support/posts','trim'],
 'htStables':['support/posts','roof-cover','ridge','roof-cover'],
 'htMill':['support/posts','roof-cover','ridge','roof-cover','roof-cover'],
 'htInn':['roof-cover','ridge','roof-frame','support/posts','support/posts','roof-cover']}
exports=[export(name) for name in source if name in targets]
for name in source:
    if name in targets and 'sourceTrianglesRetainedByGroupHalfOpen' in source[name]:
        mdl=OUT/kind/(name+'Window.mdl'); mask=source[name]['sourceTrianglesRetainedByGroupHalfOpen']
        exports.append({'node':name+'Window','model':str(mdl.relative_to(ASSETS)),'materials':source[name]['materials'],
                        'pivot':source[name]['pivot'],'triangles':sum(b-a for group in mask for a,b in group),
                        'sourceNode':name,'retainedRangesHalfOpen':mask,'bytes':mdl.stat().st_size})
prefab=ET.Element('node',id='1')
def field(n,k,v):ET.SubElement(n,'attribute',name=k,value=v)
field(prefab,'Name',kind+' replacement roof')
for i,spec in enumerate(exports):
    n=ET.SubElement(prefab,'node',id=str(i+2))
    field(n,'Name',spec['node']);field(n,'Position',' '.join(f'{v:.8g}' for v in spec['pivot']))
    field(n,'Rotation','1 0 0 0');field(n,'Scale','1 1 1')
    c=ET.SubElement(n,'component',type='StaticModel',id=str(i+2))
    field(c,'Model','Model;'+spec['model']);field(c,'Material','Material;'+';'.join(spec['materials']));field(c,'Cast Shadows','true')
ET.indent(prefab)
ET.ElementTree(prefab).write(OUT/kind/'RoofPatch.xml',encoding='utf-8',xml_declaration=True)
manifest={'sourcePrefab':('inn-counter-v1/Prefab.xml' if kind=='htInn' else 'interiors-v1/buildings/'+kind+'/Prefab.xml'),'hideOrReplaceSourceNodes':[n for n in source if n in targets],
          'retainedSourceNodes':[n for n in source if n not in targets],'replacementMeshes':exports,
          'originalNodes':source,'authorObjects':[],
          'constructionSegmentsByReplacementNode':role_segments}
for obj,role in zip(objects,roles[kind],strict=True):
    obj['construction_role']=role
    manifest['authorObjects'].append({'object':obj.name,'node':obj['replacement_node'],'role':role,'triangles':obj['triangles_exported'],'firstTriangle':obj['first_triangle']})
if falsework:
    manifest['constructionOnly']=[dict(falsework,firstThreshold=.621176,hideAtThreshold=.88,
        note='Seat centers on the springing ledgers, close masonry from both walls, remove the wooden ribs after keying the crown.')]
(HERE/(kind+'-interface.json')).write_text(json.dumps(manifest,ensure_ascii=False,indent=2))
# Match foreground, optical scale and daylight for before/after; mill requires greater vertical space.
centers={'htBakery':(1.55,1.85,2.45),'htStables':(-3.07,.54,2.51),'htMill':(-3.23,2.01,4.48),'htInn':(-6.05,1.32,2.82)}
close={'htBakery':(2.00,2.68,3.57),'htStables':(-2.82,1.16,4.47),'htMill':(-3.73,1.87,8.50),'htInn':(-6.59,1.07,4.66)}
center=craft.B(centers[kind]);angle=Vector((.62,-1.28,.80)).normalized()
def set_camera(pos,scale):
    cam.location=pos+angle*28
    cam.rotation_euler=(-angle).to_track_quat('-Z','Y').to_euler()
    cam.data.ortho_scale=scale
cam=bpy.data.objects.new('Daylight • matched orthographic lens',bpy.data.cameras.new('Orthographic'))
studio.objects.link(cam);scene.camera=cam;cam.data.type='ORTHO'
ground=bpy.data.meshes.new('ground')
ground.from_pydata([(-90,-90,-.10),(90,-90,-.10),(90,90,-.10),(-90,90,-.10)],[],[(0,1,2,3)])
floor=bpy.data.objects.new('Neutral ground',ground);studio.objects.link(floor)
m=bpy.data.materials.new('Daylight warm stone');m.diffuse_color=(.36,.33,.28,1);floor.data.materials.append(m)
sun=bpy.data.objects.new('Broad late morning sun',bpy.data.lights.new('Sun','SUN'));studio.objects.link(sun)
sun.rotation_euler=Vector((.55,.4,-1.22)).to_track_quat('-Z','Y').to_euler()
sun.data.energy=2.9;sun.data.angle=.19;sun.data.color=(1,.93,.81)
key=bpy.data.objects.new('Sky bounce',bpy.data.lights.new('Fill','AREA'));studio.objects.link(key)
key.location=center+Vector((-4,-5,9));key.rotation_euler=(center-key.location).to_track_quat('-Z','Y').to_euler()
key.data.energy=510;key.data.shape='DISK';key.data.size=8
old.hide_render=True;old.hide_viewport=True
set_camera(center,16.4)
bpy.context.view_layer.update()
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':area.spaces.active.region_3d.view_perspective='CAMERA'
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/(kind+'.blend')),compress=True,relative_remap=True)
if not args.no_render:
    for label in ('after','before','detail'):
        old.hide_render=old.hide_viewport=label!='before'
        new.hide_render=new.hide_viewport=label=='before'
        target=craft.B(close[kind]) if label=='detail' else center
        set_camera(target,{'htBakery':9.45,'htStables':10.3,'htMill':8.8,'htInn':10.1}[kind] if label=='detail' else 16.4)
        scene.render.filepath=str(HERE/(kind+'-'+label+'.png'))
        bpy.ops.render.render(write_still=True)
print('ROOF_EXPORT',kind,[(s['node'],s['triangles']) for s in exports],flush=True)

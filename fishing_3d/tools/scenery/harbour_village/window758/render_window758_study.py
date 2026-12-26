"""Cycles rendering of real packaged GLB triangles; no game camera or Windows measurements.
Room return/source shaders reconstruct the shipped analytic model using the one measured
emitter centroid. Cycles studio direct light, tone mapping and glass are not Godot pixels."""
from pathlib import Path
import bpy,sys,math,struct,json
from mathutils import Vector
import argparse
args=argparse.ArgumentParser(description=__doc__)
args.add_argument('--assets',type=Path,required=True,help='fishing_3d/assets/photoreal folder holding installed assets')
args.add_argument('--baseline',type=Path,required=True,help='unaltered af2d0042 harbour_village_windows folder (real LFS files)')
args.add_argument('--out',type=Path,required=True)
inputs=args.parse_args(sys.argv[sys.argv.index('--')+1:])
kit=inputs.assets.resolve();old=inputs.baseline.resolve();out=inputs.out.resolve();out.mkdir(exist_ok=True,parents=True)
scale=.62
scene=None
def raw(f):
    a=f.read_bytes();n=struct.unpack_from('<I',a,12)[0];j=json.loads(a[20:20+n]);z=a[28+n:]
    def acc(i):
        ac=j['accessors'][i];v=j['bufferViews'][ac['bufferView']]
        fmt={5120:'b',5121:'B',5122:'h',5123:'H',5125:'I',5126:'f'}[ac['componentType']]*{'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[ac['type']]
        d=struct.calcsize('<'+fmt);stride=v.get('byteStride',d);start=v.get('byteOffset',0)+ac.get('byteOffset',0)
        a=[struct.unpack_from('<'+fmt,z,start+k*stride) for k in range(ac['count'])]
        if ac.get('normalized'):a=[tuple(x/{5121:255,5123:65535}[ac['componentType']] for x in v) for v in a]
        return a
    ret={}
    for p in j['meshes'][0]['primitives']:
        tag=j['materials'][p['material']]['name'];vals={k:acc(v) for k,v in p['attributes'].items()};ret[tag]=vals, [i[0] for i in acc(p['indices'])]
    return ret
def blend(q):return Vector((q[0],-q[2],q[1]))
def mat(name,kind,day,color=None,lamp=None,state=1):
    m=bpy.data.materials.new(name);m.use_nodes=True;nt=m.node_tree;n=nt.nodes;bs=n.get('Principled BSDF');links=nt.links
    vcol=n.new('ShaderNodeVertexColor');vcol.layer_name='Color'
    def node(t,op=None):
        v=n.new(t)
        if op:v.operation=op
        return v
    if kind=='glass':
        bs.inputs['Base Color'].default_value=(.94,.965,.957,1)
        bs.inputs['Transmission Weight'].default_value=.98;bs.inputs['IOR'].default_value=1.51;bs.inputs['Roughness'].default_value=.095
        # Thin-sheet studio approximation of the opaque screen transmission pass. It avoids
        # noisy caustics from path tracing two parallel 8 mm faces under a tiny sun.
        fo=n.new("ShaderNodeFresnel");fo.inputs['IOR'].default_value=1.51
        tr=n.new("ShaderNodeBsdfTransparent");tr.inputs['Color'].default_value=(.956,.970,.961,1)
        spec=n.new("ShaderNodeBsdfGlossy");spec.inputs['Roughness'].default_value=.11
        mix=n.new("ShaderNodeMixShader");links.new(fo.outputs[0],mix.inputs[0]);links.new(tr.outputs[0],mix.inputs[1]);links.new(spec.outputs[0],mix.inputs[2])
        links.new(mix.outputs[0],n.get('Material Output').inputs['Surface'])
        return m
    def vari(inp,v):
        if isinstance(v,bpy.types.NodeSocket):links.new(v,inp)
        else:inp.default_value=v
    def math1(op,a,b):
        z=node('ShaderNodeMath',op);vari(z.inputs[0],a);vari(z.inputs[1],b);return z.outputs[0]
    def vv(op,a,b=None,sc=None):
        z=node('ShaderNodeVectorMath',op);vari(z.inputs[0],a)
        if b is not None:vari(z.inputs[1],b)
        if sc is not None:vari(z.inputs['Scale'],sc)
        return z.outputs['Value'] if op in ('LENGTH','DOT_PRODUCT') else z.outputs['Vector']
    geom=node('ShaderNodeNewGeometry')
    base=color if color else vcol.outputs['Color']
    base=vv('SCALE',base,sc=(.42 if kind not in ('wall','roof') else (.58 if kind=='wall' else .70)))
    vari(bs.inputs['Base Color'],base);bs.inputs['Roughness'].default_value=.77 if kind!='roof' else .72
    if kind in ('back','recv','emitter','oldback') and not day and state>0:
        lampcolor=(1.,.59,.29) if state==1 else (.73,.85,1.)
        if kind=='emitter':statevec=vv('SCALE',lampcolor,sc=2.4)
        elif kind=='oldback':statevec=vv('SCALE',(.90,.61,.31) if state==1 else (.72,.86,1.0),sc=.55)
        else:
            ray=vv('SUBTRACT',lamp,geom.outputs['Position'])
            rr=vv('DOT_PRODUCT',ray,ray);cosine=math1('MAXIMUM',0.,vv('DOT_PRODUCT',geom.outputs['Normal'],vv('NORMALIZE',ray)))
            fall=math1('DIVIDE',.103,math1('ADD',.05,rr));fac=math1('MULTIPLY',fall,math1('ADD',.065,math1('MULTIPLY',.935,cosine)))
            rgb=node('ShaderNodeSeparateXYZ');vari(rgb.inputs[0],vv('MAXIMUM',vcol.outputs['Color'],(.006,.006,.006)))
            cv=node('ShaderNodeCombineXYZ')
            for k in range(3):vari(cv.inputs[k],math1('POWER',rgb.outputs[k],.5))
            cr=cv.outputs[0]
            rx=vv('ADD',(.065,.065,.065),vv('SCALE',cr,sc=.75))
            statevec=vv('SCALE',vv('MULTIPLY',lampcolor,rx),sc=fac)
        vari(bs.inputs['Emission Color'],statevec)
        # Exact local illumination already includes a baked single-bounce approximation.
        # The glow is seen through the glass without relighting every receiver a second time.
        lp=node('ShaderNodeLightPath');ds=math1('SUBTRACT',1.,lp.outputs['Is Diffuse Ray'])
        vari(bs.inputs['Emission Strength'],ds)
    return m
def clear(day):
    global scene
    bpy.ops.wm.read_factory_settings(use_empty=True);scene=bpy.context.scene
    world=bpy.data.worlds.new('day' if day else 'night');scene.world=world;world.use_nodes=True
    bg=world.node_tree.nodes.get('Background')
    bg.inputs['Color'].default_value=(.61,.71,.79,1) if day else (.20,.27,.40,1);bg.inputs['Strength'].default_value=.60 if day else .12
    bpy.ops.object.light_add(type='SUN');sun=bpy.context.object;sun.rotation_euler=Vector((.58,.71,-.82)).to_track_quat('-Z','Y').to_euler();sun.data.energy=2.1 if day else .21;sun.data.angle=math.radians(12);sun.data.color=(1,.91,.79) if day else (.58,.73,1.)
    scene.render.engine='CYCLES';scene.cycles.samples=24;scene.cycles.use_denoising=False;scene.cycles.max_bounces=6;scene.cycles.diffuse_bounces=2;scene.render.threads_mode='FIXED';scene.render.threads=2
    scene.render.resolution_x=580;scene.render.resolution_y=392;scene.render.resolution_percentage=100;scene.view_settings.view_transform='AgX';scene.render.image_settings.file_format='PNG'
def create(f,day,mid=None,is_old=False):
    data=raw(f);lamps={}
    if 'joinery' in data:
        xx=data['joinery'][0]
        for i,(u,v) in enumerate(xx.get('TEXCOORD_1',[])):
            if abs(abs(v-.5)-.21875)<.001 and xx['TEXCOORD_0'][i][0]>31.99:
                lamps.setdefault(round(u*256)-1,[]).append(blend(xx['POSITION'][i]))
    lamps={i:sum(v,Vector())/len(v) for i,v in lamps.items()}
    if mid is None:mid=0
    for tag,(ar,ix) in data.items():
        V=[blend(v) for v in ar['POSITION']]
        fs=[tuple(ix[j:j+3]) for j in range(0,len(ix),3)]
        mesh=bpy.data.meshes.new(f.stem+' '+tag);mesh.from_pydata(V,[],fs);mesh.update()
        ob=bpy.data.objects.new(tag,mesh);bpy.context.collection.objects.link(ob)
        cols=mesh.color_attributes.new(name='Color',type='FLOAT_COLOR',domain='POINT')
        for i,c in enumerate(ar['COLOR_0']):cols.data[i].color=tuple(c[:3])+(1,)
        tags={}
        for k,face in enumerate(fs):
            i=face[0];u,v=ar['TEXCOORD_1'][i];rid=round(u*256)-1
            typ=tag;this=-1
            if tag=='joinery' and rid==mid:
                if abs(abs(v-.5)-.125)<.001:typ='oldback' if is_old else 'back';this=rid
                elif abs(abs(v-.5)-.21875)<.001:typ='emitter' if ar['TEXCOORD_0'][i][0]>31.99 else 'recv';this=rid
            key=(typ,this)
            if key not in tags:
                m=mat(f'{f.stem}-{typ}-{this}',typ,day,lamp=lamps.get(rid),state=1);tags[key]=len(mesh.materials);mesh.materials.append(m)
            mesh.polygons[k].material_index=tags[key]
    return lamps
def surround(day):
    # Four strips around the real opening, not a solid wall behind glass.
    v=[];faces=[]
    for x0,z0,x1,z1 in [(-2,-1,2,0),(-2,1.20,2,2.5),(-2,0.,-.70,1.20),(.70,0.,2,1.20)]:
        p=len(v);v.extend([(x0,0,z0),(x1,0,z0),(x1,0,z1),(x0,0,z1)]);faces.append([p,p+1,p+2,p+3])
    m=bpy.data.meshes.new('surround');m.from_pydata(v,[],faces);m.update();o=bpy.data.objects.new('studio opening',m);bpy.context.collection.objects.link(o)
    a=mat('surround','wall',day,color=(.56,.48,.35))
    n=a.node_tree.nodes.new('ShaderNodeTexNoise');n.inputs['Scale'].default_value=180.;n.inputs['Detail'].default_value=2.
    bump=a.node_tree.nodes.new('ShaderNodeBump');bump.inputs['Strength'].default_value=.26;bump.inputs['Distance'].default_value=.006
    a.node_tree.links.new(n.outputs['Fac'],bump.inputs['Height']);a.node_tree.links.new(bump.outputs['Normal'],a.node_tree.nodes.get('Principled BSDF').inputs['Normal']);m.materials.append(a)
def shot(name,at,loc,zoom=48):
    bpy.ops.object.camera_add(location=loc);cam=bpy.context.object;cam.rotation_euler=(at-loc).to_track_quat('-Z','Y').to_euler();cam.data.lens=zoom;scene.camera=cam
    scene.render.filepath=str(out/(name+'.png'));bpy.ops.render.render(write_still=True);print('STILL',name,flush=True)
for key in ('linen_tasklamp','pantry_sconce','reed_pendant'):
    for day in [True,False]:
        clear(day);create(kit/'harbour_window_inserts_758'/(key+'_near.glb'),day);surround(day)
        aim=Vector((0.,.14,.595));shot(key+('_day' if day else '_night'),aim,aim+Vector((.29,-2.63,.19)),45)
# Same actual real-house geometry/socket, same camera for old/new night.
src=kit/'harbour_village_windows'
spec=json.loads((src/'window_contract.json').read_text())
id='stair_slab';rid=0;rec=spec[id]['near']['windows'][rid]
corners=[blend(v) for v in rec['aperture_corners']];n=blend(rec['normal_godot']);lat=(corners[1]-corners[0]).normalized();aim=sum(corners,Vector())/4.-n*.10
for variant,f in [('before',old),('after',src)]:
    clear(False);create(f/(id+'_near.glb'),False,rid,variant=='before');shot('house_'+variant,aim,aim+n*3.25+lat*.29+Vector((0,0,.18)),50)


clear(True);scene.cycles.samples=18
world=scene.world.node_tree.nodes.get('Background');world.inputs['Color'].default_value=(.65,.72,.80,1);world.inputs['Strength'].default_value=.72
for ii,key in enumerate(('linen_tasklamp','pantry_sconce','reed_pendant')):
    x=(ii-1)*1.76
    oldobs=set(scene.objects)
    create(kit/'harbour_window_inserts_758'/(key+'_near.glb'),True)
    for obj in set(scene.objects)-oldobs:
        obj.location.x+=x
        if obj.name.startswith('glass'):obj.hide_render=True
        if obj.type=='MESH' and obj.name.startswith('joinery'):
            import bmesh
            bm=bmesh.new();bm.from_mesh(obj.data)
            omit=[]
            for face in bm.faces:
                pts=[v.co for v in face.verts]
                # Peel back the roof and camera-facing inner sidewall only.
                if min(v.y for v in pts)>.12 and max(v.y for v in pts)-min(v.y for v in pts)>.55 and (max(abs(v.z-1.2) for v in pts)<.003 or max(abs(v.x-.7) for v in pts)<.003):omit.append(face)
            bmesh.ops.delete(bm,geom=omit,context='FACES');bm.to_mesh(obj.data);bm.free()
bpy.ops.object.light_add(type='AREA',location=(.6,-2.4,2.3))
light=bpy.context.object;light.rotation_euler=(Vector((0,.50,.70))-light.location).to_track_quat('-Z','Y').to_euler();light.data.energy=240;light.data.shape='RECTANGLE';light.data.size=3.;light.data.size_y=1.8;light.data.color=(1.,.93,.84)
scene.render.resolution_x=1300;scene.render.resolution_y=370
aim=Vector((0,.34,.64));shot('construction_cutaway',aim,aim+Vector((.68,-7.35,2.15)),45)

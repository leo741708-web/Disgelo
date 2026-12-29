# Uso: Blender -b --factory-startup -P scena.py -- <uscita> <nome...>   (nomi: 0 1 2 3 icona)
import bpy, sys, math
from mathutils import Vector
out, names = sys.argv[sys.argv.index('--')+1], sys.argv[sys.argv.index('--')+2:]

def mat(n, col, rough=.3, metal=0, trans=0, ior=1.45, emi=None, es=0, coat=0):
    m=bpy.data.materials.new(n); m.use_nodes=True
    b=next(x for x in m.node_tree.nodes if x.type=='BSDF_PRINCIPLED')
    def s(k,v):
        if k in b.inputs: b.inputs[k].default_value=v
    s('Base Color',(*col,1)); s('Roughness',rough); s('Metallic',metal)
    s('Transmission Weight',trans); s('IOR',ior); s('Coat Weight',coat)
    if emi: s('Emission Color',(*emi,1)); s('Emission Strength',es)
    return m,b

def box(n,size,r,loc=(0,0,0),m=None,seg=10,edge=None):
    """Lastra nel piano XZ con angoli r; spessore in Y con smusso edge."""
    w,d,h=size; pts=[]
    for cx,cz,a0 in((w/2-r,h/2-r,0),(-w/2+r,h/2-r,90),(-w/2+r,-h/2+r,180),(w/2-r,-h/2+r,270)):
        for i in range(seg+1):
            a=math.radians(a0+90*i/seg); pts.append((cx+r*math.cos(a),cz+r*math.sin(a)))
    k=len(pts); v=[(x,-d/2,z) for x,z in pts]+[(x,d/2,z) for x,z in pts]
    f=[tuple(range(k)),tuple(reversed(range(k,2*k)))]+[(i,i+k,(i+1)%k+k,(i+1)%k) for i in range(k)]
    me=bpy.data.meshes.new(n); me.from_pydata(v,[],f); me.update()
    o=bpy.data.objects.new(n,me); bpy.context.collection.objects.link(o); o.location=loc
    if edge:
        b=o.modifiers.new('b','BEVEL'); b.width=edge; b.segments=4; b.limit_method='ANGLE'; b.angle_limit=math.radians(50)
    if m: me.materials.append(m)
    return o

def smooth(o):
    for p in o.data.polygons: p.use_smooth=True

def light(n,loc,size,e,col,target=(0,0,0)):
    l=bpy.data.lights.new(n,'AREA'); l.size=size; l.energy=e; l.color=col
    o=bpy.data.objects.new(n,l); bpy.context.collection.objects.link(o); o.location=loc
    o.rotation_euler=(Vector(target)-Vector(loc)).to_track_quat('-Z','Y').to_euler()

def ghiaccio(size,loc,strength,scale,m,seed=0,rad=None):
    """Blocco di ghiaccio. Con rad gli angoli della faccia hanno quel raggio: uno smusso
    uniforme su un cubo sarebbe limitato dallo spessore e lascerebbe la sagoma squadrata."""
    if rad:
        o=box('ghiaccio',size,rad,loc,None,16,min(size[1]*.45,rad*.5))
        bpy.ops.object.select_all(action='DESELECT')
        bpy.context.view_layer.objects.active=o; o.select_set(True)
    else:
        bpy.ops.mesh.primitive_cube_add(size=1,location=loc); o=bpy.context.object
        o.scale=size; bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
        b=o.modifiers.new('b','BEVEL'); b.width=min(size)*.24; b.segments=5
    r=o.modifiers.new('r','REMESH'); r.mode='VOXEL'; r.voxel_size=.035
    t=bpy.data.textures.new('t','CLOUDS'); t.noise_scale=scale; t.noise_depth=2
    e=bpy.data.objects.new('e',None); bpy.context.collection.objects.link(e); e.location=(seed,seed*.7,0)
    d=o.modifiers.new('d','DISPLACE'); d.texture=t; d.strength=strength; d.texture_coords='OBJECT'; d.texture_coords_object=e
    s=o.modifiers.new('s','SMOOTH'); s.iterations=6
    bpy.ops.object.shade_smooth(); o.data.materials.append(m); return o

def scena(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc=bpy.context.scene; sc.render.engine='CYCLES'; sc.cycles.samples=96; sc.cycles.use_denoising=True
    try:
        pr=bpy.context.preferences.addons['cycles'].preferences; pr.compute_device_type='METAL'; pr.get_devices()
        for d in pr.devices: d.use=True
        sc.cycles.device='GPU'
    except Exception as x: print('CPU',x)
    sc.render.film_transparent=True; sc.cycles.film_transparent_glass=True
    sc.cycles.max_bounces=14; sc.cycles.transmission_bounces=12
    sc.view_settings.view_transform='Standard' if name=='icona' else 'AgX'
    if name!='icona': sc.view_settings.look='AgX - Punchy'
    w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True
    bg=next(x for x in w.node_tree.nodes if x.type=='BACKGROUND')
    bg.inputs[0].default_value=(.32,.5,.72,1); bg.inputs[1].default_value=.45
    ice,_=mat('ice',(.80,.93,1),.07,0,1,1.31)
    warm=(1,.42,.16)
    if name=='icona':
        ice,_=mat('ice2',(.86,.96,1),.2,0,1,1.2,coat=.6)
        ghiaccio((3.5,1.3,3.5),(0,0,0),.10,1.3,ice,3,rad=3.5*.225)  # 22,5% del lato: la proporzione degli angoli di macOS
        pm,b=mat('fondo',(.03,.2,.42),.6); nt=pm.node_tree
        tc=nt.nodes.new('ShaderNodeTexCoord'); sx=nt.nodes.new('ShaderNodeSeparateXYZ'); cr=nt.nodes.new('ShaderNodeValToRGB')
        nt.links.new(tc.outputs['Generated'],sx.inputs[0]); nt.links.new(sx.outputs[2],cr.inputs[0])
        cr.color_ramp.elements[0].color=(.05,.42,.72,1); cr.color_ramp.elements[1].color=(.012,.07,.22,1)
        nt.links.new(cr.outputs[0],b.inputs['Emission Color']); b.inputs['Emission Strength'].default_value=.8
        box('fondo',(3.3,.1,3.3),.75,(0,.5,0),pm)
        g,_=mat('g',(1,.3,.05),.4,emi=(1,.36,.07),es=1.5)
        bpy.ops.mesh.primitive_torus_add(major_radius=.98,minor_radius=.10,major_segments=96,rotation=(math.pi/2,0,0),location=(0,-.1,0)); bpy.context.object.data.materials.append(g); smooth(bpy.context.object)
        # quadratino del tasto Home
        c=bpy.data.curves.new('q','CURVE'); c.dimensions='3D'; c.bevel_depth=.075
        sp=c.splines.new('POLY'); pts=[]
        for cx,cz,a0 in((.2,.2,0),(-.2,.2,90),(-.2,-.2,180),(.2,-.2,270)):
            for i in range(9):
                a=math.radians(a0+90*i/8); pts.append((cx+.16*math.cos(a),0,cz+.16*math.sin(a),1))
        sp.points.add(len(pts)-1)
        for p,q in zip(sp.points,pts): p.co=q
        sp.use_cyclic_u=True; o=bpy.data.objects.new('q',c); bpy.context.collection.objects.link(o); o.location=(0,-.1,0); c.materials.append(g)
        cam=(0,-9.25,.5); tgt=(0,0,0); res=(1024,1024); lens=74  # distanza scelta perche' la sagoma occupi 824 px su 1024, come le icone di macOS
    else:
        st=int(name)
        H=5.6; W=H*58.6/123.8; T=H*7.6/123.8
        root=bpy.data.objects.new('phone',None); bpy.context.collection.objects.link(root)
        al,_=mat('al',(.16,.165,.18),.28,1); gl,_=mat('gl',(.006,.006,.008),.08,coat=1); 
        P=[box('body',(W,T,H),.40,m=al,edge=.05), box('glass',(W-.10,.02,H-.10),.36,(0,-T/2-.005,0),gl)]
        sw=W*51.7/58.6*.995; sh=sw*1136/640
        sm,b=mat('scr',(.01,.01,.012),.1)
        if st:
            nt=sm.node_tree; tc=nt.nodes.new('ShaderNodeTexCoord'); sx=nt.nodes.new('ShaderNodeSeparateXYZ'); cr=nt.nodes.new('ShaderNodeValToRGB')
            nt.links.new(tc.outputs['Generated'],sx.inputs[0]); nt.links.new(sx.outputs[2],cr.inputs[0])
            e=cr.color_ramp.elements; e[0].color=(1,.23,.10,1); e[1].color=(.08,.35,.95,1)
            m1=e.new(.38); m1.color=(1,.42,.38,1); m2=e.new(.68); m2.color=(.42,.36,.95,1)
            nt.links.new(cr.outputs[0],b.inputs['Emission Color']); b.inputs['Emission Strength'].default_value=(0,.22,.45,.75)[st]
        P.append(box('screen',(sw,.012,sh),.02,(0,-T/2-.018,0),sm))
        rg,_=mat('rg',(.5,.5,.53),.25,1)
        bpy.ops.mesh.primitive_torus_add(major_radius=.235,minor_radius=.016,major_segments=64,rotation=(math.pi/2,0,0),location=(0,-T/2-.018,-H/2+.40)); P.append(bpy.context.object); bpy.context.object.data.materials.append(rg)
        P.append(box('ear',(.42,.012,.055),.027,(0,-T/2-.018,H/2-.34),rg))
        for o in P: o.parent=root
        root.rotation_euler=(math.radians(-4),math.radians(5),math.radians(-20))
        if st==0: ghiaccio((3.7,1.75,6.5),(0,0,0),.22,1.1,ice,2)
        if st==1: ghiaccio((3.6,1.75,3.7),(0,0,-1.45),.34,.9,ice,5)
        if st==2: ghiaccio((3.3,1.7,1.35),(0,0,-2.75),.40,.75,ice,8)
        if st in(1,2):
            import random; random.seed(st)
            for i in range(9):
                bpy.ops.mesh.primitive_uv_sphere_add(radius=random.uniform(.035,.08),location=(random.uniform(-1.05,1.05),-.42,random.uniform(-.3 if st==1 else -1.7,2.2))); o=bpy.context.object; o.scale=(1,.6,1.35); smooth(o); o.data.materials.append(ice)
        cam=(0,-15,1.0); tgt=(0,0,-.05); res=(640,900); lens=70
    k=.28 if name=='icona' else 1
    light('key',(-5,-6,6),4,520*k,(.86,.94,1)); light('rim',(5,4,4),3,620,(.55,.78,1)); light('warm',(4,-5,-4),3,170*k,(1,.6,.38))
    light('back',(-3,5,-1),4,260,(.7,.88,1))
    c=bpy.data.cameras.new('c'); c.lens=lens; o=bpy.data.objects.new('c',c); bpy.context.collection.objects.link(o)
    o.location=cam; o.rotation_euler=(Vector(tgt)-Vector(cam)).to_track_quat('-Z','Y').to_euler(); sc.camera=o
    sc.render.resolution_x,sc.render.resolution_y=res; sc.render.image_settings.color_mode='RGBA'
    sc.render.filepath=f'{out}/{name}.png'; bpy.ops.render.render(write_still=True)
for n in names: scena(n)

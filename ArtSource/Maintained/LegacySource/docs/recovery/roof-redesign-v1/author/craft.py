"""Blender mesh construction in plan X/south/elevation coordinates; named workshop parts stay editable."""
from collections import defaultdict
from math import cos, sin, pi
import random

import bpy
from mathutils import Vector

MAT = 'scheme1-v3/shared/Materials/TimberAndStone.xml'
rng = random.Random(14791)

def B(point):
    x,s,z = point
    return Vector((x,-s,z))

ROLES=('support/posts','roof-frame','roof-cover','ridge','trim')
DEFAULTS={
 'Roof':['roof-cover','roof-frame','trim',None,None,'support/posts','roof-frame'],
 'RoofDormerCap':['roof-cover']*4,'RoofCuringRack':['roof-cover']*5,
 'RoofHayHall':['roof-frame','roof-cover','roof-cover'],'RoofLoadingDormer':['roof-cover']*4,
 'RoofMillCap':['support/posts','roof-cover','ridge'],'RoofPorch':['roof-cover']*6,
 'RoofMealStore':['roof-cover']*5,'RoofMain':['roof-cover','ridge','roof-frame'],
 'RoofFrontGable':['support/posts']*4,'RoofDormer':['support/posts']*5}
class Part:
    def __init__(self, node, label, role=None):
        self.node = node
        self.label = label
        self.vertices = []
        self.faces = []
        self.face_roles = []
        self.role = role or DEFAULTS[node][int(label[:2])-1]
        self.swatches = []
    def solid(self, points, faces, sw):
        points = [Vector(p) for p in points]
        center = sum(points, Vector()) / len(points)
        offset = len(self.vertices)
        self.vertices.extend(B(p) for p in points)
        for face in faces:
            face = list(face)
            p = [B(points[i]) for i in face]
            if (p[1]-p[0]).cross(p[2]-p[0]).dot(sum(p,Vector())/len(p)-B(center)) < 0:
                face.reverse()
            self.faces.append(tuple(offset+i for i in face))
            self.swatches.append(sw)
            self.face_roles.append(ROLES.index(self.role))
    def panel(self, corners, depth, sw):
        """Closed physically thick facing, thickness vertical down unless a vector is passed."""
        down = Vector((0,0,-depth)) if isinstance(depth,(int,float)) else Vector(depth)
        n = len(corners)
        pts = list(map(Vector,corners))
        self.solid(pts+[p+down for p in pts], [tuple(range(n)),tuple(range(n,2*n))]+
                   [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)],sw)
    def box(self,x0,x1,s0,s1,z0,z1,sw):
        self.panel([(x0,s0,z1),(x1,s0,z1),(x1,s1,z1),(x0,s1,z1)],z1-z0,sw)
    def beam(self,a,b,width,depth,sw,rounds=4):
        a,b = Vector(a),Vector(b)
        d=(b-a).normalized()
        ref=Vector((0,0,1)) if abs(d.z)<.92 else Vector((0,1,0))
        u=d.cross(ref).normalized(); v=d.cross(u).normalized()
        if rounds==4:
            ring=[u*width*i/2+v*depth*j/2 for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]]
        else:
            ring=[u*cos(2*pi*i/rounds)*width/2+v*sin(2*pi*i/rounds)*depth/2 for i in range(rounds)]
        n=len(ring)
        self.solid([p+k for p in (a,b) for k in ring],
                   [tuple(range(n)),tuple(range(n,2*n))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)],sw)
    def object(self, col, material):
        mesh=bpy.data.meshes.new(self.label)
        mesh.from_pydata(self.vertices,[],self.faces)
        mesh.materials.append(material)
        mesh.update()
        field=mesh.attributes.new('Construction role','INT','FACE')
        field.data.foreach_set('value',self.face_roles)
        uv=mesh.uv_layers.new(name='Source eight by eight atlas')
        # Per-board, brick and reed UVs stay entirely inside their assigned original swatch.
        for poly,sw in zip(mesh.polygons,self.swatches):
            ids=list(poly.loop_indices)
            p=[mesh.vertices[mesh.loops[i].vertex_index].co for i in ids]
            u=(p[1]-p[0]).normalized()
            v=poly.normal.cross(u)
            x=[q.dot(u) for q in p];y=[q.dot(v) for q in p]
            dx=max(max(x)-min(x),1e-6);dy=max(max(y)-min(y),1e-6)
            for li,xx,yy in zip(ids,x,y):
                uv.data[li].uv=((sw%8+.035+.93*(xx-min(x))/dx)/8,
                               1-(sw//8+.035+.93*(yy-min(y))/dy)/8)
        obj=bpy.data.objects.new(self.label,mesh)
        col.objects.link(obj)
        obj['replacement_node']=self.node
        return obj

def lerp(a,b,t):
    return Vector(a).lerp(Vector(b),t)

def masonry_arch():
    parts=[]
    def part(node,label):
        p=Part(node,label);parts.append(p);return p
    vault=part('Roof','01 • limewashed masonry vault')
    bricks=part('Roof','02 • brick arch rings and voussoirs')
    bands=part('Roof','03 • warm lime coping and parapets')
    hood=part('RoofDormerCap','04 • bread loft vent hood')
    rack=part('RoofCuringRack','05 • drying rack canopy')
    xmid=1.31; span=3.36; eave=3.27; rise=1.7
    def section(t,s,extra=0):
        return (xmid-span*cos(t),s,eave+rise*sin(t)+extra)
    masonry=part('Roof','06 • bearing piers and stepped springers')
    head=part('Roof','07 • dressed arch stones at the open gable')
    ns=24
    # A small open roof well lets the original south-facing loft light actually see daylight.
    for i in range(ns):
        a,b=pi*i/ns,pi*(i+1)/ns
        strips=[(-.91,.88),(.88,2.94),(2.94,3.51),(3.51,4.44)]
        for s0,s1 in strips:
            m=section((a+b)/2,0)[0]
            if 2.12<m<3.55 and .87<s0<3.5:continue
            vault.panel([section(a,s0),section(b,s0),section(b,s1),section(a,s1)],.19,9)
    # Seat the jambs and original forward timber loading frame in lime-rendered spandrels.
    for s in (-.76,4.205):
        xcuts=sorted(set([section(pi*i/ns,s)[0] for i in range(ns+1)]+[.40,2.23]))
        def crown(x):
            return eave+rise*max(0.,1-((x-xmid)/span)**2)**.5
        for xa,xb in zip(xcuts,xcuts[1:]):
            if s>0 and .4<=(xa+xb)*.5<=2.23:continue
            vault.panel([(xa,s,crown(xa)),(xb,s,crown(xb)),(xb,s,3.15),(xa,s,3.15)],(0,-.16,0),8)
    # Structural arch bays and restrained coping at the back. The front stones expose their wedge faces.
    for s,wide in [(-.85,.16),(1.13,.14),(3.10,.14)]:
        for i in range(17):
            a=pi*(i+.014)/17;b=pi*(i+.986)/17
            if s>0 and 2.10<section((a+b)/2,s)[0]<3.58:continue
            bricks.panel([section(a,s-wide,.048),section(b,s-wide,.048),section(b,s+wide,.048),section(a,s+wide,.048)],.11,
                         rng.choice([43,45,44,43]))
    def voussoir(t,s,inner):
        r=.275 if inner else -.075
        return (xmid-(span-r)*cos(t),s,eave+(rise-r)*sin(t)+(.055 if not inner else .008))
    for i in range(19):
        a=pi*(i+.015)/19;b=pi*(i+.985)/19
        pts=[voussoir(t,4.49,i2) for t,i2 in [(a,False),(b,False),(b,True),(a,True)]]
        head.panel(pts,(0,-.24,0),rng.choices([43,45,10,54],[4,4,1,2])[0])
    for x,side in ((-1.77,-1),(4.37,1)):
        edge=x+.22*side
        bands.box(edge-.11,edge+.11,-.92,4.48,3.055,3.28,43)
        for s0 in (-.55,4.27):
            for j in range(5):
                z=.14+j*.58
                xoutside=x+side*(.12+(.12 if j==0 else 0))
                xinside=x-side*.26
                masonry.box(min(xoutside,xinside),max(xoutside,xinside),s0-.165,s0+.165,z,z+.573,[45,43,45,10,45][j])
            for j in range(3):
                z=2.99+j*.095
                a=x+side*(.13+j*.09);b=x-side*.21
                masonry.box(min(a,b),max(a,b),s0-.18-j*.02,s0+.18+j*.02,z,z+.096,43 if j%2 else 54)
    # A few shallow patches of exposed voussoirs at the weathered eave interrupt the broad lime coat.
    for i,s0,w in [(2,-.38,.68),(3,-.18,.43),(1,.38,.70),(20,2.05,.76),(21,1.72,.57),(22,2.37,.77),(4,3.55,.52)]:
        a=pi*(i+.05)/ns;b=pi*(i+.94)/ns
        head.panel([section(a,s0,.018),section(b,s0+.03,.018),section(b,s0+w,.018),section(a,s0+w-.02,.018)],.030,45)
    # Lead-lined apron abuts the dormer sill and meets the cut lime vault on three edges.
    def wellheight(x):return crown(x)
    xl=section(pi*14/ns,0)[0];xr=section(pi*18/ns,0)[0]
    for xa,xb in zip([xl,2.49,2.87,3.23],[2.49,2.87,3.23,xr]):
        bands.panel([(xa,2.79,4.31),(xb,2.79,4.31),(xb,3.51,wellheight(xb)+.025),(xa,3.51,wellheight(xa)+.025)],.055,42)
    # Actual tapered side cheeks nest between the recovered dormer walls and the cut vault.
    for xx,wall in ((xl,2.19),(xr,3.51)):
        bands.panel([(xx,.88,wellheight(xx)+.022),(xx,3.52,wellheight(xx)+.022),
                     (wall,2.79,4.31),(wall,.88,4.34)],.045,42)
    bands.panel([(xl,.87,wellheight(xl)+.015),(xr,.87,wellheight(xr)+.015),
                 (3.50,1.04,4.34),(2.19,1.04,4.34)],.055,42)
    # A timber and stone lintel collars the existing hoist head, clear of the actual loading opening.
    bands.beam((.36,4.24,4.85),(2.27,4.24,4.85),.19,.22,3)
    bands.panel([(.27,4.05,5.18),(2.35,4.05,5.18),(2.35,4.60,5.06),(.27,4.60,5.06)],.105,43)
    # Front glazed gable on the existing dormer faces south; keep it visible above the lower vault.
    hood.panel([(2.07,.94,5.31),(3.62,.94,5.31),(3.62,2.96,5.16),(2.07,2.96,5.16)],.14,44)
    for x in (2.12,2.48,2.83,3.18,3.55):
        hood.beam((x,.94,5.35),(x,2.95,5.20),.09,.10,17,6)
    # The bakehouse already has an oven flue. Rebuild only its removable raised pot.
    bricks.role="trim"
    for j in range(5):
        z=4.96+j*.15
        for i in range(12):
            a=2*pi*(i+(j%2)*.5)/12;b=a+2*pi*.98/12
            def q(t,r,h):return (5.275+r*cos(t),2.18+r*sin(t),h)
            rr=.345-(j/5)*.048
            bricks.panel([q(a,rr,z+.14),q(b,rr,z+.14),q(b,rr-.105,z+.14),q(a,rr-.105,z+.14)],.14,rng.choice([16,18,44]))
    # Slatted drying overhang over the existing front rack location.
    rack.role="roof-frame"
    for x in (2.94,4.47):
        rack.beam((x,3.96,2.27),(x,4.77,2.58),.095,.10,3)
        rack.beam((x,3.91,2.74),(x,4.80,2.61),.10,.11,0)
    rack.role="roof-cover"
    for i in range(9):
        x=2.85+i*.191
        rack.panel([(x,3.84,2.78),(x+.176,3.84,2.78),(x+.176,4.82,2.64),(x,4.82,2.64)],.055,0 if i%3 else 1)
    return parts

def stable():
    frame=Part('RoofHayHall','01 • open-aisle oak wall plates')
    thatch=Part('RoofHayHall','02 • combed reed stalls')
    lash=Part('RoofHayHall','03 • split hazel fastening spars')
    hoist=Part('RoofLoadingDormer','04 • boarded hay hoist canopy')
    # Two disconnected one-way sheds. Broad east pen roof and west forage shelter drain outwards.
    for side,(outer,inner) in enumerate([(-7.36,-4.72),(1.95,-1.97)]):
        s0,s1=-3.72,4.26
        zo,zi=3.92,5.17
        def q(t,s,h=0):return (outer+(inner-outer)*t,s,zo+(zi-zo)*t+h)
        frame.role="roof-frame"
        frame.beam(q(0,s0,-.11),q(0,s1,-.11),.15,.22,3)
        frame.beam(q(1,s0,-.12),q(1,s1,-.12),.17,.23,0)
        for j,s in enumerate([-3.35,-1.30,.63,2.52,3.88]):
            frame.role="roof-frame"
            frame.beam(q(0,s,-.09),q(1,s,-.09),.15,.20,0)
            frame.role="support/posts"
            frame.beam(q(.98,s,-.10),q(.98,s,3.91-zi),.155,.18,3)
            frame.beam(q(.96,s,4.48-zi),q(.75,s,-.12),.11,.14,1)
        # Individual reed bundles with irregular ends, overlapping courses and split edges.
        for row in range(4):
            t0=row/4-.018;t1=min(1.025,(row+1)/4+.045)
            count=25
            for j in range(count):
                s=s0+j*(s1-s0)/count; w=(s1-s0)/count
                a=t0+rng.uniform(-.027,.017); b=t0+rng.uniform(-.027,.017)
                # The center of each combed bundle catches a thin daylight highlight.
                h=.10+row*.015
                ends=[q(a,s,h),q((a+b)/2-.01,s+w*.49,h+.018),q(b,s+w,h),q(t1,s+w,h+.072),q(t1,s+w*.49,h+.084),q(t1,s,h+.072)]
                thatch.panel(ends,.135,rng.choices([19,21,38,43],[3,5,3,1])[0])
                lash.role="roof-cover"
                for k in range(3):
                    sc=s+w*(.15+k*.31)+rng.uniform(-.015,.015)
                    lash.beam(q(a-.006,sc,h+.006),q(t1,sc+.018,h+.081),.016,.023,rng.choice([21,38,19]),5)
        lash.role="trim"
        for t in (.28,.80,1.01):
            lash.beam(q(t,s0,.19),q(t,s1,.19),.05,.058,0,7)
    # Short hood only over the front hoist and loading loft, leaving the actual aisle open behind.
    for j in range(14):
        x=-4.77+j*.24
        hoist.panel([(x,2.82,5.78),(x+.235,2.82,5.78),(x+.235,4.86,5.54),(x,4.86,5.54)],.09,[0,1,0,5][j%4])
        if j%2==0:hoist.beam((x,2.82,5.81),(x,4.86,5.57),.044,.046,3)
    hoist.role="roof-frame"
    for x in (-4.64,-1.57):
        hoist.beam((x,2.95,5.68),(x,4.73,5.47),.11,.13,0)
        hoist.beam((x,3.79,4.98),(x,4.62,5.48),.10,.11,1)
    return [frame,thatch,lash,hoist]

def mill():
    drum=Part('RoofMillCap','01 • octagonal curb and windshaft cheeks')
    boards=Part('RoofMillCap','02 • lapped oak cap staves')
    hoops=Part('RoofMillCap','03 • smith-made cap hoops and crown')
    porch=Part('RoofPorch','04 • mill entry shed')
    store=Part('RoofMealStore','05 • meal store plank roof')
    cx,cs=-3.75,1.215
    # Shallow reversed curve: outward eave, full lower cheeks, concave upper crown, small finial.
    # Align an actual open square bearing port on the outward-facing forward facet.
    rings=[(7.79,2.22),(8.03,2.32),(8.34,2.26),(8.68,2.06),(8.95,1.72),(9.15,1.29),(9.34,.78),(9.59,.36),(9.86,.14)]
    segments=8
    tone = [[rng.choices([3,5,0],[4,7,1])[0] for _ in range(6)] for _ in range(segments)]
    def q(i,t,h,r):
        a=2*pi*(i-.5)/segments; b=2*pi*(i+.5)/segments
        return lerp((cx+r*sin(a),cs+r*cos(a),h),(cx+r*sin(b),cs+r*cos(b),h),t)
    for row,((h0,r0),(h1,r1)) in enumerate(zip(rings,rings[1:])):
        for i in range(segments):
            for j in range(6):
                # The retained shaft passes through the front around Y=8.02.
                if i==0 and row<2 and j in (1,2,3,4):continue
                a=j/6+.002;b=(j+1)/6-.002
                boards.panel([q(i,a,h0,r0+.035),q(i,b,h0,r0+.035),
                              q(i,b,h1+.009,r1+.022),q(i,a,h1+.009,r1+.022)],(0,0,-.072),
                             tone[i][j])
                if j in (1,3,5):
                    boards.beam(q(i,a,h0+.018,r0+.042),q(i,a,h1,r1+.03),.023,.022,5)
            if row in (0,2,5):
                if i!=0 or row>0:
                    hoops.beam(q(i,0,h0+.045,r0+.04),q(i,1,h0+.045,r0+.04),.066,.072,31)
    for i in range(segments):
        if i:drum.beam(q(i,0,7.88,2.16),q(i,1,7.88,2.16),.15,.2,3)
        # Raised ribs on polygon corners follow the shipwright's cap.
        boards.role="roof-frame"
        for (h0,r0),(h1,r1) in zip(rings[1:],rings[2:]):
            boards.beam(q(i,0,h0,r0+.04),q(i,0,h1,r1+.04),.065,.065,0)
    for x in (-4.38,-3.12):
        drum.box(x-.085,x+.085,3.15,3.39,7.77,8.48,3)
    drum.box(-4.46,-3.04,3.15,3.40,8.40,8.57,0)
    hoops.beam((cx,cs,9.75),(cx,cs,10.24),.28,.28,31,8)
    hoops.beam((cx,cs,10.18),(cx,cs,10.48),.075,.075,29,8)
    # Wind vane on cap only, physically separate from the moving windshaft and original Rotor.
    hoops.panel([(cx,cs,10.42),(cx-.65,cs,10.56),(cx-.49,cs,10.39),(cx-.65,cs,10.25),(cx,cs,10.36)],(0,.035,0),28)
    def plank_roof(part,x0,x1,s0,s1,hi,lo,n):
        for j in range(n):
            x=x0+(x1-x0)*j/n;w=(x1-x0)/n
            part.panel([(x,s0,hi),(x+w-.008,s0,hi),(x+w-.008,s1,lo),(x,s1,lo)],.105,rng.choice([0,5,3,52]))
            if j%2==0:part.beam((x+.015,s0,hi+.025),(x+.015,s1,lo+.025),.052,.052,0)
        part.role="roof-frame"
        for s,z in [(s0,hi),(s1,lo)]:
            part.beam((x0,s,z-.10),(x1,s,z-.10),.12,.16,3)
    plank_roof(porch,-5.10,-2.4,3.38,4.91,3.30,2.66,12)
    for x in (-4.86,-2.64):
        porch.beam((x,3.87,2.38),(x,4.71,2.68),.10,.105,0)
    plank_roof(store,-8.26,-5.82,-.27,2.80,2.76,1.94,12)
    store.role="support/posts"
    for x in (-8.07,-6.01):
        for s,z in [(-.09,2.60),(2.62,1.94)]:
            store.beam((x,s,1.83),(x,s,z),.12,.14,3)
    return [drum,boards,hoops,porch,store]

def slate_shed(part,x0,x1,s0,s1,high,low,rows,count):
    """Dressed slate courses on an outward-sloping porch, with projecting butt edges."""
    def z(t):return high+(low-high)*t
    def y(t):return s0+(s1-s0)*t
    for row in range(rows):
        upper=max(0,row/rows-.035);lower=(row+1)/rows
        cuts=[0]+[(j-(.5 if row%2 else 0))/count for j in range(1,count)]+[1]
        for lo,hi in zip(cuts,cuts[1:]):
            a=x0+(x1-x0)*lo+.003;b=x0+(x1-x0)*hi-.003
            c=min(.035,(b-a)*.06)
            part.panel([(a,y(upper),z(upper)+.025),(b,y(upper),z(upper)+.025),
                        (b,y(lower)-.022,z(lower)+.065),(b-c,y(lower),z(lower)+.065),
                        (a+c,y(lower),z(lower)+.065),(a,y(lower)-.022,z(lower)+.065)],
                       .055,rng.choices([13,14,15],[3,1,6])[0])

def inn():
    sheets=Part('RoofMain','01 • blue-slate four-sided long hall')
    ridge=Part('RoofMain','02 • lead ridge and bedded hip caps')
    timber=Part('RoofMain','03 • hall wall plates and eave sprockets')
    front=Part('RoofFrontGable','04 • west guestroom window gallery')
    east=Part('RoofDormer','05 • east guestroom window gallery')
    veranda=Part('RoofPorch','06 • continuous open veranda')
    # Broad four-sided roof; slopes continue on both ends. A short monitor follows the ridge only.
    eaves=[(-10.94,-1.75,4.37),(-1.60,-1.75,4.37),(-1.60,2.16,4.37),(-10.94,2.16,4.37)]
    crown=[(-9.67,-.07,5.79),(-2.87,-.07,5.79),(-2.87,.48,5.79),(-9.67,.48,5.79)]
    for i in range(4):
        j=(i+1)%4
        e0,e1,c1,c0=[Vector(v) for v in (eaves[i],eaves[j],crown[j],crown[i])]
        sheets.panel([e0,e1,c1,c0],.105,13)
        for row in range(8):
            t0=max(0,row/8-.020);t1=(row+1)/8
            a,b,c,d=lerp(e0,c0,t0),lerp(e1,c1,t0),lerp(e1,c1,t1),lerp(e0,c0,t1)
            count=max(3,round((b-a).length/.37))
            # A clipped lower corner breaks the eave into dressed, subtly varied slate ends.
            cuts=[0]+[(v-(.5 if row%2 else 0))/count for v in range(1,count)]+[1]
            for lo,hi in zip(cuts,cuts[1:]):
                p0,p1,p2,p3=lerp(a,b,lo),lerp(a,b,hi),lerp(d,c,hi),lerp(d,c,lo)
                up=Vector((0,0,.082)); feather=Vector((0,0,.028))
                sheets.panel([lerp(p0,p3,.12)+up,lerp(p0,p1,.055)+up,lerp(p1,p0,.055)+up,
                              lerp(p1,p2,.12)+up,p2+feather,p3+feather],.059,rng.choices([13,14,15],[3,1,6])[0])
        ridge.beam(e0+Vector((0,0,.055)),c0+Vector((0,0,.055)),.13,.14,30,7)
        timber.beam(e0-Vector((0,0,.11)),e1-Vector((0,0,.11)),.14,.18,3)
    # Louvre on the long ridge. Dark through-gaps below the little upper hip throw a shadow band.
    for s in (-.075,.485):
        for j in range(21):
            x=-9.61+j*.325
            timber.box(x,x+.055,s-.038,s+.038,5.75,6.09,3)
        for h in (5.84,5.98):
            timber.box(-9.65,-2.89,s-.05,s+.05,h,h+.05,0)
    cap=[(-9.80,-.21,6.07),(-2.74,-.21,6.07),(-2.74,.62,6.07),(-9.80,.62,6.07)]
    tips=[(-9.42,.205,6.36),(-3.12,.205,6.36)]
    for face in ((cap[0],cap[1],tips[1],tips[0]),(cap[1],cap[2],tips[1]),(cap[2],cap[3],tips[0],tips[1]),(cap[3],cap[0],tips[0])):
        ridge.panel(face,.09,15)
    ridge.beam(*tips,.12,.115,30,6)
    # Grounded alcoves with an actual glazed aperture. Original shutters, glass and hardware are reused.
    for p,cx,s,lo,hi,half,glasshalf in [(front,-8.55,2.65,4.37,5.13,1.09,.43),(east,-3.72,2.42,4.79,5.38,.79,.27)]:
        x0,x1=cx-half,cx+half
        floor=4.24
        for xx in (x0+.055,x1-.055):
            p.box(xx-.065,xx+.065,1.85,s+.03,floor-.02,floor+.13,3)
            p.box(xx-.055,xx+.055,s-.115,s+.012,floor,hi+.18,3)
            p.beam((xx,1.90,3.92),(xx,s-.06,4.27),.10,.13,0)
        for a,b in [(x0+.11,cx-glasshalf-.025),(cx+glasshalf+.025,x1-.11)]:
            if b>a:p.box(a,b,s-.14,s-.04,floor+.11,hi+.09,8)
        if lo>.001+floor:p.box(cx-glasshalf-.03,cx+glasshalf+.03,s-.14,s-.04,floor,lo,8)
        p.box(x0,x1,s-.15,s+.025,hi,hi+.13,0)
        for xx in (x0,x1):
            p.panel([(xx,1.05,floor+.05),(xx,s-.05,floor+.05),(xx,s-.05,hi+.12),(xx,1.05,hi+.38)],(.075,0,0),8)
        p.role="roof-cover"
        slate_shed(p,x0-.12,x1+.12,1.01,s+.15,hi+.49,hi+.22,4,6)
        p.role="trim"
        p.beam((x0-.12,s+.14,hi+.17),(x1+.12,s+.14,hi+.17),.105,.11,3)
    # The continuous three-course weather roof shelters both entrances and the six outward seats.
    slate_shed(veranda,-10.85,-1.69,1.78,3.11,3.29,2.78,4,21)
    veranda.role="roof-frame"
    veranda.beam((-10.86,3.06,2.66),(-1.67,3.06,2.66),.14,.16,0)
    for x in (-10.60,-8.44,-6.33,-4.22,-1.91):
        veranda.beam((x,2.72,2.45),(x,3.03,2.70),.095,.12,0)
    return [sheets,ridge,timber,front,east,veranda]

def vault_centering():
    form=Part('VaultCentering','08 • temporary timber centering','roof-frame')
    for s in (-.40,1.76,3.79):
        def rib(t):
            return (1.31-3.12*cos(t),s,3.15+1.58*sin(t))
        form.beam(rib(0),rib(pi),.12,.17,0)
        for j in range(12):
            form.beam(rib(pi*j/12),rib(pi*(j+1)/12),.155,.15,0)
        for t in (pi/4,pi/2,3*pi/4):
            x,_,z=rib(t)
            form.beam((x,s,3.17),(x,s,z-.035),.105,.11,5)
        for x in (-1.71,4.33):
            form.box(x-.12,x+.12,s-.16,s+.16,3.02,3.16,3)
    for t in (pi/6,pi/3,pi/2,2*pi/3,5*pi/6):
        x,_,z=rib(t)
        form.beam((x,-.65,z+.018),(x,4.0,z+.018),.058,.058,1)
    return form

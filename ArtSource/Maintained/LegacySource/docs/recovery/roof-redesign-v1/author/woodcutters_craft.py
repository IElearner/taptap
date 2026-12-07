"""Notched oak purlins carry two offset roofs. Full-length bark flitches show their waney edges."""
from math import cos,sin,pi
import random
from mathutils import Vector
from craft import Part,lerp
rng=random.Random(191003)
def make():
    framing=Part('Roof','01 • hewn plates, notched purlins and log ends','roof-frame')
    walls=Part('Roof','02 • stacked-log loft and open clerestory','support/posts')
    covering=Part('Roof','03 • waney-edge bark flitches','roof-cover')
    details=Part('Roof','04 • flue flashing, pinned cap and peg ends','trim')
    yard=Part('RoofPorch','05 • wood-yard lean-to frame','roof-frame')
    porch=Part('RoofPorch','06 • split-slab loading awnings','roof-cover')
    def ring(start,end,width,height,wood,part,ends=True):
        """Light sapwood on the cut face, bark around a slightly irregular nonagonal section."""
        a,b=Vector(start),Vector(end);d=(b-a).normalized()
        ref=Vector((0,0,1)) if abs(d.z)<.92 else Vector((0,1,0))
        u=d.cross(ref).normalized();v=d.cross(u).normalized()
        offset=rng.uniform(0,1.2);n=9
        profile=[(u*cos(offset+2*pi*i/n)*width/2+v*sin(offset+2*pi*i/n)*height/2)*rng.uniform(.94,1.04) for i in range(n)]
        part.solid([p+k for p in (a,b) for k in profile],
                   [tuple(range(n)),tuple(range(n,2*n))]+[(i,(i+1)%n,(i+1)%n+n,i+n)for i in range(n)],wood)
        if not ends:return
        for side,cap in [(-1,a),(1,b)]:
            p=cap+d*.013*side;vec=d*.022*side
            part.panel([p+k*.91 for k in profile],-vec,1)
            part.panel([p+vec+k*.56 for k in profile],-vec,0)
            # One radial drying check on a single face is visible at settlement zoom.
            part.beam(p+vec*1.05+profile[5]*.19,p+vec*1.05+profile[5]*.8,.018,.014,4)
    def sx(xa,xb,za,zb):
        return lambda x:za+(zb-za)*(x-xa)/(xb-xa)
    high=sx(-2.3,.81,4.59,5.14)
    low=sx(.49,2.3,3.99,3.44)
    # Independent wall plates seat on the shipping timber frame at Y=3.21.
    for x,h in [(-1.96,high(-1.96)),(.52,high(.52)),(1.96,low(1.96))]:
        for s in [-.44,2.47]:
            framing.role='support/posts'
            ring((x,s,3.15),(x,s,h-.11),.21,.22,3,framing,False)
        framing.role='roof-frame'
        ring((x,-.79,h-.13),(x,2.89,h-.13),.30,.28,3,framing)
    for s in (-.62,.49,1.58,2.66):
        for xa,xb,z in [(-2.23,.76,high),(.51,2.24,low)]:
            ring((xa,s,z(xa)-.075),(xb,s,z(xb)-.075),.13,.18,5,framing,False)
    # Horizontal hewn log facing is interrupted at the original glazed opening.
    for s in (-.67,2.60):
        for xa,xb,roof in [(-1.99,.49,high),(.49,2.0,low)]:
            for j in range(13):
                h=3.17+j*.179
                limit=min(roof(xa),roof(xb))
                if h>max(roof(xa),roof(xb))-.15:break
                intervals=[(xa,xb)]
                if s>0 and 3.34<h+.12 and h<4.18:
                    intervals=[(xa,min(xb,-.35)),(max(xa,.35),xb)]
                for left,right in intervals:
                    if right<=left:continue
                    if h>limit-.17:
                        cut=xa+(xb-xa)*(h+.15-roof(xa))/(roof(xb)-roof(xa))
                        if roof(xb)>roof(xa):left=max(left,cut)
                        else:right=min(right,cut)
                    if right-left>.12:
                        ring((left,s,h),(right,s,h),.169,.193,[5,3,52,5][j%4],walls,False)
    # End wall behind the deep western eave.
    for x,z in [(-1.99,high(-1.99)),(1.99,low(1.99))]:
        for j in range(max(1,round((z-3.17)/.18))):
            h=3.18+.177*j
            ring((x,-.51,h),(x,2.62+(j%2)*.055,h),.171,.19,[3,5,52][j%3],walls)
    # Shallow window box ties the saved glazing and iron hinges to the front wall.
    for x in (-.345,.345):
        walls.box(x-.044,x+.044,2.57,2.746,3.34,4.185,0)
    for h in (3.33,4.15):walls.box(-.405,.405,2.57,2.748,h,h+.07,0)
    # The stepped fascia admits air above the lower roof; four openings are separated by thick frames.
    for s in (-.48,.44,1.35,2.48):
        ring((.55,s,3.96),(.55,s,4.99),.13,.14,3,walls,False)
    for h in (4.085,4.285,4.49,4.69,4.89):
        walls.box(.506,.578,-.49,2.51,h,h+.076,5)
    def flitch(part,point,lo,hi,width=.28,swatches=(40,41,42,52),gap=None):
        """Long slabs drain parallel to their grain. Outer bark breaks and exposed sapwood read at the eave."""
        n=max(1,round((hi-lo)/width)); step=(hi-lo)/n
        for j in range(n):
            a=lo+j*step;b=a+step
            portions=[(0,1)]
            if gap:
                # Split slabs only where they meet the existing stone chimney.
                start,end,gy0,gy1=gap
                if a<gy1 and b>gy0:portions=[(0,start),(end,1)]
            bark=rng.choice(swatches)
            for t0,t1 in portions:
                if t1<=t0:continue
                ends=rng.uniform(-.011,.012) if t1==1 else 0
                edge=[t0,(t0+t1)/2,t1+ends]
                lateral=[a+rng.uniform(-.012,.006),a+rng.uniform(-.018,.004),a+rng.uniform(-.015,.012)]
                right=[b+rng.uniform(-.005,.013),b+rng.uniform(-.012,.012),b+rng.uniform(-.009,.012)]
                top=[]
                for t,xx,yy in zip(edge,lateral,right):
                    # crowned bark surface with a split seam and real slab thickness
                    top.append([Vector(point(t,xx,.03)),Vector(point(t,(xx+yy)/2,.067)),Vector(point(t,yy,.041))])
                for k in (0,1):
                    for l in (0,1):
                        part.panel([top[k][l],top[k][l+1],top[k+1][l+1],top[k+1][l]],.102,bark)
                if t1==1:
                    q0,q1,q2=top[2]
                    for a1,b1 in [(q0,q1),(q1,q2)]:
                        d=Vector((0,0,-.075))
                        # Sapwood is visible along part of the cut edge, framed by the darker bark rind.
                        pa=lerp(a1,b1,.05)+d*.23;pb=lerp(a1,b1,.95)+d*.23
                        outward=(top[2][0]-top[1][0]).normalized()*.008
                        part.panel([pa+outward,pb+outward,pb+d*.72+outward,pa+d*.72+outward],-outward,0)
                if part is covering and j in (1,4,8):
                    # Small trimmed branch collars cross the bark grain on individual live-edge slabs.
                    t=t0*.59+t1*.41
                    pos=Vector(point(t,(a+b)/2,.061));tip=pos+Vector((.05,-.015,.093))
                    ring(pos,tip,.15,.13,41,part,False)
                if (j%3)!=1:
                    part.beam(top[0][1],top[1][1],.027,.027,52,5)
                    part.beam(top[1][1],top[2][1],.027,.027,52,5)
    def slope(x0,x1,z):
        return lambda t,s,h:(x0+(x1-x0)*t,s,z(x0+(x1-x0)*t)+h)
    flitch(covering,slope(.80,-2.30,high),-.78,2.84,.30,(40,40,52,41))
    # Cut and flash the retained flue. Split at actual stone faces with a wide, overlapping flashing skirt.
    gap=((1.11-.49)/(2.30-.49),(1.74-.49)/(2.30-.49),.16,.92)
    flitch(covering,slope(.49,2.30,low),-.78,2.84,.30,(40,42,52,40),gap)
    for x0,x1,s0,s1 in [(1.03,1.155,.10,.98),(1.685,1.83,.10,.98),(1.04,1.83,.01,.30),(1.04,1.83,.77,1.15)]:
        details.panel([(x0,s0,low(x0)+.095),(x1,s0,low(x1)+.095),(x1,s1,low(x1)+.095),(x0,s1,low(x0)+.095)],.045,42)
    # A pegged cap binds the high edge without a central gable ridge.
    details.role='ridge'
    ring((.78,-.85,5.15),(.78,2.92,5.15),.18,.17,3,details)
    for s in (-.56,.56,1.58,2.62):
        ring((.71,s,5.17),(.65,s,5.26),.071,.071,0,details,False)
    # L-shaped yard awning stays over the existing benches and the approach to the axe rack.
    za=sx(-1.91,-3.64,3.05,2.54)
    flitch(porch,slope(-1.91,-3.64,za),-.60,3.87,.345,(3,5,52))
    zb=sx(2.63,4.035,3.14,2.50)
    flitch(porch,lambda t,x,h:(x,2.63+(4.035-2.63)*t,zb(2.63+(4.035-2.63)*t)+h),-1.91,3.61,.35,(5,52,3))
    ring((-3.5,-.56,2.48),(-3.5,3.86,2.48),.145,.16,3,yard)
    ring((-1.88,3.90,2.48),(3.60,3.90,2.48),.15,.16,3,yard)
    for x in (-1.69,-.04,1.64,3.39):
        ring((x,2.66,3.05),(x,3.99,2.44),.12,.15,5,yard,False)
    return [framing,walls,covering,details,yard,porch]

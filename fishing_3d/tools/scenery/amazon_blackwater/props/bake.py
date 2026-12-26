#!/usr/bin/env python3
"""Original ribeirinho joinery, two-deck recreio and dugout-inspired narrow paddling canoe.
Offline Y-up metres, no download, no dependencies beyond Python 3 and NumPy. Godot
uses the CC0 2K scans already in the project, plus analytic fibre/cloth at close range.
"""
import argparse
import math
import pathlib
from meshwork import Model, skin, v, unit, X, Y, Z, PI, MATS, DEST, np

def jitter(i,k=0):
    return math.sin(1.835*i+.937*k)*.51+math.sin(.493*i+3.41*k)*.31+math.sin(2.837*i+.13*k)*.18

def dowel(m,mat,a,b,diam,wear=0.,n=9):
    a,b=v(a),v(b); u=unit(b-a); d=min(.045,np.linalg.norm(b-a)*.12)
    m.sweep(mat,[a,a+u*d,b-u*d,b],[(diam*.91,diam*.83),(diam,diam*.96),(diam*(1+wear),diam*(.96+wear)),(diam*.90,diam*.85)],round_n=n,smooth=True)

def nail(m,x,y,z,r=.009):
    m.turn('iron',x,z,[(y-.004,r*.7),(y,r),(y+.0025,r*.72)],7,.4*x)

def plank(m,a,b,w,h,key=0,mat='deck',wear=.08,up=Y):
    """Ends splinter inward, a little crown to the top face, no planar black seam strips."""
    a,b=v(a),v(b); ax=unit(b-a); side=unit(np.cross(up,ax)) if abs(up@ax)<.9 else X
    length=np.linalg.norm(b-a)
    bow=side*min(.008,.0025*length)*jitter(key)+v(up)*.0015*jitter(key+6)
    edge=min(length*.07,.055); sweep=[a,a+ax*edge,(a+b)/2+bow,b-ax*edge,b]
    m.sweep(mat,sweep,[(w*(1-wear*.5),h*(1-wear)),(w,h),(w,h),(w,h),(w*(1-wear*.26),h*(1-wear*.7))],bevel=min(.009,h*.19),up=up)

def floor(m,x0,x1,z0,z1,y,width,seed,stagger=True):
    n=max(1,round((z1-z0)/width)); step=(z1-z0)/n
    for i in range(n):
        z=z0+(i+.5)*step
        seam=(x0+x1)*.5+(x1-x0)*.136*jitter(i,seed)
        ranges=[(x0,seam-.003),(seam+.003,x1)] if stagger and x1-x0>3.9 else [(x0,x1)]
        for k,(a,b) in enumerate(ranges):
            sy=y-.035 + .0009*jitter(i,seed+k)
            plank(m,(a,sy,z),(b,sy,z),step-.006,.07,i+seed,'deck')
            for x in (a+.077,b-.082):
                if (i+k)%2==0: nail(m,x,y+.0004,z-.031+.015*jitter(i,seed),.0065)

def tie(m,ctr,axis,r,span,seed=0):
    """Two compression bands, projecting fibres/twist supplied by rope shader instead of black ink."""
    axis=unit(axis); a=unit(np.cross(axis,Y if abs(axis@Y)<.8 else X)); b=np.cross(axis,a); ctr=v(ctr)
    points=[]
    for j in range(32):
        t=j/31; theta=t*2.17*2*PI+seed; points.append(ctr+axis*(t-.5)*span+(a*math.cos(theta)+b*math.sin(theta))*r)
    m.sweep('rope',points,(.018,.017),round_n=6)

def cover(m,width,half,at,pitch,seed):
    """Layered individual palm fronds. Every frond is a folded watertight lobe:
    uneven overlap at each of three courses, curved ends, offset creases and broken shoreline.
    A covered recess remains dark because a real back course and wood laths block light."""
    origin=v(at); ratio=math.tan(pitch); y_e=origin[1]-half*ratio
    def surf(x,z): return v([x,origin[1]-abs(z)*ratio,origin[2]+z])
    groups=max(10,round(width/.22)); step=width/groups
    for side in [-1,1]:
        for row in range(3):
            d0=row*half*.261-.025; d1=(row+1)*half*.261+half*.258
            for i in range(groups):
                x=-width/2+(i+.5)*step+.026*jitter(i,6*row+seed)
                off=.042*jitter(i+1,seed+row); taper=.78+.13*jitter(i+11,seed)
                edge=d1 + (.09 if row==2 else .038)*jitter(i*5,seed)
                if row==2 and (i+seed)%13==0: edge-=.095  # one torn tip, not rhythmic saw teeth
                width0=step*(1.30+.14*jitter(i+5,seed+row))
                g=[]; uv=[]
                for j,along in enumerate([0.,.29,.68,1.]):
                    mid=d0+(edge-d0)*along
                    cols=[]; tuv=[]; spread=(.81+.30*math.sin(PI*.86*along))*((1.-along)**2+(1.-(1.-along)**2)*taper)
                    for k,u in enumerate([-.5,-.19,0.,.23,.5]):
                        depth=mid+.038*jitter(i+k*2,seed+row)*along**3
                        xx=x+u*width0*spread+off*along**2
                        ridge=.013*(1.-abs(2*u))+.0034*math.sin(u*7+i*.5)
                        # Outer courses go under those closer to the ridge.
                        pp=surf(xx,side*depth)+Y*(.038*(2-row)+ridge-.048*along**3+.007*jitter(i,seed)*along)
                        cols.append(pp);tuv.append((u+.5,along))
                    g.append(cols);uv.append(tuv)
                mat='palm_old' if (i+3*row+seed)%9 in (0,3) else 'palm'
                skin(m,mat,g,unit(Y+side*ratio*Z),.0075,uv)
        for depth in (.09,half*.34,half*.61,half*.9):
            a=surf(-width*.51,side*depth)-Y*.095; b=surf(width*.51,side*depth)-Y*.095
            dowel(m,'hewn',a,b,.075,n=10)
    # Exposed ridge and V rafters, not a floating thatch panel.
    dowel(m,'dark',origin+v([-width*.51,-.035,0]),origin+v([width*.51,-.035,0]),.135,n=12)
    for idx,x in enumerate(np.linspace(-width*.46,width*.46,max(4,round(width/1.4)+1))):
        for side in (-1,1):
            a=surf(x,side*half*1.02)-Y*.16
            b=surf(x,-side*.018)-Y*.13
            plank(m,a,b,.105,.13,idx,'hewn',.13)
        if idx%2==0: tie(m,origin+v([x,-.03,0]),X,.079,.095,idx*.2)

def hammock(m,a,b,span,sag,seed):
    """Real suspended woven bed; tied cord fan and gathered hems, not a capsule."""
    a,b=v(a),v(b); ax=unit(b-a); side=unit(np.cross(Y,ax)); d=np.linalg.norm(b-a)
    def p(t,s):
        k=np.sin(np.pi*t); width=(max(0,k)**.68)*span
        return a+(b-a)*t+side*(width*s+.023*np.sin(2*PI*t+seed)*k)+Y*(-sag*(k**.9)+width*.23*abs(s)**1.35+.025*k*math.sin(s*11+2*t))
    g=[]; uv=[]
    for t in np.linspace(.135,.865,15):
        g.append([p(t,s) for s in np.linspace(-1.,1.,7)])
        uv.append([((s+1.)*.5,t) for s in np.linspace(-1.,1.,7)])
    skin(m,'hammock',g,Y,.0105,uv)
    for sideend,t in [(a,.135),(b,.865)]:
        for s in (-.98,-.47,.0,.47,.98):
            tip=p(t,s)
            m.sweep('rope',[sideend,sideend*.42+tip*.58-Y*.025,tip],(.010,.010),round_n=5)
    for s in [-1.,1.]:
        m.sweep('rope',[p(t,s) for t in np.linspace(.135,.865,14)],(.021,.018),round_n=6)

def spool_ring(m,x,z,profile,mat,phase=.33):
    """A hollow, bevelled flange: the bore remains genuinely open from above."""
    m.begin()
    n=22
    for j,(r,h) in enumerate(profile):
        nr,nh=profile[(j+1)%len(profile)]
        for i in range(n):
            aa=phase+i*2*PI/n; bb=phase+(i+1)*2*PI/n
            def pt(a,rr,yy): return v([x+rr*math.cos(a),yy,z+rr*math.sin(a)])
            mid=(aa+bb)/2
            out=v([math.cos(mid)*(nh-h),r-nr,math.sin(mid)*(nh-h)])
            m.quad(mat,[pt(aa,r,h),pt(bb,r,h),pt(bb,nr,nh),pt(aa,nr,nh)],
                   [(i/n,h),(i/n+1/n,h),((i+1)/n,nh+.04*(nr-r)),(i/n,nh+.04*(nr-r))],out)

def leader_bench(m):
    """A preparation board next to the *existing* tackle case, not a shop or a stat modifier."""
    # The board rests on the south wharf rather than obstructing its centre
    # route or the boat. It reads from above: braided metallic coil, lead end
    # and swivel, and a hinged, open-mouthed crimping tool on the right.
    cx=.96; az=-1.93
    plank(m,(cx-.218,.012,az),(cx+.218,.012,az),.221,.023,88,'hewn',.18)
    sx=cx-.109; sz=az+.009;hole=.010
    for y,r,col in [(.024,.061,'ochre'),(.043,.060,'ochre')]:
        spool_ring(m,sx,sz,[(hole,y+.001),(hole+.002,y),(r-.002,y),
                    (r,y+.001),(r,y+.005),(r-.002,y+.006),(hole+.002,y+.006),(hole,y+.005)],col)
    # The core projects slightly into each cheek rather than sharing
    # an exact polygon ring. Keep each physical solid separately manifold.
    spool_ring(m,sx,sz,[(hole-.0007,.0286),(.046,.0286),(.046,.0453),(hole-.0007,.0453)],'dark')
    coil=[]
    for a in np.linspace(.1,7.1*PI,73):
        k=(a-.1)/(7.1*PI-.1)
        coil.append(v([sx+.047*math.cos(a),.0305+.0114*k,sz+.047*math.sin(a)]))
    m.sweep('iron',coil,(.0028,.0027),round_n=6)
    # A clipped leader laid apart from the spool, with a small barrel crimp;
    # deliberately no exposed hook or implied gameplay pickup.
    yy=.026
    strand=[(cx-.085,yy,az-.071),(cx-.010,yy,az-.076),(cx+.053,yy+.001,az-.057),
            (cx+.091,yy+.002,az-.067),(cx+.104,yy+.002,az-.075),(cx+.089,yy+.002,az-.078),(cx+.073,yy+.002,az-.068)]
    m.sweep('iron',strand,(.003,.003),round_n=5)
    dowel(m,'iron',(cx+.069,.028,az-.064),(cx+.082,.028,az-.0685),.0068,n=8)
    # Two separate forged jaws/handles cross at a shaft (distinct heights).
    for side,y in [(-1,.031),(1,.038)]:
        pts=[(cx+.170,y,az+.046*side+.008),(cx+.118,y,az+.039*side+.008),
             (cx+.063,y,az+.022*side+.008),(cx+.039,y,az+.008),
             (cx+.014,y,az-.011*side+.008),(cx-.003,y,az-.010*side+.008)]
        m.sweep('iron',pts,[(.011,.005),(.013,.006),(.014,.007),(.018,.006),(.012,.006),(.005,.005)],bevel=.0016)
        m.sweep('oxide',pts[:3],[(.014,.010),(.015,.009),(.0145,.008)],bevel=.002)
    m.turn('iron',cx+.040,az+.008,[(.025,.006),(.027,.008),(.040,.007),(.043,.006)],10)

def landing():
    m=Model('landing')
    floor(m,-3.6,3.6,-4.6,4.6,0.,.218,3)
    for i,x in enumerate((-2.7,-.9,.9,2.7)):
        rs=[]
        for j,z in enumerate([-4.70,-4.62,-3.44,-1.64,0.,1.93,3.72,4.62,4.70]):
            ctr=v([x+.022*jitter(i,j),-.42+.016*jitter(i+5,j),z])
            rr=.329*(1+.028*jitter(i+1,j))*(.93 if j in (0,8) else 1)
            ang=np.arange(12)*2*PI/12
            dist=rr*(1+.028*np.cos(3*ang+i*.68)+.02*np.sin(5*ang+j*.29))
            rs.append(ctr+np.outer(dist*np.cos(ang),X)+np.outer(dist*np.sin(ang),Y))
        m.rings('hewn',rs,smooth=True)
    for i,z in enumerate([-3.91,-1.72,.60,2.59,4.13]):
        plank(m,(-3.62,-.164,z),(3.63,-.16,z),.22,.19,i+31,'hewn')
        if i in [0,4]:
            for x in (-2.7,2.7): tie(m,(x,-.42,z),Z,.35,.10,i)
    for x in (-3.3,3.3):
        for z in (1.2,4.3):
            m.turn('hewn',x,z,[(-.19,.087),(.04,.083),(1.24,.079),(2.35,.076),(2.48,.071)],10,phase=z*.66,rough=.037,smooth=True)
        dowel(m,'dark',(x,2.42,.98),(x,2.42,4.5),.148)
    for z in (1.2,4.3):
        plank(m,(-3.68,2.49,z),(3.68,2.49,z),.13,.18,4,'hewn')
    cover(m,7.6,2.24,(0,3.10,2.75),.28,7)
    hammock(m,(-3.3,1.7,1.2),(-3.3,1.7,4.3),.41,.78,5)
    # A knotted painter coiled beside the forward cleat, clear of the cast/spawn.
    co=[]
    for t in np.linspace(0.,4.35*PI,51):
        r=.147+.005*t;co.append(v([2.96+r*math.cos(t),.015+.0014*t,-2.17+r*.69*math.sin(t)]))
    m.sweep('rope',co,(.023,.023),round_n=6)
    leader_bench(m)
    return m

def ramp_tread():
    m=Model('ramp_tread')
    floor(m,-.70,.70,-.736,.736,.05,.244,46,False)
    for x in [-.49,.49]:plank(m,(x,-.09,-.73),(x,-.09,.73),.129,.139,3,'hewn')
    return m

def piling():
    m=Model('piling')
    # Instanced from substrate to the beam; XZ size never scales with pile height.
    m.turn('hewn',0,0,[(0.,.135),(.018,.141),(.26,.134),(.68,.127),(.988,.121),(1,.112)],12,.39,.061,True)
    return m

def intervals(lo,hi,holes):
    left=lo
    for a,b in sorted(holes):
        a=max(a,lo); b=min(b,hi)
        if b<=a: continue
        if a>left+.012: yield left,a
        left=max(b,left)
    if hi>left+.012: yield left,hi

def house():
    m=Model('palafita')
    floor(m,-4.6,4.6,-2.2,5.4,0.,.187,57)
    for x in np.linspace(-4.04,4.04,5): plank(m,(x,-.19,-2.15),(x,-.19,5.37),.15,.245,int(abs(x)*7),'hewn')
    for z in (-1.97,1.53,4.99):
        plank(m,(-4.45,-.32,z),(4.45,-.32,z),.216,.247,int(z*2),'dark')
    # True openings: individually bevelled painted boards stop at jambs instead
    # of putting oilskin/glass on the exterior of an already-solid wall.
    faces=[((-4.,1.10),(4.,1.10),[(-1.71,-.69,.025,2.15),(.65,1.75,.97,1.99),(2.46,3.54,.97,1.99)]),
           ((-4.,5.30),(4.,5.30),[(-2.1,-.83,1.0,1.93),(.93,2.04,1.0,1.93)]),
           ((-4.,1.10),(-4.,5.30),[(2.26,3.64,1.06,1.96)]),
           ((4.,1.10),(4.,5.30),[(2.32,3.65,1.06,1.96)])]
    for k,((x0,z0),(x1,z1),hs) in enumerate(faces):
        front=x0!=x1; lo=x0 if front else z0; hi=x1 if front else z1
        for i in range(16):
            y=(i+.5)*2.58/16; h=2.58/16-.003
            for a,b in intervals(lo,hi,[(a,b) for a,b,by,ty in hs if by-.024<=y<=ty+.024]):
                # Board course runs along X or Z, growth grain and UV along length.
                pa=(a,y,z0) if front else (x0,y,a); pb=(b,y,z0) if front else (x0,y,b)
                mat='teal'
                plank(m,pa,pb,.077,h,i+k*23,mat,.037)
    # Bespoke solid inner posts, header and B-lapped supports create blackness
    # behind an open ventilating shutter; never use a front-facing black panel.
    for x in (-3.94,-1.77,-.64,.60,1.81,2.41,3.59,3.94):
        plank(m,(x,-.06,1.18),(x,2.65,1.18),.080,.125,int(x*5),'hewn',.09,up=Z)
    for x in (-3.93,3.93):
        for z in (1.13,5.25):plank(m,(x,-.08,z),(x,2.71,z),.14,.13,int(z*9),'hewn',.08,up=Z)
    # Front plank door, real battens and strap hinge; body behind door remains blocked.
    for i in range(6):
        x=-1.2+(i-2.5)*.162
        plank(m,(x,.031,1.066),(x,2.12,1.066),.158,.043,120+i,'oxide',.06,up=Z)
    for y in (.2,1.48,2.02):
        plank(m,(-1.68,y,1.037),(-.72,y,1.037),.04,.091,36,'dark',.10)
    for y in (.30,1.72):dowel(m,'iron',(-1.69,y-.046,1.026),(-1.69,y+.046,1.026),.029,n=8)
    m.eye('iron',(-.841,.99,1.012),X,Y,.032,.058,.006)
    # Two awning shutters open at unequal angles, a visible dark cavity behind.
    for i,cx in enumerate((1.2,3.0)):
        for sx in (-1,1):plank(m,(cx+sx*.56,.93,1.062),(cx+sx*.56,2.02,1.062),.072,.081,i,'white',.08,up=Z)
        for y in (.931,2.03):plank(m,(cx-.60,y,1.049),(cx+.60,y,1.049),.114,.076,i,'white')
        top=v([cx,1.99,1.025]);low=v([cx,1.33 if not i else 1.39,.44 if not i else .38])
        for j in range(5):
            dx=(j-2)*.196
            plank(m,top+X*dx,low+X*dx,.191,.048,j+i,'ochre',.06,up=Z)
        for dx in (-.36,.36):dowel(m,'dark',(cx+dx,1.10,1.09),low+X*dx,.027,n=7)
    # Recessed, overlapping rear/side window frames, never high-contrast black cards.
    for x in (-3.99,3.99):
        for z in (2.22,3.67):
            plank(m,(x,.98,z),(x,2.02,z),.086,.087,8,'white',.05,up=Z)
        for y in (1.005,2.015):plank(m,(x,y,2.21),(x,y,3.69),.107,.083,5,'white')
    # The porch entrance in front of the ramp stays completely unobstructed.
    for x in [-4.38,-2.21,2.20,4.38]:
        plank(m,(x,-.095,-2.07),(x,2.90,-2.07),.135,.129,int(x*6),'hewn',.11,up=Z)
    for s in (-1,1):
        for yy in (.42,.87):
            plank(m,(s*1.10,yy,-2.06),(s*4.46,yy,-2.06),.105,.093,int(yy*51),'deck')
        for i in range(5):
            x=s*(1.26+.72*i);plank(m,(x,-.026,-2.06),(x,.86,-2.06),.058,.066,i,'hewn',.09,up=Z)
        for z in (-.85,.85,2.52,4.38):
            plank(m,(s*4.38,-.12,z),(s*4.38,2.81,z),.122,.132,int(z*9),'hewn',.095,up=Z)
        plank(m,(s*4.38,2.74,-2.40),(s*4.38,2.74,5.48),.161,.199,9,'dark')
    cover(m,9.78,4.12,(0,4.66,1.60),.43,23)
    for z in (-1.99,5.02):
        plank(m,(-4.50,2.83,z),(4.50,2.83,z),.205,.208,13,'hewn')
    # Framed interior ceiling and real hanging hammock.
    for x in [-3.1,-1.04,1.04,3.1]:
        plank(m,(x,2.61,1.12),(x,2.61,5.31),.13,.15,7,'hewn')
    hammock(m,(-4.30,1.8,-1.9),(-4.30,1.8,.9),.40,.75,9)
    return m

def exact_quad(m,mat,p,uv):
    p=v(p)
    # Oriented polygon rather than outward-from-centroid heuristic: the
    # inner shell must face the canoe's empty air and a transom is concave.
    for inds in ((0,1,2),(0,2,3)):
        a,b,c=[p[i] for i in inds]
        m.tri(mat,[a,b,c],[uv[i] for i in inds],np.cross(b-a,c-a))

def hull_shell(m,small):
    """A closed folded U, still open above. No double-wound 'two-sided' skin."""
    length,beam=(5.18,.72) if small else (21.90,5.60)
    half=beam/2; n=26 if small else 33
    profile=[(-1,1),(-.993,.91),(-.971,.74),(-.932,.50),(-.834,.30),(-.583,.115),(-.23,.023),(0.,0.),
             (.23,.023),(.583,.115),(.834,.30),(.932,.50),(.971,.74),(.993,.91),(1.,1.)]
    def wh(t):
        stem=(1.-t)**3.1
        if small:
            return (.024+(half-.024)*max(0.,math.sin(PI*t))**.70,-.186+.184*(abs(2*t-1)**2.5),.185+.174*stem+.078*t**3)
        return (.094+(half-.094)*(1.-(1.-min(t/.43,1.))**1.8)*(1.-.095*t**4),-.80+.716*stem+.11*t**4,1.0+.48*stem+.075*t**3)
    def point(t,idx,inner):
        x,y=profile[idx];w,b,top=wh(t);inset=(.019 if small else .061)*min(1.,w/(.11 if small else .39))
        return v([x*(w-(inset if inner else 0.)),b+y*(top-b)+(inset*(1.-y)*.98 if inner else 0),length*(t-.5)])
    ni=len(profile)
    o=np.array([[point(t,i,False) for i in range(ni)] for t in np.linspace(0.,1.,n)])
    inn=np.array([[point(t,i,True) for i in range(ni)] for t in np.linspace(0.,1.,n)])
    m.begin()
    # Hull strakes are longitudinal; seam lines arise from curved boards, not a giant box around the shell.
    for j in range(n-1):
        for k in range(ni-1):
            rows=[(j,k),(j,k+1),(j+1,k+1),(j+1,k)]
            uv=[(kk*beam*.095,jj*length/(n-1)) for jj,kk in rows]
            mat='hull' if small else ('blue' if k in (1,2,11,12) else 'white' if min(k,ni-2-k)<5 else 'hull')
            exact_quad(m,mat,[o[q] for q in rows],uv)
            exact_quad(m,'hewn' if small else 'deck',[inn[q] for q in rows[::-1]],uv[::-1])
        for k in (0,ni-1):
            p=[o[j,k],o[j+1,k],inn[j+1,k],inn[j,k]]
            uv=[(0,j*.15),(0,(j+1)*.15),(.04,(j+1)*.15),(.04,j*.15)]
            # Outside has its boundary along -Z at left, +Z at right.
            exact_quad(m,'dark' if small else 'blue',p if k==0 else p[::-1],uv if k==0 else uv[::-1])
    for j in [0,n-1]:
        for k in range(ni-1):
            p=[o[j,k+1],o[j,k],inn[j,k],inn[j,k+1]]
            uv=[(pt[0],pt[1]) for pt in p]
            exact_quad(m,'hull' if small else 'white',p if j==0 else p[::-1],uv if j==0 else uv[::-1])
    # Solid sculpted stern and stem. The shell U would otherwise leave the
    # end open to water. Cross-sections follow the inner chine to its top.
    for j,t,side in [(0,0.,-1),(-1,1.,1)]:
        w,b,top=wh(t); z=length*(t-.5)-side*(.007 if small else .022)
        xs=[-.982,-.92,-.78,-.55,-.26,0.,.26,.55,.78,.92,.982]
        lower=[b+(top-b)*np.interp(abs(x),[0,.23,.583,.834,.932,.971,.993,1.],[0,.023,.115,.30,.50,.74,.91,1.]) for x in xs]
        g=[[v([x*w,lo+(top+.0012-lo)*q,z]) for x,lo in zip(xs,lower)] for q in [0.,.5,1.]]
        skin(m,'dark' if small else 'white',g,side*Z,.016 if small else .048)
    return wh,point,length

def canoe():
    m=Model('canoa'); wh,point,L=hull_shell(m,True)
    # Actual lengthwise rubbing strakes, oil-dark gunwale, inner risings, hand-fitted seats.
    for s,k in ((-1,0),(1,14)):
        m.sweep('dark',[point(t,k,False)+v([s*.001,.003,0]) for t in np.linspace(.006,.994,24)],(.031,.028),bevel=.007)
        for nk in (3,4):
            ii=nk if s<0 else 14-nk
            m.sweep('hewn',[point(t,ii,False)+X*s*.001 for t in np.linspace(.04,.96,19)],(.011,.013),round_n=6)
    for j,t in enumerate((.19,.39,.62,.83)):
        z=(t-.5)*L; w,b,top=wh(t); y=top-.078
        plank(m,(-w+.032,y,z),(w-.032,y,z),.15 if j in (1,2) else .072,.028,2*j,'deck')
    for t in (.20,.33,.46,.59,.72,.83):
        line=[point(t,k,True)+v([0,.009,0]) for k in (1,3,5,7,9,11,13)]
        m.sweep('dark',line,(.027,.032),bevel=.006,up=Z)
    # One broad leaf-shaped paddle laid diagonally over two thwarts.
    a=v([-.19,.178,-.91]); b=v([.22,.234,.93]); axis=unit(b-a); wide=unit(np.cross(Y,axis)); normal=unit(np.cross(axis,wide))
    m.sweep('hewn',[a,a+.09*axis,b-.54*axis,b-.44*axis],[(.071,.029),(.029,.027),(.030,.030),(.048,.030)],round_n=9)
    rs=[]
    for l,width in [(.55,.028),(.43,.098),(.23,.183),(.09,.171),(0,.097)]:
        ctr=b-axis*l; angles=np.arange(10)*2*PI/10
        rs.append(ctr+np.outer(width*.5*np.cos(angles),wide)+np.outer(.0125*np.sin(angles),normal))
    m.rings('deck',rs)
    # Stern mooring eye: its exact centre is the animated painter endpoint.
    m.eye('iron',(0,.245,2.44),Y,Z,.024,.039,.0055)
    return m

def cabin(m,cy,zc,w,h,d):
    # Slim horizontal aprons above/below a ring of real windows. Overhead
    # and side lights can pass through while thick cedar frames cast shadows.
    base=(cy-h/2); bot=base+.58;top=cy+h/2-.19
    for sign in (-1,1):
        z=zc+sign*d*.5
        for yy,sh in [(base+.27,.54),(top+.062,.124)]:
            plank(m,(-w/2,yy,z),(w/2,yy,z),.066,sh,17,'white')
        for i in range(4):
            x=-w/2+i*w/3
            plank(m,(x,bot-.065,z),(x,top+.055,z),.058,.074,i,'white',up=Z)
        for i in range(3):
            a=-w/2+i*w/3+.036; b=a+w/3-.072; zz=z-sign*.022
            skin(m,'glass',[[v([a,bot,zz]),v([b,bot,zz])],[v([a,top,zz]),v([b,top,zz])]],Z*sign,.008,
                 [[(0,0),(1,0)],[(0,1),(1,1)]])
    for sx in (-1,1):
        x=sx*w/2
        for yy,sh in [(base+.27,.54),(top+.062,.124)]:
            plank(m,(x,yy,zc-d*.5),(x,yy,zc+d*.5),.067,sh,7,'white')
        for i in range(3):
            z=zc-d*.5+i*d/2;plank(m,(x,bot-.045,z),(x,top+.025,z),.067,.074,8,'white',up=Z)
        for i in range(2):
            a=zc-d*.5+i*d/2+.037;b=a+d/2-.074
            xx=x-sx*.024
            skin(m,'glass',[[v([xx,bot,a]),v([xx,bot,b])],[v([xx,top,a]),v([xx,top,b])]],X*sx,.008,
                 [[(0,0),(1,0)],[(0,1),(1,1)]])
    # ceiling canopy includes a real overhanging drip nose.
    for i in range(6):
        x=-w*.54+(i+.5)*w*1.08/6
        plank(m,(x,cy+h*.5,zc-d*.55),(x,cy+h*.5,zc+d*.55),w*1.08/6-.003,.095,32+i,'blue')

def recreio():
    m=Model('recreio'); wh,point,L=hull_shell(m,False)
    for s,k in ((-1,0),(1,14)):
        for n,mat in ((1,'blue'),(3,'dark')):
            idx=n if s<0 else 14-n
            m.sweep(mat,[point(t,idx,False)+s*.011*X for t in np.linspace(.005,.995,30)],(.085,.075),bevel=.02)
    # Planked foredeck follows taper, safety toe board not a full slab enclosing cargo.
    for i in range(74):
        t=.016+.974*(i+.5)/74; z=(t-.5)*L;w,b,height=wh(t)
        plank(m,(-w*.93,height-.096,z),(w*.93,height-.096,z),L*.974/74-.005,.073,5+i,'deck')
    for k in (0,1):
        y=1.+2.3*k;z0=-7.2+2*k;z1=9.45;half=2.53-.084*k
        if k:floor(m,-half,half,z0,z1,y,.317,151)
        # A slightly arched, overhanging roof, with real underside and drip rails.
        if k:
            for i in range(17):
                x=2.70*(2.*(i+.5)/17-1.);roof_y=y+2.17+.13*(1-(x/2.71)**2)
                plank(m,(x,roof_y,z0-.32),(x,roof_y,z1+.16),5.40/17-.003,.067,20+i,'white')
        for s in (-1,1):
            x=s*half
            for iy in (0.,.43):
                z=np.linspace(z0+.08,z1-.10,11)
                m.sweep('blue' if iy else 'white', [(x,y+.50+iy+.006*math.sin(j*.56),zz) for j,zz in enumerate(z)],(.065,.065),round_n=8)
            # Front lower deck intentionally open over the cargo foredeck. Passengers rest above.
            for ii,z in enumerate(np.linspace(z0+.12,z1-.15,11)):
                dowel(m,'white',(x,y+.015,z),(x,y+2.18,z),.096,.024*jitter(ii,k),n=8)
                if ii%2==0:plank(m,(x,y+1.85,z),(x,y+2.12,z+.36),.055,.058,ii,'white')
            plank(m,(x,y+2.12,z0-.24),(x,y+2.12,z1+.10),.128,.144,5,'blue')
        for i,zz in enumerate(np.linspace(z0+.12,z1-.15,8)):
            plank(m,(-half-.03,y+2.12,zz),(half+.03,y+2.12,zz),.085,.132,64+i,'white')
        # Tied rings on the inner rail at the two aft openings.
        for sx in (-1,1):
            x=sx*(half-.08); m.eye('rope',(x,y+1.47,z1-.48),Z,Y,.281,.29,.047)
        # Woven catenary hammocks, gathered cords at both ends; not identical soft capsules.
        for j,zz in enumerate(np.linspace(z0+2.55,z1-1.2,6)):
            side=-1 if j%2 else 1
            hammock(m,(-half,y+1.86,zz-.27*side),(half,y+1.93,zz+.24*side),.32+.035*math.cos(j),.92+jitter(j,2)*.06,j+2*k)
    # The bridge is enclosed but transparent; binnacle and helm sit behind it.
    cabin(m,6.31,-3.17,3.18,1.73,2.98)
    plank(m,(-1.28,6.13,-4.33),(1.28,6.13,-4.33),.40,.185,19,'hewn')
    m.eye('dark',(-.32,6.32,-4.02),X,Y,.187,.190,.022)
    hub=v([-.32,6.32,-4.02])
    dowel(m,'iron',hub-Z*.021,hub+Z*.027,.055,n=12)
    for a in np.arange(5)*2*PI/5:
        radial=v([math.cos(a),math.sin(a),0.])
        dowel(m,'iron',hub+radial*.022,hub+radial*.17,.013,n=6)
    # External ladder and stepped companionway for the upper cabin.
    for x in [-1.76,-1.29]:
        dowel(m,'iron',(x,1.04,8.61),(x,3.44,8.21),.061,n=8)
    for j in range(8):
        t=(j+.5)/8
        dowel(m,'iron',(-1.76,1.04+2.35*t,8.61-.40*t),(-1.29,1.04+2.35*t,8.61-.40*t),.045,n=8)
    return m

def rope_link():
    m=Model('rope_link')
    rs=[]; n=10
    for i in range(7):
        angles=2*PI*np.arange(n)/n
        r=.0104*(1.+.115*np.cos(3*angles-i*.85))
        rs.append(np.stack([r*np.cos(angles),np.full(n,i/6-.5),r*np.sin(angles)],axis=-1))
    m.rings('rope',rs,smooth=True)
    return m

def bank_steps():
    """Steep steps from the gangway's edge down to the sand. The top nosing is the
    origin; it goes down along -X, 1.45 m in 2.03 m, on two raked strings let into
    the bank. Six treads, notched in and worn hollow in the middle."""
    m=Model('bank_steps'); rise,run,n=1.45,2.03,7
    for z,k in ((-.40,3),(.40,8)):
        plank(m,(.10,-.10+.10*rise/run,z),(-run-.42,-rise-.10-.42*rise/run,z),.060,.215,k,'hewn',.05)
    for i in range(1,n):
        x=-run*(i-.5)/n; y=-rise*i/n
        plank(m,(x+.004*jitter(i),y-.0205,-.475),(x-.004*jitter(i,2),y-.0205,.475),.262,.041,60+i,'deck',.07)
        for z in (-.40,.40):
            for dx in (-.07,.065): nail(m,x+dx,y+.0006,z+.006*jitter(i,3),.0065)
    # A stake each side of the foot keeps the strings from walking down the sand.
    for z in (-.49,.49): dowel(m,'hewn',(-run-.02,-rise-.55,z),(-run+.02,-rise+.24,z),.075,.05,n=9)
    return m

def main():
    opts=argparse.ArgumentParser(description=__doc__)
    models=[landing,ramp_tread,bank_steps,piling,house,canoe,recreio,rope_link]
    opts.add_argument('--out',type=pathlib.Path,default=DEST)
    opts.add_argument('--only',choices=[f.__name__ for f in models]);args=opts.parse_args();args.out.mkdir(exist_ok=True,parents=True)
    scans={'deck':'weathered_brown_planks','hewn':'rough_wood','dark':'rough_wood','hull':'rough_wood','iron':'rusty_metal_02'}
    lines=[]
    for name in MATS:
        scan=scans.get(name,'wood_peeling_paint_weathered')
        lines.append(f'newmtl negro_{name}\nKd .68 .55 .42\nNs 48\nmap_Kd ../../{scan}_diff.webp\nnorm ../../{scan}_nor.webp\nmap_Pr -imfchan g ../../{scan}_arm.webp')
    (args.out/'river_slots.mtl').write_text('\n\n'.join(lines)+'\n',encoding='ascii')
    for func in models:
        if args.only is None or func.__name__==args.only:func().export(args.out)
if __name__=='__main__':main()

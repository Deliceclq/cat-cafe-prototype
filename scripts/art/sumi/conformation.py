"""Build and pose the breed meshes in model units, in a private worker per bake."""
import numpy as np
from math import sin, cos, radians, pi
tau=2*pi

def interp(rows,q):
    pts=np.asarray(rows,dtype=np.float32)
    u=pts[:,0]; a=pts[:,1:]
    d=np.diff(a,axis=0)/np.diff(u)[:,None]
    tangent=np.zeros_like(a)
    h,l=d[1:],d[:-1]
    tangent[1:-1]=np.where(h*l>0,2*h*l/np.where(h*l>0,h+l,1),0)
    q=np.clip(q,u[0],u[-1]);i=np.clip(np.searchsorted(u,q)-1,0,len(u)-2)
    width=u[i+1]-u[i];t=(q-u[i])/width
    w=t*t*(3-2*t)
    return tuple((1-w)*p[i]+w*p[i+1]+width*t*(1-t)*((1-t)*m[i]-t*m[i+1]) for p,m in zip(a.T,tangent.T))
def join(a,b,k):
    q=np.maximum(k-np.abs(a-b),0)
    return np.minimum(a,b)-q*q*(.25/k)
def rings(x,y,z,rows):
    # Section axis is z, rows are [z, x, y, horizontal radius, depth].
    cx,cy,w,d=interp(rows,z)
    return (np.sqrt(((x-cx)/w)**2+((y-cy)/d)**2+((z-np.clip(z,rows[0][0],rows[-1][0]))/np.minimum(w,d))**2)-1)*np.minimum(w,d)
def tube(x,y,z,pts):
    d=999.
    for p,q in zip(pts,pts[1:]):
        dx,dy,dz,dr=np.subtract(q,p)
        a=x-p[0];b=y-p[1];c=z-p[2]
        t=np.clip((dx*a+dy*b+dz*c)/(dx**2+dy**2+dz**2),0,1)
        d=join(d,np.sqrt((a-dx*t)**2+(b-dy*t)**2+(c-dz*t)**2)-(p[3]+dr*t),.016)
    return d
def contour(name,func,lo,hi,spacing,iterations=3):
    # Surface nets. Generate an indexed closed quad shell from the actual
    # zero crossings. No voxel-remesh modifier or external library needed.
    shape=np.ceil((np.array(hi)-lo)/spacing).astype(int)+1
    grid=[(a+np.arange(n,dtype=np.float32)*spacing) for a,n in zip(lo,shape)]
    f=func(*np.ix_(*grid))
    assert all(np.all(np.take(f,[0,-1],axis=i)>0) for i in range(3)),name
    # Offset the iso level by a tiny amount if a checkerboard face
    # would connect unrelated edges. Reject any non-manifold extraction.
    for delta in (0,.015,-.015,.038,-.038,.073,-.073,.16,-.16):
        inside=f<(spacing*delta)
        valid=True
        for axis in range(3):
            q=np.moveaxis(inside,axis,0)
            a=q[:,1:,1:];b=q[:,1:,:-1];c=q[:,:-1,:-1];d=q[:,:-1,1:]
            if np.any((a==c)&(a!=b)&(b==d)):
                valid=False;break
        if valid:
            f=f-spacing*delta
            break
    if not valid: raise ValueError('Surface resolution too coarse')

    size=np.array(f.shape)-1
    p=np.zeros((*size,4),dtype=np.float32)
    crossing=[]
    for i in range(3):
        a,b,c=np.eye(3,dtype=int)[[i,(i+1)%3,(i+2)%3]]
        ix=np.stack(np.where(np.diff(inside,axis=i)),axis=1)
        lower=f[tuple(ix.T)]
        w=lower/(lower-f[tuple((ix+a).T)])
        cross=np.column_stack((ix+w[:,None]*a,np.ones(len(ix))))
        ids=[ix,ix-b,ix-b-c,ix-c]
        for id0 in ids:p[tuple(id0.T)]+=cross
        crossing.append((ids,lower))
    use=p[...,3]>0
    xyz=p[use];v=xyz[:,:3]/xyz[:,3:4]*spacing+lo
    index=np.zeros(size,dtype=np.int32);index[use]=np.arange(len(v))
    faces=[]
    for ids,lower in crossing:
        faceids=np.stack([index[tuple(q.T)] for q in ids],axis=1)
        faceids[lower>0]=faceids[lower>0,::-1]
        faces.append(faceids)
    faces=np.concatenate(faces)
    # Remove the small surface-net ripples at knees and at the ear roots.
    left=faces.flatten(); right=np.roll(faces,1,axis=1).flatten()
    den=np.bincount(left,minlength=len(v))[:,None]
    for i in range(iterations):
        avg=np.stack([np.bincount(left,weights=col[right],minlength=len(v)) for col in v.T],axis=1)/den
        v+=.54*(avg-v)
    if name=='Body | Chest to tail':
        # Each paw is gently rounded at the toe, with a small flat contact patch.
        for sx in [-1,1]:
            for sy in [-1,1]:
                sel=(sx*v[:,0]>0)&(sy*v[:,1]>0)&(v[:,2]<.31)
                dz=v[sel,2].min()+.014
                v[sel,2]-=dz*np.clip((.31-v[sel,2])/.23,0,1)
        v[:,2]=np.maximum(v[:,2],0)
        v[:,2]=np.where(v[:,2]<.031,v[:,2]**2/.031*(2-v[:,2]/.031),v[:,2])

    return v.astype('f'), np.concatenate([faces[:,[0,1,2]],faces[:,[0,2,3]]]).astype('i')

def trunk(x,y,z):
    # A single ink silhouette. Blend four gently flared, rounded ends
    # into the barrel so there is no separate thigh or ankle volume.
    # Compact the body along its length, preserving round paws at the ends.
    y=y+.095*np.tanh(y*3.5)
    z=z+.085*np.clip((z-.26)/.94,0,1)
    barrel=tube(x,y,z,[(0,-.556,1.052,.536),(0,-.156,1.057,.513),(0,.439,1.028,.514)])
    neck=tube(x,y,z,[(0,-.55,.952,.523),(0,-.727,1.326,.499),(0,-.842,1.691,.452)])
    body=join(barrel,neck,.212)
    for side in (-1,1):
        fore=tube(x*1.028,y,z,[(side*.331,-.818-side*.008,.21,.224),
                                 (side*.325,-.699,.495,.225),
                                 (side*.295,-.577,.87,.304)])
        hind=tube(x*1.028,y,z,[(side*.318,.663-side*.018,.213,.227),
                                  (side*.318,.602,.474,.234),
                                  (side*.279,.456,.837,.307)])
        body=join(body,fore,.23)
        body=join(body,hind,.236)
    return body

def el(x,y,z,X,Y,Z,a,b,c,p=2):
    return ((abs((x-X)/a)**p+abs((y-Y)/b)**p+abs((z-Z)/c)**p)**(1./p)-1)*min(a,b,c)
def skull(x,y,z):
    x=abs(x)
    if breed=='brit':
        a=el(x,y,z,0,-.953,1.89,.816,.63,.614,2.23)
        a=join(a,el(x,y,z,.37,-.988,1.74,.476,.55,.39),.145)
        ear=rings(x,y,z,[(2.099,.484,-.883,.224,.245),(2.31,.528,-.866,.214,.166),(2.595,.631,-.857,.089,.094)])
        return join(a,ear,.085)
    if breed=='coon':
        a=el(x,y,z,0,-.942,1.905,.738,.605,.543,2.29)
        ear=rings(x,y,z,[(2.011,.351,-.927,.302,.275),(2.36,.432,-.89,.272,.229),
                   (2.813,.573,-.841,.107,.123),(2.921,.599,-.838,.055,.051)])
        a=join(a,ear,.124)
        tufts=[[(.572,-.842,2.819,.087),(.61,-.847,2.984,.049),(.687,-.859,3.099,.022)],
               [(.588,-.858,2.826,.053),(.738,-.842,3.017,.016)],
               [(.531,-.907,1.926,.19),(.751,-.941,1.873,.107),(.891,-.961,1.926,.039)],
               [(.49,-.957,1.759,.194),(.731,-1.01,1.625,.125),(.925,-1.019,1.585,.034)],
               [(.395,-.938,1.595,.192),(.598,-.963,1.449,.123),(.76,-1.032,1.323,.038)]]
    for pts in tufts: a=join(a,tube(x,y,z,pts),.042)
    return a

def barrel(x,y,z):
    if breed=='brit':
        base=trunk(x/1.187,y/.889,z*1.151)
        return join(base,el(x,y,z,0,-.041,.805,.701,.927,.613),.12)
    base=trunk(x/1.21,y/1.191,z*.967)
    base=join(base,el(x,y,z,0,0,1.065,.68,1.138,.645),.18)
    return base

def ruff(x,y,z):
    x=abs(x)
    a=el(x,y,z,0,-.976,1.246,.689,.517,.617)
    pts=[[(.441,-.923,1.42,.19),(.685,-.981,1.203,.12),(.861,-.954,1.133,.026)],
             [(.439,-.962,1.227,.212),(.59,-1.048,1.017,.123),(.727,-1.029,.85,.018)],
             [(.271,-1.11,1.121,.201),(.368,-1.187,.825,.138),(.459,-1.193,.634,.025)],
             [(0,-1.157,1.079,.216),(0,-1.196,.776,.141),(0,-1.171,.481,.027)]]
    for p in pts:a=join(a,tube(x,y,z,p),.06)
    return a


specs={
#         skull span / depth / height / roundness    ear base(x,z,r),tip(x,z,r)      body(w,l,h)           head(y,z,tip,turn)
'siam':  ((.674,.57,.49,2.22),(.461,2.123,.284,.849,2.748,.054),(.958,1.092,1.041),(.067,-.007,2,-9)),
'lion':  ((.713,.59,.564,2.15),(.442,2.169,.24,.577,2.737,.069),(1.104,1.005,1.005),(.167,-.083,-6,-10)),
'norse': ((.758,.62,.579,2.22),(.438,2.217,.26,.679,2.831,.045),(1.24,1.14,1.088),(.016,.04,-1,-8)),
'aby':   ((.711,.574,.52,2.08),(.422,2.12,.31,.663,2.831,.103),(1.012,1.12,1.032),(.072,-.035,-5,-12)),
'sib':   ((.824,.642,.602,2.19),(.502,2.25,.228,.644,2.675,.088),(1.323,1.064,1.012),(.105,-.102,3,-8)),
'mau':   ((.739,.614,.525,2.3),(.46,2.18,.249,.62,2.803,.057),(1.138,1.17,1.073),(.021,.012,-4,-12)),
'chin':  ((.846,.65,.623,2.095),(.514,2.245,.249,.665,2.623,.105),(1.235,.972,.956),(.152,-.142,-4,-10))}
mane={
'lion':[(.68,1.84,.05,.047),(.775,1.65,.11,.04),(.67,1.41,.09,.035)],
'norse':[(.767,1.955,.11,.025),(.819,1.762,.133,.022),(.713,1.571,.12,.024),(.61,1.384,.099,.019)],
'sib':[(.821,1.792,.082,.079),(.862,1.596,.068,.08),(.751,1.424,.087,.061)],
'chin':[(.758,1.85,.084,.123),(.772,1.685,.089,.132),(.694,1.519,.057,.133),(.538,1.385,.05,.123)]}
feathers={
'lion':[(.665,1.277,.059),(.67,1.048,.056),(.547,.827,.044),(.334,.663,.037),(0,.516,.051)],
'norse':[(.824,1.332,.021),(.863,1.096,.021),(.761,.874,.031),(.591,.683,.023),(.306,.536,.028),(0,.376,.027)],
'sib':[(.825,1.222,.074),(.791,.959,.067),(.657,.81,.06),(.443,.659,.06),(0,.578,.062)],
'chin':[(.737,1.212,.117),(.701,.984,.117),(.566,.837,.123),(.327,.761,.129),(0,.719,.13)]}
tails={
'siam':[(-.09,.593,.95,.132),(-.424,.94,1.139,.125),(-.761,1.083,1.362,.127),(-.912,1.084,1.689,.12),(-.887,1.047,2.052,.116),(-.922,1.028,2.353,.11),(-1.118,.998,2.494,.104),(-1.269,.932,2.474,.099)],
'lion':[(-.072,.643,.969,.18),(-.407,.917,1.039,.185),(-.847,1.034,1.198,.271),(-1.081,1.071,1.464,.316),(-1.113,1.107,1.874,.353),(-1.026,1.127,2.253,.34),(-1.027,1.142,2.544,.234),(-1.155,1.128,2.76,.106),(-1.254,1.09,2.822,.04)],
'norse':[(-.085,.698,1.027,.226),(-.428,1.025,1.183,.262),(-.781,1.18,1.394,.32),(-.945,1.243,1.823,.378),(-.903,1.254,2.287,.37),(-.679,1.214,2.627,.306),(-.409,1.131,2.816,.197),(-.194,1.018,2.85,.08)],
'aby':[(-.078,.676,.926,.174),(-.373,1.049,1.082,.158),(-.753,1.136,1.245,.143),(-1.031,1.213,1.541,.14),(-1.067,1.173,1.893,.138),(-.938,1.157,2.196,.135),(-.705,1.105,2.42,.13),(-.62,1.033,2.689,.118),(-.68,.991,2.834,.1)],
'sib':[(-.11,.617,.981,.226),(-.531,.963,1.078,.211),(-.933,1.093,1.257,.279),(-1.144,1.111,1.549,.354),(-1.15,1.113,1.953,.39),(-.975,1.05,2.209,.328),(-.758,.937,2.272,.209),(-.628,.831,2.223,.13)],
'mau':[(-.1,.723,1.015,.163),(-.49,1.056,1.141,.157),(-.752,1.192,1.445,.156),(-.837,1.146,1.913,.152),(-.835,1.127,2.373,.145),(-.896,1.089,2.661,.136),(-1.075,1.057,2.839,.125),(-1.222,1.008,2.827,.105)],
'chin':[(-.079,.63,.978,.251),(-.513,.899,1.04,.298),(-.922,.96,1.154,.351),(-1.162,1.021,1.445,.424),(-1.119,1.056,1.861,.405),(-.978,1.07,2.256,.396),(-.688,1.018,2.541,.346),(-.405,.93,2.605,.275),(-.195,.866,2.526,.169)]}
def skull_variant(x,y,z):
    x=abs(x)
    (w,d,h,k),(bx,bz,r,tx,tz,tr),_,_=specs[breed]
    taper=1+(z-1.901)*({'siam':.238,'aby':.152,'norse':.21,'mau':.098}.get(breed,.017))
    a=el(x/taper,y,z,0,-.936,1.897,w,d,h,k)
    ear=rings(x,y,z,[(bz,bx,-.906,r,r*.88),(bz+(tz-bz)*.448,bx+(tx-bx)*.49,-.874,r*.805,r*.753),(tz,tx,-.838,tr,tr*1.031)])
    a=join(a,ear,.118)
    if breed=='norse':
        a=join(a,tube(x,y,z,[(.64,-.87,2.706,.093),(.689,-.849,2.82,.059),(.786,-.844,2.962,.017)]),.067)
    if breed in mane:
        a=join(a,el(x,y,z,.42,-.916,1.756,w*.53,d*.84,h*.65),.076)
        for i,(u,v,du,tip) in enumerate(mane[breed]):
            dx=.165 if breed=='chin' else .228
            dz=.036*i-.053 if breed=='norse' else .038*i
            a=join(a,tube(x,y,z,[(u-dx,-.925,v+dz,.178),(u-.051,-.983,v+dz*.3,.096),(u+du,-.962,v,tip)]),.045)
    return a
def body_variant(x,y,z):
    w,l,h=specs[breed][2]
    a=trunk(x/w,y/l,z/h)
    if breed in mane:
        a=join(a,el(x,y,z,0,-.016,.954*h,.595*w,1.015*l,.658*h),.167)
        for i in range(3):
            u=.518*w-.02*i;v=1.238-.221*i
            a=join(a,tube(abs(x),y,z,[(u-.097,.372,v+.048,.159),(u,.456,v,.113),(u+.076,.584,v-.126,.061 if breed in ('sib','chin') else .028)]),.073)
    return a
def bib_variant(x,y,z):
    x=abs(x)
    a=el(x,y,z,0,-.842,1.168,.672,.476,.523)
    for u,v,t in feathers[breed]:
        s=min(.38,u*.59)
        a=join(a,tube(x,y,z,[(u-s,-.92,v+.299,.228),(u-s*.43,-.989,v+.128,.14),(u,-1.019,v,t)]),.047)
    return a

orig=specs['aby']
def taper_rag(x,y,z):
    x=abs(x)
    a=el(x,y,z,0,-.941,1.908,.695+.04*k,.608,.547,2.14)
    ear=rings(x,y,z,[(2.041,.37,-.931,.265,.27),(2.325,.431+.026*k,-.865,.219+.029*k,.205),(2.72-.025*k,.532+.081*k,-.828,.069,.072)])
    a=join(a,ear,.103)
    a=join(a,el(x,y,z,.344+.073*k,-.909,1.738,.392+.05*k,.506,.348),.123)
    for i in range(1+int(q>=2)+int(q>=4)):
        a=join(a,tube(x,y,z,[(.503-.082*i,-.965,1.841-.151*i,.167),(.656+.11*k-.068*i,-.957,1.768-.119*i,.08+.043*k),(.747+.191*k-.074*i,-.963,1.727-.177*i,.036+.019*k)]),.05)
    return a
def big_ruff(x,y,z):
    x=abs(x)
    a=el(x,y,z,0,-.919,1.188,.524+.187*k,.433+.093*k,.364+.177*k)
    if q>=2:
        for u,v in [(.605+.272*k,1.119),(.45+.249*k,.968-.09*k),(.234+.201*k,.903-.251*k),(0,.836-.342*k)]:
            a=join(a,tube(x,y,z,[(u*.623,-.976,v+.219,.192),(u*.782,-1.056,v+.107,.143),(u,-1.029,v,.064-.03*k)]),.066)
    return a

def path():

    if breed=='brit':
        pts=[(-.07,.531,.912,.207),(-.391,.838,1.019,.19),(-.681,.973,1.23,.173),(-.816,.996,1.536,.163),(-.788,.967,1.795,.156),(-.665,.897,1.951,.141)]
    if breed=='rag':
        pts=[(-.051,.575,.946,.179),(-.409,.904,.986,.176+.06*k),(-.785,1.033,1.17,.197+.119*k),
                   (-1.018,1.072,1.489+.192*k,.214+.185*k),(-1.038,1.047,1.826+.357*k,.209+.205*k),
                   (-.925,1.026,2.004+.508*k,.173+.174*k),(-.766+.143*k,.967,2.12+.505*k,.147+.151*k),
                   (-.672+.301*k,.903,2.137+.491*k,.115+.048*k),(-.609+.394*k,.904,2.104+.471*k,.076)]

    if breed=='coon':
        pts=[(-.148,.72,1.052,.23),(-.376,1.058,1.20,.214),(-.646,1.291,1.473,.229),
             (-.743,1.37,1.791,.262),(-.722,1.394,2.136,.283),(-.732,1.401,2.443,.267),(-.859,1.357,2.666,.214),
             (-.987,1.326,2.779,.164),(-1.101,1.244,2.832,.092)]

    if breed=='aby':
        pts=[(-.055,.72,.963,.163+.035*k),(-.36,1.024,1.014+.107*k,.154+.027*k),
            (-.773,1.159,1.185+.1*k,.141+.023*k),(-.991-.121*k,1.193,1.419+.201*k,.14+.019*k),
            (-1.046-.082*k,1.205,1.739+.269*k,.127+.021*k),(-.936+.09*k,1.129,2.05+.27*k,.118+.016*k),
            (-.734+.151*k,1.079,2.224+.466*k,.112+.013*k),(-.632-.008*k,1.033,2.348+.609*k,.096+.011*k)]

    elif breed in tails: pts=tails[breed]
    return np.array(pts,dtype='f')

def smooth(a,b,x):
    t = np.clip((x-a)/(b-a),0,1)
    return t*t*(3-2*t)

def pose(i,x,y,z):
    # Slots are shared with cat_sprite.gd. Rise poses are reversible.
    portrait = i == 28
    walk = 15 <= i < 23
    sleep = i in (5,6)
    pet = 11 <= i < 15
    groom = 7 <= i < 11
    turn = 23 <= i <= 27
    # One-shot actions. Stretch and head tilts play backwards to settle.
    stretch = [.15,.38,.62,.86,1.][i-29] if 29<=i<34 else 0.
    peek = [.48,1.,-.42,-.89][i-34] if 34<=i<38 else 0.
    chase = 38<=i<50
    jump = 50<=i<56
    spin = (i-37)/13 if chase else 0.
    spring = min(1., sin(spin*pi)*2.3)
    rise = (i-22)/6 if turn else float(walk or jump)+.9*spring+.78*stretch
    idle = 1-rise
    sit = 0. if portrait else idle
    phase = (i-15)/8 if walk else (spin*2 if chase else 0.)
    theta = tau*phase
    sway = [0, .48, .06, -.5, -.34][i] if i < 5 else 0.
    rub = [.08,.51,1,.68][i-11] if pet else 0.
    lick = [.2,1,.58,.86][i-7] if groom else 0.
    bounce = -.048*cos(2*theta-.65) if walk else .0
    # Anchored paws. During contact the leg travels linearly opposite the
    # room step. Swing returns on an arc. Right/left contacts are half a
    # cycle apart, with the hind foot leading its ipsilateral forefoot.
    fore = smooth(.12,-.2,y)
    leg = smooth(.93,.275,z)
    lateral = smooth(-.12,.12,x)
    X,Y,Z = x.copy(),y.copy(),z.copy()
    if walk or turn or chase:
        for front, mask in ((True,fore),(False,1-fore)):
            for side,weight in ((1,lateral),(-1,1-lateral)):
                t = (phase + (0 if side==1 else .5) + (0 if front else .28))%1
                arc = max(0, (t-.54)/.46)
                offset = (t-.27) if t<=.54 else .27*cos(pi*arc)
                strength = rise**2 * mask*weight
                Y += strength*leg*offset*1.15
                Z += strength*leg*sin(pi*arc)**2*.171
                X += strength*leg*sin(pi*arc)**2*.028*side
        X += .037*rise*sin(theta)*(1-leg)
        Z += bounce*(1-leg)
    # Settle onto the haunches and tuck the hind feet as the back curves.
    rump = smooth(-.6,.43,y)
    Y += sit*(.34*fore - .23*rump - .32*leg*(1-fore))
    Z -= sit*(.498*rump + .035*fore)*smooth(.08,.94,z)
    X += sit*rump*x*.28
    # Lower the volume where the neck meets the chin to keep it clear of the ears.
    neck = smooth(.13,-.53,y)
    Z -= neck*smooth(1.04,1.9,z)*(.33+.22*lick)
    # Head tilt, raised paw, and a muzzle rub against the paw.
    paw = (1-lateral)*fore*leg
    Z += paw*(.818*lick+.16*rub)
    Y -= paw*(.715*lick+.06*rub)
    X -= paw*.126*lick
    pitch = -8 - 2*idle - 19*rub + 13*lick + 1.35*cos(theta*2)*rise
    tilt = -3.5 + sway*3 - 8*rub + 14*lick + 2*rise*sin(theta)
    yaw = -3*idle - 20*rise + 10*rub - 12*lick + sway*5
    hx = -.085*lick + .04*rise*sin(theta)
    hy = .31*sit - .08*lick
    hz = -.04*idle + .033*rub - .175*lick + .8*bounce
    if stretch:
        # Lower the shoulders between the front paws. Their toes stay on
        # the floor as the front legs reach out and the hips rise.
        Y -= fore * stretch * (.26 + .49*leg)
        Z -= stretch * fore * smooth(.06,.87,z) * .57
        X += fore*leg*stretch*x*.32
        hy -= .335*stretch
        hz -= .835*stretch
        pitch += 12*stretch
        tilt += 4*stretch
        yaw -= 8*stretch
    if peek:
        yaw -= 23*peek
        hx += .19*peek
        tilt += 25*peek
        pitch -= 8*abs(peek)
        hz -= .045*abs(peek)
    if chase:
        # Take a tight playful turn. Curve the body and look back at the
        # tail while the two pairs of feet push off the floor in turn.
        X += spring*(y*y*.38 - .12)
        yaw += spring*67
        tilt -= spring*8
        hx -= .13*spring
        hz += .07*sin(spin*4*pi)**2
        pitch += 8*spring
    if jump:
        # Compress with feet planted, push off the hind paws, then tuck
        # the back legs until the forepaws reach for the landing surface.
        # Translation of the whole animal is ballistic in room_cats.gd.
        squat, slope, reach, tuck, trail, lift, nod = [
            (.18,  .04, .04, .00, .00, .00,  5),
            (.39,  .08, .10, .00, .00, .00, 10),
            (.06,  .31, .30, .00, .25, .35, 14),
            (.02,  .13, .32, .49, .08, .30,  4),
            (.03, -.19, .33, .37, .00, .02, -7),
            (.30, -.12, .14, .15, .00, .00, -5),
        ][i-50]
        weight = smooth(.02,.85,z)
        Z += (-squat - slope * np.clip(y*1.6,-1,1))*weight
        Z += leg*(fore*lift + (1-fore)*tuck)
        Y += leg*((1-fore)*(trail - .65*tuck) - fore*reach)
        Y += weight*fore*(.10*squat - .22*reach)
        hy += .10*squat - .22*reach
        hz += -squat + slope*.85
        pitch -= nod
        yaw -= 4
    if portrait:
        hy,hz,pitch = 0,0,-4
    if sleep:
        # A loaf pose. Keep the paw contact plane, bring the chin down.
        Z = np.maximum(0, .57*z-.121*smooth(.0,.7,z)) - smooth(1.1,1.8,z)*neck*.33
        Y = y*.74 + .025
        X = x*1.11
        hx,hy,hz = -.05,-.038,-.956+.026*(i-5)
        pitch,tilt,yaw = -11,-17,-12

    az = -9 - 44*rise
    if chase:
        az = -9 - 360*spin
    if peek:
        az = -9 - 6*peek
    if turn:
        az = [-4,-11,-23,-35,-46][i-23]
    if portrait:
        az = -26
        yaw = -10
    el = 12 if portrait else 17

    return (np.column_stack((X,Y,np.maximum(0,Z))), (hx,hy,hz), (pitch,tilt,yaw),
            az,el,1 if portrait else rise,theta,sway)

# Body type, face width, trunk length, leg length, plume weight.
# Order follows GameState.BREEDS. The family sets the underlying silhouette;
# the remaining dimensions distinguish related breeds without changing rigs.
MODELS = [
    ('brit',1,1,1,1),('mau',1.04,.92,.92,1.22),('lion',.98,.98,.94,.70),
    ('rag',1,1,1,1),('brit',.97,1.06,1.05,1.14),('brit',1.025,1,.98,1.1),
    ('coon',1,1,1,1),('mau',.94,1.08,1.03,1.10),('norse',.94,.98,.94,.84),
    ('siam',1,1,1,1),('mau',1.02,.96,.96,1.12),('aby',1.03,.95,.94,1.14),
    ('lion',1,1,1,1),('mau',1.09,.95,.93,1.21),('siam',1.01,1.03,1.04,1.18),
    ('norse',1,1,1,1),('chin',1.05,.94,.93,.97),('rag',.94,.98,.99,.94),
    ('aby',1,1,1,1),('siam',1.08,1.01,.97,1.22),('chin',.98,1.02,1.02,.88),
    ('sib',1,1,1,1),('norse',.90,.98,.94,1.04),('lion',.92,1.06,1.09,.86),
    ('lion',.97,1.09,1.06,.96),('mau',1,1,1,1),('sib',1.025,1.02,.98,.94),
    ('brit',1.02,1.14,1.12,1.15),('sib',.91,.97,1.03,.85),('chin',1,1,1,1)
]


def rotation(angles):
    x,y,z=map(radians,angles)
    return (np.array([[cos(z),-sin(z),0],[sin(z),cos(z),0],[0,0,1]]) @
            np.array([[cos(y),0,sin(y)],[0,1,0],[-sin(y),0,cos(y)]]) @
            np.array([[1,0,0],[0,cos(x),-sin(x)],[0,sin(x),cos(x)]])).astype('f')


def tube_mesh(line, count=16):
    # Transport the circular sections along the tail, capping the tip with a dome.
    pts=line[:,:3]
    tangent=np.gradient(pts,axis=0)
    tangent/=np.maximum(1e-6,np.linalg.norm(tangent,axis=1,keepdims=True))
    a=np.cross(tangent,[.19,1.,-.2])
    a/=np.maximum(1e-6,np.linalg.norm(a,axis=1,keepdims=True))
    b=np.cross(tangent,a)
    t=np.arange(count)[:,None]*tau/count
    delta=a[:,None]*np.cos(t)+b[:,None]*np.sin(t)
    mesh=pts[:,None]+line[:,None,3:]*delta
    for angle in [.43,.83,1.21,pi/2]:
        cap=pts[-1]+line[-1,3]*(tangent[-1]*sin(angle)+delta[-1]*cos(angle))
        mesh=np.concatenate([mesh,cap[None]])
    return mesh.reshape(-1,3).astype('f')


def init(index):
    global breed,k,q
    n,r=divmod(index,5)
    breed,width,length,height,volume=MODELS[n]
    q,k=r+1,r/4.
    head,torso,bib=skull,barrel,ruff
    if breed in specs:
        if breed=='aby':
            specs['aby']=((.731-.047*k,.581,.532,2.14),(.429,2.103,.253+.084*k,.548+.235*k,2.639+.246*k,.092),(1.064-.082*k,.975+.218*k,.956+.119*k),orig[3])
        head,torso,bib=skull_variant,body_variant,bib_variant
    if breed=='rag':
        head,bib=taper_rag,big_ruff
        def torso(x,y,z):
            a=trunk(x/(1.021+.116*k),y/(.967+.148*k),z*1.053)
            return join(a,el(x,y,z,0,.04,.928,.552+.152*k,.902+.115*k,.535+.092*k),.145)
    pivot={'brit':(.22,-.277,-3.5,-10), 'coon':(-.016,-.032,-3.5,-10),
           'rag':(.157-.097*k,-.131+.065*k,-3,-10),'aby':(.154-.152*k,-.106+.164*k,-4,-11)}
    hy,hz,tilt,turn=pivot[breed] if breed in pivot else specs[breed][3]
    hy-=(length-1)*.79
    hz+=(height-1)*1.41
    meshes=[]; tris=[]; rest=[]
    def add(v,f,layer,posed):
        tris.append(f+sum(map(len,rest)))
        rest.append(v+np.array([layer,2,0],dtype='f'))
        meshes.append(posed)
    def build(name,fn,lo,hi,step):
        for a in (1.,.947,.90,.85,.82):
            try:
                return contour(name,fn,lo,hi,step*a)
            except ValueError:
                continue
        raise ValueError((name,index))
    long=breed in ('coon','rag') or breed in feathers
    delta=k-.5
    custom=breed in ('rag','aby')
    slender=breed in ('mau','siam')
    v,f=build('Body | Chest to tail',torso,(-1.21,-1.81,-.28),(1.21,1.68,2.42),.048)
    barrel_width=1 if custom else 1+delta*(-.115 if slender else .153)
    add(v,f,1.1,v*np.array([barrel_width,length,height],dtype='f'))
    v,f=build('head',head,(-1.23,-1.84,1.01),(1.23,-.08,3.25),.031)
    p=v-np.array([0,-.85,1.83],dtype='f')
    p*=np.array([.965*width,.954,1],dtype='f')
    if not custom:
        ear=smooth(2.14,2.76,v[:,2])
        cheek=1-smooth(1.68,2.20,v[:,2])
        p[:,0]*=1+delta*((-.077 if slender else .12)*cheek+(.15 if slender else .04)*ear)
        p[:,2]+=delta*(ear*(.23 if slender or breed in ('norse','coon') else -.085)-cheek*.065)
    add(v,f,4,p)
    if long:
        v,f=build('bib',bib,(-1.21,-1.78,.185),(1.21,-.13,2.126),.038)
        p=v.copy()
        if not custom:
            p[:,0]*=1+delta*.33
            p[:,2]+=delta*.31*(p[:,2]-1.39)
        p[:,2]*=height
        p[:,1]*=length
        add(v,f,10,p)
    line=path()
    def sample(pts):
        return np.array(interp([[i,*p] for i,p in enumerate(pts)],np.linspace(0,len(pts)-1,25,dtype='f'))).T
    stand=sample(line)
    v=tube_mesh(stand)
    u=np.linspace(0,1,len(stand),dtype='f')
    stand[:,1]*=length
    stand[:,3]*=volume*(1 if custom else 1+delta*(.34 if long else .195))
    if not custom:
        stand[:,2]+=delta*.32*u
    curled=sample([(-.24,.39,.45,.17),(-.68,.238,.26,.17),(-.986,.04,.2,.18),
                   (-1.094,-.36,.22,.181),(-1.013,-.69,.235,.17),(-.795,-.90,.25,.15),(-.526,-1.03,.284,.123)])
    curled[:,3]=stand[:,3]*.91
    curled[:,2]=np.maximum(curled[:,2],curled[:,3]+.014)
    if not long:
        curled[:,0]*=.91
        curled[:,1]*=.79
    j=np.arange(len(v)-16,dtype='i')
    l=(j+1)%16+(j//16)*16
    f=np.vstack([np.stack([j,l,l+16],1),np.stack([j,l+16,j+16],1)])
    add(v,f,7,None)
    faces=np.concatenate(tris)
    source=np.concatenate(rest)
    def frame(i, idle=0):
        # The room's stationary cat uses the same planted-paw rig as the
        # large portrait. Only its projection and resting gaze differ.
        room_stance=i==56
        body,offset,angles,az,el,rise,theta,sway=pose(28 if room_stance else i,*meshes[0].T)
        hx,dy,dz=offset
        if i in (5,6) and hz<-.2: dz+=.12
        if i==28 or room_stance:
            if room_stance:
                az,el=-48,17
            # One seamless eight-sample cycle. All channels return to the
            # neutral pose together, but the head leads the rib cage and
            # the tail describes its own arc instead of rocking in unison.
            phase=tau*idle/8
            s,c=sin(phase),1-cos(phase)
            gaze=.82*s+.18*c
            breath=.012*s+.007*c
            body[:,2]+=breath*smooth(.49,1.2,body[:,2])
            hx-=.017*gaze
            dz+=breath
            angles=(-4-.6*c,tilt-1.6*s+.5*c,turn-3.4*gaze-(7 if room_stance else 0))
        cap=meshes[1]@rotation(angles).T+np.array([hx,-.85+hy+dy,1.83+hz+dz],dtype='f')
        vertices=[body,cap]
        if long:
            chest=meshes[2].copy()
            chest[:,1]+=dy*.91+.07
            chest[:,2]=np.maximum(.03,chest[:,2]+dz*.76*smooth(.04,.94,chest[:,2]))
            vertices.append(chest)
        curve=stand*rise+curled*(1-rise)
        curve[:,0]+=.09*u*(rise*sin(theta)+sway)
        if idle:
            # A small bend that increases toward the plume, leaving
            # the point of attachment on the lower back fixed.
            curve[:,0]-=(.135*s-.047*c)*u**2
            curve[:,1]-=(.039*s+.036*c)*u**2
            curve[:,2]-=.029*c*u**2
        if i in (5,6): curve[:,1]-=.235*u
        if 50<=i<=55: curve[:,2]-=u*[.081,.16,.35,.65,.41,.13][i-50]
        vertices.append(tube_mesh(curve))
        az,el=map(radians,(az,el))
        camera=np.array([[cos(az),sin(az),0],[sin(az)*sin(el),-cos(az)*sin(el),-cos(el)],
                         [sin(az)*cos(el),-cos(az)*cos(el),sin(el)]],dtype='f')
        return np.concatenate(vertices)@camera.T
    return frame,faces,source

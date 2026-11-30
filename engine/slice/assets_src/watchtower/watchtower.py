"""Old Watchtower. Origin: tower base centre; blocked entrance: +X.

Primary volumes were checked as an undecorated blockout before the dressed pass.
All parts are closed, deterministic meshes, collected in the single root node.
"""
import math
import random
import bmesh
from mathutils import Vector

BLOCKOUT = False

# Side, horizontal interval, surviving wall height. The south breach is a
# two-metre-wide bite open to the crown; no lintel bridges the missing wall.
PROFILES = {
    "east": [(-2.5, -1.35, 10.2), (-1.35, -.45, 9.35),
             (-.45, .25, 11.5), (.25, 2.5, 12.3)],
    "west": [(-2.5, -1.4, 9.6), (-1.4, -.5, 9.05),
             (-.5, .55, 9.15), (.55, 1.45, 9.25), (1.45, 2.5, 9.9)],
    "north": [(-2.5, -1.5, 9.6), (-1.5, -.65, 8.05),
              (-.65, .7, 8.25), (.7, 1.2, 11.4), (1.2, 2.5, 12.3)],
    "south": [(-2.5, -1.5, 9.6), (-1.5, -1.28, 6.25),
              (-1.28, -.65, 6.0), (-.65, .25, 6.12),
              (.25, .75, 6.35), (.75, .96, 9.4),
              (.96, 1.6, 9.7), (1.6, 2.5, 10.2)],
}

SLIT_U = {"south":1.22,"north":1.12,"west":-.4,"east":0}

COLLISION = [
    ("east wall", (.48, 4.15, 9.15), (2.02, 0, 4.575)),
    ("west wall", (.48, 4.15, 9.0), (-2.05, 0, 4.5)),
    ("north wall below rear notch", (4.15, .48, 7.85), (0, 2.05, 3.925)),
    ("south wall below breach", (4.15, .48, 5.85), (0, -2.12, 2.925)),
    ("blocked entrance", (.75, 1.2, 1.65), (2.15, 0, .825)),
]


def watchtower_ruin(L):
    m = L.Model("watchtower_ruin", seed=9110)
    r = random.Random(9110)

    def paint(tone, moss=False):
        base = L.shade(tone, r.uniform(.92, 1.08))
        def painter(co, n, rr):
            c = base
            if .15 < abs(n.z) < .9:
                c = L.shade(c, 1.045)  # worn chamfers, not illumination
            if moss and n.z > .7:
                c = L.mix(c, "moss", .78)
            return L.shade(c, 1 - .15 * max(0, 1 - co.z / .28))
        return painter

    def add(bm, mat="stone", moss=False, tone="rock"):
        m.add(m.root, bm, mat, L.flat("rock") if BLOCKOUT else paint(tone, moss))

    def point(side, u, v, z):
        # Batter is applied to both shells, preserving .8 m wall thickness.
        radial = 2.5 - .3 * z / 13 + v
        u *= (2.5 - .3 * z / 13) / 2.5
        return {"east": (radial, u, z), "west": (-radial, u, z),
                "north": (u, radial, z), "south": (u, -radial, z)}[side]

    def panel(side, u0, u1, z0, z1, depth=.8, proud=0, mat="stone", moss=False,
              reveal=None, clean=False):
        bm = L.box((u1-u0, depth, z1-z0), bevel=0,
                   jitter=0 if BLOCKOUT or clean else min(.008,(z1-z0)*.08),rng=r)
        if not BLOCKOUT and not clean:
            # Dress the two outer bed edges; the closed inner shell is plain.
            edges=[e for e in bm.edges if all(v.co.y > 0 for v in e.verts)
                   and abs(e.verts[0].co.x-e.verts[1].co.x) > (u1-u0)*.5]
            bmesh.ops.bevel(bm,geom=edges,offset=min(.025,(z1-z0)*.2),
                            segments=1,affect="EDGES",clamp_overlap=True)
        for v in bm.verts:
            u = v.co.x + (u0+u1)/2
            z = v.co.z+(z0+z1)/2
            if reveal:
                centre, edge, sign = reveal
                if abs(u-edge) < .0001:
                    # Actual metres at each battered elevation: .35 outside,
                    # .15 inside, with a continuous solid splayed jamb.
                    half_width = .075 + .10*(v.co.y/depth+.5)
                    u = centre + sign*half_width/((2.5-.3*z/13)/2.5)
            v.co = point(side, u, v.co.y-depth/2+proud, z)
        bm.normal_update()
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        add(bm, mat, moss)

    def subtract_rect(rect, hole):
        a,b,c,d = rect
        e,f,g,h = hole
        e,f,g,h = max(a,e),min(b,f),max(c,g),min(d,h)
        if e >= f or g >= h:
            return [rect]
        return [q for q in [(a,e,c,d),(f,b,c,d),(e,f,c,g),(e,f,h,d)]
                if q[1]-q[0] > .001 and q[3]-q[2] > .001]

    def divisions(a, b, low, high):
        """Unequal courses/blocks without an oversized last block."""
        span=b-a
        count=max(1, round(span/r.uniform((low+high)*.47,(low+high)*.53)))
        count=max(math.ceil(span/high), min(count, max(1,math.floor(span/low))))
        points=[a]
        for left in range(count-1,0,-1):
            remaining=b-points[-1]
            step=r.uniform(max(low,remaining-left*high),min(high,remaining-left*low))
            points.append(points[-1]+step)
        return points+[b]

    # Stage 1: battered, hollow structural mass with true holes. Rows vary in
    # height and are staggered; no continuous painted mortar stripes.
    for side, profile in PROFILES.items():
        slit_u = SLIT_U[side]
        slits = [(slit_u-.175/((2.5-.3*z/13)/2.5),
                  slit_u+.175/((2.5-.3*z/13)/2.5),z-.45,z+.45) for z in (4,8)]
        holes = list(slits)
        if side == "east":
            holes += [(-.6,.6,0,2.2)]
        common_top=min(p[2] for p in profile)
        sections=[(-2.5,2.5,0,common_top)]
        sections += [(a,b,common_top,top) for a,b,top in profile if top>common_top]
        for a,b,bottom,top in sections:
            anchors=sorted({bottom,top}|{z for hole in holes for z in hole[2:]
                                        if bottom<z<top})
            zs=[bottom]
            for lo,hi in zip(anchors,anchors[1:]):
                zs.extend(divisions(lo,hi,.25,.40)[1:])
            for j,(z0,z1) in enumerate(zip(zs,zs[1:])):
                # Independent lengths every course, .4-.9 m after batter.
                k=(2.5-.3*((z0+z1)/2)/13)/2.5
                us=divisions(a,b,.4/k,.9/k)
                for u0,u1 in zip(us,us[1:]):
                    pieces = [(u0,u1,z0,z1)]
                    for hole in holes:
                        pieces = [q for p in pieces for q in subtract_rect(p,hole)]
                    for p in pieces:
                        # Slight overlap beds the closed stones together; no coplanar seams.
                        aa,bb,cc,dd = p
                        reveal=None
                        clean=False
                        for e,f,g,h in slits:
                            if cc<h and dd>g:
                                if abs(bb-e)<.0001: reveal=(slit_u,bb,-1)
                                if abs(aa-f)<.0001: reveal=(slit_u,aa,1)
                            if aa<=f and bb>=e and cc<=h and dd>=g:
                                clean=True
                        sill=any(abs(dd-hole[2])<.0001 for hole in holes)
                        head=any(abs(cc-hole[3])<.0001 for hole in holes)
                        panel(side, aa,bb,cc if head else max(0,cc-.012),
                              dd if sill or dd==top else dd+.008,
                              proud=0 if BLOCKOUT else r.uniform(-.022,.028),
                              moss=dd == top and bottom>0,reveal=reveal,clean=clean)

    # Two .7 m merlons at the surviving +X/+Y crown, separated by a notch.
    for a,b in ((.35,1.1),(1.6,2.4)):
        panel("east",a,b,12.26,13,mat="stone",moss=True)

    # Round arch: extruded masonry spandrels follow a 12-segment semicircle.
    # The clear aperture is 1.2 m wide and reaches 2.2 m above the ground.
    for i in range(12):
        t0,t1 = math.pi*i/12, math.pi*(i+1)/12
        u0,u1 = .6*math.cos(t1)+.002, .6*math.cos(t0)-.002
        z0,z1 = 1.6+.6*math.sin(t1), 1.6+.6*math.sin(t0)
        poly = [(u0,z0),(u1,z1),(u1,2.24),(u0,2.24)]
        bm = L.prism(poly,-.8,.025)
        for v in bm.verts:
            u,z,d = v.co
            v.co = point("east",u,d,z)
        bm.normal_update()
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        add(bm)

    # Rubble closure present even in the blockout.
    for row,(width,z,h) in enumerate(((1.36,.28,.56),(1.23,.79,.58),(.95,1.3,.54),(.52,1.66,.31))):
        for j in range(2):
            bm = L.box((.95,width/2+.045,h),bevel=.035,
                       jitter=0 if BLOCKOUT else .025,rng=r)
            L.xform(bm,at=(2.12, (j-.5)*width/2, z),rot=L.euler(z=(j*2-1)*7))
            add(bm,"stone_plain",tone="rock_warm")

    if not BLOCKOUT:
        # Loose, embedded crown stones break the large squared stair steps.
        for side,profile in PROFILES.items():
            for a,b,top in profile:
                for j in range(max(1,round((b-a)/.46))):
                    u=a+(j+.5)*(b-a)/max(1,round((b-a)/.46))
                    bm=L.faceted_rock((.56,.74,r.uniform(.34,.5)),
                                      seed=r.randrange(100000),subdiv=2,rough=.12,cuts=7)
                    for v in bm.verts:
                        v.co=point(side,u+v.co.x,v.co.y-.38,top-.1+v.co.z)
                    bm.normal_update()
                    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
                    add(bm,"stone",moss=True)
        # Stage 2: alternating long / short ashlar quoins every .6 m.
        for sx,sy,top in ((1,1,12.3),(1,-1,10.2),(-1,1,9.6),(-1,-1,9.6)):
            for j in range(round(top/.6)):
                z0=j*.6
                h=min(.61,top-z0)
                if h < .1: continue
                lengths = (.99,.63) if j%2 else (.63,.99)
                bm=L.box((*lengths,h),bevel=.035,jitter=.017,rng=r)
                for v in bm.verts:
                    z=v.co.z+z0+h/2
                    outer=2.5-.3*z/13+.045
                    v.co=Vector((sx*(outer-lengths[0]/2)+v.co.x,
                                 sy*(outer-lengths[1]/2)+v.co.y,z))
                add(bm,"stone_plain",moss=z0+h>=top-.03,tone="rock_warm")

        # Projecting string course survives on the masonry, broken at breach.
        for side in PROFILES:
            for j in range(7):
                a=-2.5+j*5/7; b=a+5/7+.025
                if side=="south" and a < .96 and b > -1.5: continue
                panel(side,a,b,6.86+r.uniform(-.025,.025),7.13,
                      depth=.94,proud=.16,mat="stone_plain",moss=True)

        # Chunky voussoirs frame the blocked arch, embedded into the spandrel.
        for i in range(11):
            a,b=math.pi*i/11,math.pi*(i+1)/11+.006
            poly=[(.6*math.cos(a),1.6+.6*math.sin(a)),
                  (.9*math.cos(a),1.6+.9*math.sin(a)),
                  (.9*math.cos(b),1.6+.9*math.sin(b)),
                  (.6*math.cos(b),1.6+.6*math.sin(b))]
            bm=L.prism(poly,-.17,.12)
            for v in bm.verts:
                u,z,d=v.co; v.co=point("east",u,d,z)
            bm.normal_update()
            bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
            add(bm,"stone_plain",tone="rock_warm")
        for sy in (-1,1):
            for j in range(3):
                panel("east",sy*.75-.15,sy*.75+.15,j*.54,(j+1)*.54,
                      depth=.28,proud=.1,mat="stone_plain")

        # Stage 3: twelve tumbled masonry blocks, .3-.7 m before burial.
        # Largest stones are half-sunk; buried undersides are cut and capped
        # at -2 cm to keep the building's ground bounds within the pipeline.
        # Exposed tops stay <= .30 m, preserving walk-over collision intent.
        rubble=[(-3.0,-1.7),(-3.6,-.6),(-4.3,.4),(-3.1,1.35),
                (-4.6,-1.25),(-3.9,-2.25),(-2.75,-2.65),(-1.65,-3.0),
                (-.55,-3.4),(.5,-2.95),(-1.45,-4.35),(-3.0,-3.65)]
        for i,(x,y) in enumerate(rubble):
            size=(.7,.58,.52) if i in (0,8) else (r.uniform(.4,.65),r.uniform(.35,.55),r.uniform(.30,.44))
            bm=L.box(size,bevel=.035,jitter=.023,rng=r)
            L.xform(bm,rot=L.euler(x=r.uniform(-27,27),y=r.uniform(-24,24),z=r.uniform(0,360)))
            bottom=min(v.co.z for v in bm.verts)
            top=max(v.co.z for v in bm.verts)
            height=.30 if i in (0,8) else r.uniform(.23,.29)
            L.xform(bm,at=(x,y,min(-bottom,height-top)))
            cut=bmesh.ops.bisect_plane(bm,geom=list(bm.verts)+list(bm.edges)+list(bm.faces),
                                      dist=.00001,plane_co=(0,0,-.02),plane_no=(0,0,1),
                                      clear_inner=True,clear_outer=False)
            border=[e for e in cut['geom_cut'] if isinstance(e,bmesh.types.BMEdge) and e.is_boundary]
            bmesh.ops.holes_fill(bm,edges=border,sides=0)
            bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
            add(bm,"stone_plain",moss=i%4==0,tone="rock_warm" if i%3==0 else "rock")

        def timber(size,at,rot,mat="wood",tone="wood_grey",ground=False):
            bm=L.box(size,bevel=.025,jitter=.012,rng=r)
            L.xform(bm,rot=rot,at=at)
            if ground:
                dz=min(v.co.z for v in bm.verts)
                L.xform(bm,at=(0,0,-dz))
            m.add(m.root,bm,mat,L.wood_paint(tone,worn="wood_grey",base_dark=.12,z1=.25))
        # A rotted slab leans forward out of the rubble; uneven planks touch
        # the buried cross-batten, which touches the stone heap.
        for j in range(3):
            timber((.12,.23,1.47+r.uniform(-.1,.08)),(2.68,-.24+j*.24,.78),
                   L.euler(y=-17,z=-7))
        timber((.17,.82,.13),(2.57,0,1.0),L.euler(z=-7))
        timber((2.15,.25,.23),(-2.2,-3.0,.12),L.euler(z=-24),ground=True)
        for x,y,rz in ((1.5,.8,0),(-1.5,.6,0),(.8,1.5,90)):
            timber((.75,.27,.27),(x,y,6.0),L.euler(y=-6,z=rz),"wood_dark","wood_dark")

    for label,size,at in COLLISION:
        m.bounds_vs(label,size,at)
    m.bounds_vs("previous approved bounds",(7.787,7.115,13.030),(-.9335,-1.0005,6.493))
    m.bounds_vs("revision measured asset size",(7.908,7.179,13.029),(-.983,-1.0405,6.4935))
    # Arrow slit probes start inside and exit the appropriate shell.
    for side in PROFILES:
        u=SLIT_U[side]
        direction={"east":(1,0,0),"west":(-1,0,0),"north":(0,1,0),"south":(0,-1,0)}[side]
        for z in (4,8):
            m.probe(side+" slit "+str(z),point(side,u,-.95,z),direction,None)
            for dx,dz in ((-.073,-.448),(.073,-.448),(-.073,.448),(.073,.448)):
                zz=z+dz
                uu=u+dx/((2.5-.3*zz/13)/2.5)
                m.probe(f"{side} slit {z} clear corner {dx},{dz}",
                        point(side,uu,-.95,zz),direction,None)
    m.probe("breach open above broken sill",(-.7,-1.2,8.5),(0,-1,0),None)
    m.probe("sky through south breach",(-1,0,9.4),(0,-1,0),None)
    m.probe("sky beyond north broken crown",(-1,0,9.4),(0,1,0),None)
    for z in (6.65,8,9.95):
        for x in (-1.15,-.25,.58):
            m.probe(f"broad breach {x},{z}",(x,-1.2,z),(0,-1,0),None)
    for x in (-1.1,-.45,.4):
        m.probe(f"sky right through tower {x}",(x,-3,8.6),(0,1,0),None)
    m.view("far_150",(100,-111.803,1.7),(0,0,6.5),50)
    m.view("side_150",(0,-150,1.7),(0,0,6.5),50)
    m.view("road_40",(24,-32,1.7),(0,0,6.2),50)
    m.view("breach_40",(-24,-32,1.7),(0,0,6.0),50)
    return m


MODELS = {"watchtower_ruin": watchtower_ruin}

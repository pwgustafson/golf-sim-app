import math, random
BALL_D_M = 0.04267
class Frame:
    def __init__(s,w,h,data,t): s.w=w; s.h=h; s.data=data; s.t=t
    def at(s,x,y): return s.data[y*s.w+x]

class Detector:
    def __init__(s, target_dir=-1):
        s.dir=target_dir; s.bright_delta=35; s.impact_thr=22.0; s.settle_thr=8.0
        s.search_len_d=45; s.up_d=18; s.down_d=2; s.max_track=0.25; s.no_ball_timeout=0.25
        s.state='needsBall'; s.pending=None; s.events=[]
    def set_ball(s, nx, ny): s.pending=(nx,ny)
    def emit(s,e): s.events.append(e)
    def measure_ball(s,f,cx,cy):
        win=40
        x0=max(0,cx-win); x1=min(f.w,cx+win+1); y0=max(0,cy-win); y1=min(f.h,cy+win+1)
        # ring background
        ring=[]
        for a in range(0,360,15):
            rx=int(cx+30*math.cos(math.radians(a))); ry=int(cy+30*math.sin(math.radians(a)))
            if 0<=rx<f.w and 0<=ry<f.h: ring.append(f.at(rx,ry))
        ring.sort(); bg=ring[len(ring)//2] if ring else 0
        # brightest near tap
        best=0;bx=cx;by=cy
        for y in range(max(0,cy-6),min(f.h,cy+7)):
            for x in range(max(0,cx-6),min(f.w,cx+7)):
                v=f.at(x,y)
                if v>best: best=v;bx=x;by=y
        thr=(best+bg)/2
        if best-bg<25: return None
        seen=set(); st=[(bx,by)]; seen.add((bx,by)); n=0; sx=0; sy=0
        while st:
            x,y=st.pop(); n+=1; sx+=x; sy+=y
            if n>20000: break
            for nx,ny in ((x+1,y),(x-1,y),(x,y+1),(x,y-1)):
                if x0<=nx<x1 and y0<=ny<y1 and (nx,ny) not in seen and f.at(nx,ny)>thr:
                    seen.add((nx,ny)); st.append((nx,ny))
        if n<12: return None
        return sx/n, sy/n, math.sqrt(n/math.pi)
    def rects(s,f):
        d=2*s.r
        bx,by=s.bx,s.by
        if s.dir<0: sx0=bx-s.search_len_d*d; sx1=bx-0.5*d
        else: sx0=bx+0.5*d; sx1=bx+s.search_len_d*d
        sr=[int(max(0,sx0)),int(max(0,by-s.up_d*d)),int(min(f.w,sx1)),int(min(f.h,by+s.down_d*d))]
        pr=[int(max(0,bx-1.5*s.r)),int(max(0,by-1.5*s.r)),int(min(f.w,bx+1.5*s.r+1)),int(min(f.h,by+1.5*s.r+1))]
        u=[min(sr[0],pr[0]),min(sr[1],pr[1]),max(sr[2],pr[2]),max(sr[3],pr[3])]
        return sr,pr,u
    def copy(s,f,r):
        return [f.at(x,y) for y in range(r[1],r[3]) for x in range(r[0],r[2])]
    def ref_at(s,x,y): return s.ref[(y-s.u[1])*(s.u[2]-s.u[0])+(x-s.u[0])]
    def patch_diff(s,f,ref_fn):
        rr=(0.8*s.r)**2; tot=0;n=0
        for y in range(s.pr[1],s.pr[3]):
            for x in range(s.pr[0],s.pr[2]):
                if (x-s.bx)**2+(y-s.by)**2<=rr:
                    tot+=abs(f.at(x,y)-ref_fn(x,y)); n+=1
        return tot/max(n,1)
    def process(s,f):
        if s.pending:
            nx,ny=s.pending; s.pending=None
            m=s.measure_ball(f,int(nx*f.w),int(ny*f.h))
            if m is None: s.emit(('error','no ball at tap')); s.state='needsBall'; return
            s.bx,s.by,s.r=m; s.sr,s.pr,s.u=s.rects(f)
            s.ref=s.copy(f,s.u); s.ball_ref=s.ref; s.stable=0; s.state='settling'
            s.ball_luma=s.mean_ball(f)
            s.emit(('ball',s.r)); return
        st=s.state
        if st=='needsBall': return
        if st in ('settling','waitingForBall'):
            dd=s.patch_diff(f,s.ref_at)  # vs ball-present reference
            if dd<s.settle_thr: s.stable+=1
            else: s.stable=0
            if s.stable>=60:
                s.ref=s.copy(f,s.u); s.ball_luma=s.mean_ball(f); s.state='armed'; s.emit(('status','armed'))
            return
        if st=='armed':
            dd=s.patch_diff(f,s.ref_at)
            if dd>s.impact_thr:
                s.state='tracking'; s.trig_t=f.t; s.pts=[]; s.misses=0; s.emit(('status','tracking'))
            return
        if st=='tracking':
            s.track(f); return
        if st=='cooldown':
            if f.t>=s.cool_until: s.state='waitingForBall'; s.stable=0
    def mean_ball(s,f):
        rr=(0.6*s.r)**2; tot=0;n=0
        for y in range(s.pr[1],s.pr[3]):
            for x in range(s.pr[0],s.pr[2]):
                if (x-s.bx)**2+(y-s.by)**2<=rr: tot+=f.at(x,y); n+=1
        return tot/max(n,1)
    def candidates(s,f):
        d=2*s.r; cell=max(4,int(round(d)))
        sr=s.sr; gw=(sr[2]-sr[0]+cell-1)//cell; gh=(sr[3]-sr[1]+cell-1)//cell
        cnt=[0]*(gw*gh); sxs=[0]*(gw*gh); sys_=[0]*(gw*gh)
        minl=max(60,s.ball_luma*0.55); ex=(2*s.r)**2
        for y in range(sr[1],sr[3],2):
            for x in range(sr[0],sr[2],2):
                v=f.at(x,y)
                if v>=minl and v-s.ref_at(x,y)>=s.bright_delta:
                    if (x-s.bx)**2+(y-s.by)**2<ex: continue
                    i=((y-sr[1])//cell)*gw+(x-sr[0])//cell
                    cnt[i]+=1; sxs[i]+=x; sys_[i]+=y
        exp=math.pi*s.r*s.r/4
        out=[]
        for gy in range(gh):
            for gx in range(gw):
                i=gy*gw+gx; c=cnt[i]
                if c==0: continue
                ismax=True; tc=0;tx=0;ty=0
                for oy in (-1,0,1):
                    for ox in (-1,0,1):
                        X=gx+ox;Y=gy+oy
                        if 0<=X<gw and 0<=Y<gh:
                            j=Y*gw+X
                            if cnt[j]>c or (cnt[j]==c and j<i): ismax=False
                            tc+=cnt[j]; tx+=sxs[j]; ty+=sys_[j]
                if ismax and tc>=max(3,0.25*exp) and tc<=6*exp:
                    out.append((tx/tc,ty/tc,tc))
        return out
    def track(s,f):
        d=2*s.r; el=f.t-s.trig_t
        cands=s.candidates(f)
        pick=None
        ahead=lambda p: s.dir*(p[0]-s.bx)
        if not s.pts:
            ok=[c for c in cands if ahead(c)>0.5*d and abs(c[1]-s.by) < 0.6*ahead(c)+2*d]
            if ok: pick=max(ok,key=ahead)
        elif len(s.pts)==1:
            p1=s.pts[0]; dx=p1[1]-s.bx; dy=p1[2]-s.by; L=math.hypot(dx,dy) or 1
            best=None
            for c in cands:
                if s.dir*(c[0]-p1[1])<0.5*d: continue
                perp=abs((c[0]-s.bx)*dy-(c[1]-s.by)*dx)/L
                if perp<3*d and (best is None or perp<best[0]): best=(perp,c)
            if best: pick=best[1]
        else:
            vx,vy,x0,y0,t0=s.fit_px()
            px=x0+vx*(f.t-t0); py=y0+vy*(f.t-t0)
            step=math.hypot(vx,vy)/240
            gate=max(3*d,0.6*step)
            best=None
            for c in cands:
                e=math.hypot(c[0]-px,c[1]-py)
                if e<gate and (best is None or e<best[0]): best=(e,c)
            if best:
                c=best[1]; prev=s.pts[-1]
                if s.dir*(c[0]-prev[1]) < 0.25*abs(vx)*(f.t-prev[0]): pick=None; s.misses=99
                else: pick=c
        if pick:
            s.pts.append((f.t,pick[0],pick[1],pick[2])); s.misses=0
        elif s.pts: s.misses+=1
        done=False
        if len(s.pts)>=12 or s.misses>=2 or el>s.max_track: done=True
        if not s.pts and el>s.no_ball_timeout: done=True
        if done:
            if len(s.pts)>=3: s.emit(('shot',list(s.pts),s.r))
            else: s.emit(('noball',len(s.pts)))
            s.state='cooldown'; s.cool_until=f.t+1.0
    def fit_px(s):
        n=len(s.pts); t0=s.pts[0][0]
        ts=[p[0]-t0 for p in s.pts]; xs=[p[1] for p in s.pts]; ys=[p[2] for p in s.pts]
        mt=sum(ts)/n; mx=sum(xs)/n; my=sum(ys)/n
        stt=sum((t-mt)**2 for t in ts) or 1e-9
        vx=sum((t-mt)*(x-mx) for t,x in zip(ts,xs))/stt; vy=sum((t-mt)*(y-my) for t,y in zip(ts,ys))/stt
        return vx,vy,mx-vx*mt,my-vy*mt,t0

def fit(pts, r, dir_):
    n=len(pts); t0=pts[0][0]
    ts=[p[0]-t0 for p in pts]; xs=[p[1] for p in pts]; ys=[p[2] for p in pts]
    mt=sum(ts)/n; mx=sum(xs)/n; my=sum(ys)/n
    stt=sum((t-mt)**2 for t in ts)
    vx=sum((t-mt)*(x-mx) for t,x in zip(ts,xs))/stt; vy=sum((t-mt)*(y-my) for t,y in zip(ts,ys))/stt
    ppm=2*r/BALL_D_M
    speed=math.hypot(vx,vy)/ppm; la=math.degrees(math.atan2(-vy, dir_*vx))
    res=math.sqrt(sum((x-(mx+vx*(t-mt)))**2+(y-(my+vy*(t-mt)))**2 for t,x,y in zip(ts,xs,ys))/n)
    return speed, la, res

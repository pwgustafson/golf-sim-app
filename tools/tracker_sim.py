import math, random, sys
from tracker_prototype import *
def run(speed=58.0, la=13.0, r=8.0, W=1280, H=720, dir_=-1, seed=1, club=True, leg=True, dropped=()):
    random.seed(seed)
    bg=[70+random.randint(-6,6) for _ in range(W*H)]
    # static light-ish leg stripe behind ball, ahead in target dir
    bx,by=int(W*(0.75 if dir_<0 else 0.25)),int(H*0.65)
    if leg:
        for y in range(int(H*0.2),by-20):
            for x in range(bx-60,bx-30): bg[y*W+x]=150
    ppm=2*r/BALL_D_M; fps=240
    det=Detector(dir_)
    def frame(t, ball=None, clubx=None):
        d=bg[:]
        if clubx is not None:
            for y in range(by-15,by+10):
                for x in range(int(clubx)-12,int(clubx)+12):
                    if 0<=x<W: d[y*W+x]=25
        if ball:
            cx,cy,vx,vy=ball
            smear=math.hypot(vx,vy)*0.0005
            lum=225 if smear<1 else 70+(225-70)*min(1,2*r/(2*r+smear))
            ux,uy=(vx/(math.hypot(vx,vy) or 1),vy/(math.hypot(vx,vy) or 1))
            for y in range(int(cy-r-smear),int(cy+r+smear)+1):
                for x in range(int(cx-r-smear),int(cx+r+smear)+1):
                    if not(0<=x<W and 0<=y<H): continue
                    # distance to segment
                    px,py=x-cx,y-cy; s_=max(-smear/2,min(smear/2,px*ux+py*uy))
                    if (px-s_*ux)**2+(py-s_*uy)**2<=r*r: d[y*W+x]=int(lum)
        return Frame(W,H,d,t)
    t=0.0; k=0
    def tick():
        nonlocal t,k
        t+=1/fps+random.uniform(-2e-5,2e-5); k+=1
        return t
    f=frame(t,(bx,by,0,0)); det.set_ball(bx/W+0.003,by/H-0.004); det.process(f)
    for i in range(80): det.process(frame(tick(),(bx,by,0,0)))
    assert det.state=='armed', det.state
    # downswing: club approaching from the side opposite target
    for i in range(3):
        det.process(frame(tick(),(bx,by,0,0), bx - dir_*(3-i)*40 if club else None))
    timp=t
    vx=dir_*speed*math.cos(math.radians(la))*ppm; vy=-speed*math.sin(math.radians(la))*ppm
    for i in range(40):
        tt=tick()
        if i in dropped: continue
        dt=tt-timp
        cx=bx+vx*dt; cy=by+vy*dt
        net = dt>2.5/speed
        ball=(cx,cy,vx,vy) if not net else (bx+vx*(2.5/speed)-dir_*20, by+vy*(2.5/speed), 0,0)
        det.process(frame(tt,ball, bx+dir_*0.7*speed*dt*ppm if club else None))
        if any(e[0] in('shot','noball') for e in det.events): break
    for e in det.events:
        if e[0]=='shot':
            sp,a,res=fit(e[1],e[2],dir_); return sp,a,res,len(e[1]),e[2]
        if e[0]=='noball': return ('noball',e)
    return ('none',det.state,det.events)
if __name__=='__main__':
    for args in [dict(),dict(speed=40,la=20),dict(speed=67,la=10),dict(dir_=1),dict(r=12,speed=58),dict(dropped=(2,)),dict(club=False,leg=False)]:
        print(args, run(**args))

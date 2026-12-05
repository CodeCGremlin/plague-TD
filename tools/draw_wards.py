"""Paint the fixed ground under the destructible roofs, in material-cell coordinates."""
from pathlib import Path
import math
import random
from PIL import Image, ImageDraw, ImageFilter
import numpy as np

rng = random.Random(9327)
W, H = 768, 512
canvas = Image.new("RGB", (W, H))
draw = ImageDraw.Draw(canvas)
for y in range(H):
    for x in range(W):
        patch = math.sin(x/32 + math.cos(y/17))*5 + math.cos(y/29)*5
        n = int(patch) + rng.randrange(8)
        draw.point((x,y), (66+n, 69+n, 58+n))

# Continuously connected paved lanes laid over garden soil.
paths = [
    (33, [(0,187),(105,188),(182,218),(245,263),(332,256),(438,254),(532,259),(715,256),(767,256)]),
    (19, [(12,183),(105,133),(194,126),(291,152),(420,160),(555,149),(673,186),(715,256)]),
    (19, [(48,194),(101,260),(166,307),(280,322),(392,303),(496,326),(620,313),(715,256)]),
    (12, [(42,60),(168,91),(263,76),(376,103),(502,84),(681,104),(736,126)]),
    (15, [(52,403),(170,371),(273,391),(394,374),(479,405),(629,372),(730,391)]),
    (10, [(89,67),(126,130),(111,206),(153,282),(133,382),(174,477)]),
    (12, [(265,35),(242,93),(279,156),(260,240),(276,331),(248,408),(276,475)]),
    (11, [(429,39),(452,99),(423,174),(429,252),(430,308),(411,388),(441,470)]),
    (12, [(616,40),(585,91),(607,157),(574,237),(592,316),(562,384),(589,465)])]
# Continue the through streets past the district limits along their last tangent.
for _, points in paths[3:]:
    for i,j in [(0,1),(-1,-2)]:
        x,y=points[i]
        dx,dy=x-points[j][0],y-points[j][1]
        points.insert(0 if i==0 else len(points), (x+dx*12,y+dy*12))

mask = Image.new("L",(W,H))
street = ImageDraw.Draw(mask)
for width,points in paths:
    street.line(points,fill=1,width=width+4,joint="curve")
for width,points in paths:
    street.line(points,fill=2,width=width,joint="curve")
for cx,cy,r in [(429,254,42),(715,256,31),(24,188,21)]:
    street.ellipse((cx-r,cy-r,cx+r,cy+r),fill=2,outline=1,width=2)
for y in range(H):
    for x in range(W):
        road=mask.getpixel((x,y))
        if road:
            seam = y%4==0 or (x+3*(y//4))%9==0
            n=rng.randrange(8) + (10 if road==1 else 0) - (12 if seam else 0)
            draw.point((x,y),(91+n,92+n,84+n))
for cx,cy,r in [(429,254,31),(715,256,24)]:
    for radius in (r,r-3):
        draw.ellipse((cx-radius,cy-radius,cx+radius,cy+radius),outline=(157,140,102))
    for dx,dy in [(1,0),(-1,0),(0,-1),(0,1)]:
        draw.polygon([(cx+dx*r,cy+dy*r),(cx-dy*4,cy+dx*4),(cx+dy*4,cy-dx*4)],fill=(164,147,107))
for _ in range(1800):
    x,y=rng.randrange(6,W-6),rng.randrange(6,H-6)
    if mask.getpixel((x,y)): continue
    draw.line((x,y,x+2,y+1),fill=(67,89,66))
    if rng.random()<0.12: draw.point((x+1,y+2),fill=(153,142,94))
# Small copses at the outer edge frame the playable streets.
for cx,cy in [(26,35),(104,452),(325,454),(714,449),(744,63),(366,26),(31,320)]:
    for _ in range(22):
        x,y=cx+rng.randint(-18,18),cy+rng.randint(-13,13)
        if mask.getpixel((x,y)): continue
        r=rng.randint(3,7)
        draw.ellipse((x-r+1,y-r-2,x+r+2,y+r),fill=(30,46,43))
        draw.ellipse((x-r,y-r,x+r,y+r),fill=(48,76+r,61),outline=(38,64,52))
        draw.arc((x-r,y-r,x+r,y+r),90,170,fill=(78,104,71),width=2)
root = Path(__file__).resolve().parents[1]
(root/"assets"/"wards.rgb").write_bytes(canvas.tobytes())

# Offer whole footprints along each frontage. A failed fit leaves a courtyard.
lots = random.Random(402)
blocked = np.asarray(mask.filter(ImageFilter.MaxFilter(3))).copy() != 0
blocked[170:209,10:38] = True
lines = []
occupied = 0
def place(cx,cy,w,h,angle):
    global occupied
    c,s=math.cos(angle),math.sin(angle)
    hw,hh=w/2,h/2
    rx,ry=abs(c)*hw+abs(s)*hh,abs(s)*hw+abs(c)*hh
    x0,y0=math.floor(cx-rx)-1,math.floor(cy-ry)-1
    x1,y1=math.ceil(cx+rx)+2,math.ceil(cy+ry)+2
    if x0<0 or y0<0 or x1>W or y1>H or blocked[round(cy),round(cx)]:
        return False
    yy,xx=np.ogrid[y0:y1,x0:x1]
    u=(xx-cx)*c+(yy-cy)*s
    v=(yy-cy)*c-(xx-cx)*s
    roof=(abs(u)<=hw)&(abs(v)<=hh)
    area=blocked[y0:y1,x0:x1]
    if np.any(roof & area):
        return False
    # One-cell eaves leave narrow seams between neighbours.
    padded=np.pad(roof,1)
    for oy in range(3):
        for ox in range(3):
            area |= padded[oy:oy+roof.shape[0], ox:ox+roof.shape[1]]
    runs=[]
    for row, pixels in enumerate(roof):
        xs=np.flatnonzero(pixels)
        if xs.size:
            runs.append(f"{2*(x0+xs[0])},{2*(y0+row)},{2*(x0+xs[-1]+1)},{2*(y0+row+1)}")
    occupied+=int(roof.sum())
    lines.append(f"{cx:.2f} {cy:.2f} {w} {h} {angle:.5f}|"+' '.join(runs))
    return True

segments=[]
for width,points in paths:
    for (ax,ay),(bx,by) in zip(points,points[1:]):
        length=math.hypot(bx-ax,by-ay)
        c,s=(bx-ax)/length,(by-ay)/length
        angle=math.atan2(s,c)
        segments.append((ax,ay,c,s,length,angle))
for depth in (0,20,40,60):
    for width,points in paths:
        for (ax,ay),(bx,by) in zip(points,points[1:]):
            length=math.hypot(bx-ax,by-ay)
            c,s=(bx-ax)/length,(by-ay)/length
            angle=math.atan2(s,c)
            for side in (-1,1):
                t=1
                while t<length:
                    w,h=lots.randint(16,26),lots.randint(14,18)
                    setback=width/2+3+h/2+depth
                    cx=ax+(t+w/2)*c-side*s*setback
                    cy=ay+(t+w/2)*s+side*c*setback
                    t+=w+2 if place(cx,cy,w,h,angle) else 2

# Interior houses follow the nearest street, including on the backs of blocks.
sites=[(x,y) for y in range(7,H-7,4) for x in range(7,W-7,4)]
lots.shuffle(sites)
for w,h in [(22,17),(16,13),(12,10),(10,9)]:
    for x,y in sites:
        if blocked[y,x]: continue
        best=math.inf
        for ax,ay,c,s,length,angle in segments:
            t=max(0,min(length,(x-ax)*c+(y-ay)*s))
            d=(x-ax-c*t)**2+(y-ay-s*t)**2
            if d<best: best,heading=d,angle
        place(x,y,w,h,heading)

print("roof coverage", occupied/(W*H))
(root/"game"/"lots.lua").write_text("-- Generated by tools/draw_wards.py\nreturn [[\n"+"\n".join(lines)+"\n]]\n")
print(len(lines), "whole houses;", occupied, "material cells")


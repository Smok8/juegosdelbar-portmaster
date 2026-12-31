#!/usr/bin/env python3
"""Portada propia de Diana electrónica (sin assets externos)."""
from PIL import Image, ImageDraw, ImageFont
import math, os
W,H=640,480
img=Image.new("RGB",(W,H),(22,26,40)); d=ImageDraw.Draw(img,"RGBA")
bold="/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
sans="/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
ORDER=[20,1,18,4,13,6,10,15,2,17,3,19,7,16,8,11,14,9,12,5]
cx,cy,R=320,252,158
# Marco máquina
d.rounded_rectangle([92,52,548,452],28,fill=(38,42,58),outline=(235,190,80),width=5)
for x in (130,510):
    d.ellipse([x-13,72,x+13,98],fill=(235,76,71),outline=(255,255,255),width=2)
d.ellipse([cx-R-16,cy-R-16,cx+R+16,cy+R+16],fill=(18,18,22),outline=(220,220,220),width=3)
def wedge(r0,r1,i,col):
    a0=math.degrees(math.atan2(0,-1)) # placeholder
    start=-90+i*18-9; end=start+18
    d.pieslice([cx-r1,cy-r1,cx+r1,cy+r1],start,end,fill=col)
    if r0>0:
        # recorta centro con color de fondo del anillo interior posterior
        pass
# Dibujo por anillos de fuera a dentro
rings=[(1.0,(200,45,45),(45,160,80)),(.94,None,None),(.62,(200,45,45),(45,160,80)),(.53,None,None)]
for rr,cred,cgreen in rings:
    for i in range(20):
        if cred is None:
            col=(238,224,196) if i%2==0 else (28,28,34)
        else:
            col=cred if i%2==0 else cgreen
        start=-90+i*18-9
        d.pieslice([cx-R*rr,cy-R*rr,cx+R*rr,cy+R*rr],start,start+18,fill=col)
# re-dibujar singles entre triple y bull
for i in range(20):
    col=(238,224,196) if i%2==0 else (28,28,34)
    start=-90+i*18-9
    d.pieslice([cx-R*.53,cy-R*.53,cx+R*.53,cy+R*.53],start,start+18,fill=col)
for rr in (1.0,.94,.62,.53,.16,.07):
    d.ellipse([cx-R*rr,cy-R*rr,cx+R*rr,cy+R*rr],outline=(180,180,180),width=1)
d.ellipse([cx-R*.16,cy-R*.16,cx+R*.16,cy+R*.16],fill=(45,160,80),outline=(220,220,220),width=2)
d.ellipse([cx-R*.07,cy-R*.07,cx+R*.07,cy+R*.07],fill=(200,45,45),outline=(220,220,220),width=2)
fnum=ImageFont.truetype(bold,19)
for i,n in enumerate(ORDER):
    a=math.radians(-90+i*18); x,y=cx+math.cos(a)*(R+2),cy+math.sin(a)*(R+2)
    # números dentro del marco negro, pequeños
    x,y=cx+math.cos(a)*(R+13),cy+math.sin(a)*(R+13)
    d.text((x,y),str(n),font=ImageFont.truetype(bold,15),fill=(255,255,255),anchor="mm",stroke_width=2,stroke_fill=(0,0,0))
# Dardo clavado en triple 20 aprox
tx,ty=cx,cy-R*.575
d.line([tx,ty,tx+118,ty+92],fill=(210,215,225),width=7)
d.polygon([(tx+118,ty+92),(tx+168,ty+78),(tx+142,ty+122)],fill=(235,76,71),outline=(255,255,255))
d.polygon([(tx+118,ty+92),(tx+150,ty+132),(tx+104,ty+128)],fill=(64,140,242),outline=(255,255,255))
d.ellipse([tx-6,ty-6,tx+6,ty+6],fill=(255,220,80),outline=(0,0,0),width=2)
title=ImageFont.truetype(bold,54); sub=ImageFont.truetype(sans,22)
d.text((320,8),"DIANA",font=title,fill=(255,255,255),anchor="ma",stroke_width=2,stroke_fill=(20,20,24))
d.text((320,448),"301 · Cricket · Shanghai · 1-4 jugadores",font=sub,fill=(255,255,255),anchor="ma",stroke_width=1,stroke_fill=(20,20,24))
out=os.path.join(os.path.dirname(os.path.abspath(__file__)),"cover.png")
img.save(out); print(out,img.size)

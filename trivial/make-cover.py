#!/usr/bin/env python3
"""Portada propia de Trivial (sin assets externos)."""
from PIL import Image, ImageDraw, ImageFont
import math
W,H=640,480
img=Image.new("RGB",(W,H),(24,28,44)); d=ImageDraw.Draw(img,"RGBA")
bold="/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
sans="/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
CATS=[(51,115,242),(242,191,51),(166,89,217),(64,191,102),(242,128,51),(235,89,140)]
# Tapete
d.ellipse([70,40,570,540],fill=(26,74,58),outline=(240,235,220),width=4)
cx,cy,R=320,240,168
for i in range(36):
    a=math.radians(i*10-90); x,y=cx+math.cos(a)*R,cy+math.sin(a)*R
    if i%6==0: col,r=CATS[i//6],21
    elif i%6==3: col,r=(242,240,230),16
    else: col,r=CATS[(i+i//6)%6],16
    d.ellipse([x-r,y-r,x+r,y+r],fill=col,outline=(20,20,24),width=2)
    if i%6==0:
        f=ImageFont.truetype(bold,20); d.text((x-7,y-12),"★",font=f,fill=(255,255,255))
# Quesito central
for i in range(6):
    d.pieslice([cx-58,cy-58,cx+58,cy+58],i*60-90,(i+1)*60-90,fill=CATS[i],outline=(24,28,44),width=3)
d.ellipse([cx-22,cy-22,cx+22,cy+22],fill=(24,28,44),outline=(255,255,255),width=2)
# Peones
for (x,y,col) in [(cx+R,cy,(235,76,71)),(cx,cy-R,(64,140,242)),(cx-R,cy,(76,204,102))]:
    d.ellipse([x-13,y-13,x+13,y+13],fill=col,outline=(255,255,255),width=3)
# Dado
dx,dy,s=520,356,64
d.rounded_rectangle([dx,dy,dx+s,dy+s],12,fill=(247,245,237),outline=(20,20,24),width=2)
for qx,qy in [(.25,.25),(.75,.25),(.5,.5),(.25,.75),(.75,.75)]:
    d.ellipse([dx+qx*s-6,dy+qy*s-6,dx+qx*s+6,dy+qy*s+6],fill=(30,30,36))
title=ImageFont.truetype(bold,58); sub=ImageFont.truetype(sans,23)
d.text((320,18),"TRIVIAL",font=title,fill=(255,255,255),anchor="ma",
       stroke_width=2,stroke_fill=(20,20,24))
d.text((320,438),"Preguntas · quesitos · 1-4 jugadores",font=sub,
       fill=(255,255,255),anchor="ma",stroke_width=1,stroke_fill=(20,20,24))
img.save("cover.png"); print("cover.png",img.size)

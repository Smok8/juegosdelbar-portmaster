from PIL import Image, ImageDraw, ImageFont
import os
W,H=640,480
img=Image.new('RGB',(W,H),(33,23,18)); d=ImageDraw.Draw(img)
def font(sz,bold=True):
    paths=['/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf','/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf']
    return ImageFont.truetype(paths[0] if bold else paths[1],sz)
d.rounded_rectangle([58,18,582,462],18,fill=(140,26,31))
d.rounded_rectangle([66,26,574,454],14,fill=(237,224,194))
d.rounded_rectangle([82,38,558,102],10,fill=(41,26,71))
for i in range(24):
    c=(255,204,64) if i%2==0 else (115,82,38)
    x=94+i*19.6
    d.ellipse([x-4,42,x+4,50],fill=c); d.ellipse([x-4,90,x+4,98],fill=c)
d.text((320,70),'MINI GUAY',font=font(44),fill=(255,217,77),anchor='mm')
# visores con manzana, campana, BAR
for r in range(3):
    x=108+r*148
    d.rounded_rectangle([x-8,116,x+124,248],12,fill=(64,56,51))
    d.rounded_rectangle([x,124,x+116,240],8,fill=(250,245,230))
    d.rectangle([x,179,x+116,182],fill=(217,38,46))
# manzana
d.ellipse([128,150,172,214],fill=(217,38,46)); d.ellipse([152,150,196,214],fill=(217,38,46))
d.rectangle([160,132,166,152],fill=(89,51,26)); d.ellipse([166,128,196,144],fill=(64,166,64))
# campana
d.polygon([(286,206),(300,150),(320,138),(340,150),(354,206)],fill=(242,191,38))
d.rectangle([282,204,358,214],fill=(242,191,38)); d.ellipse([312,214,328,230],fill=(242,191,38))
# BAR
d.rounded_rectangle([430,152,530,212],8,fill=(31,31,41))
d.text((480,182),'BAR',font=font(36),fill=(255,217,64),anchor='mm')
d.rounded_rectangle([82,268,558,340],10,fill=(41,26,71))
d.text((320,304),'TRAGAPERRAS',font=font(40),fill=(255,255,255),anchor='mm')
for i,label in enumerate(['A TIRAR','X APUESTA','Y DOBLE','B COBRAR']):
    x=92+i*118
    d.rounded_rectangle([x,356,x+104,396],8,fill=(204,38,46))
    d.text((x+52,376),label,font=font(15),fill=(255,255,255),anchor='mm')
d.rounded_rectangle([150,412,490,436],8,fill=(89,89,97))
for i in range(10):
    x=185+i*30; d.ellipse([x-9,415,x+9,433],fill=(242,204,64))
img.save(os.path.expanduser('~/workspace/miniguay/cover.png'))
print('cover ok')

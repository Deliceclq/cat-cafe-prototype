"""Colour Blender rest-coordinate passes and pack Godot's existing cat atlases.
Requires NumPy, SciPy, and Pillow. Run after render.py, with the same frame folder.
"""
from pathlib import Path
import sys
import numpy as np
from scipy import ndimage
from PIL import Image, ImageDraw, ImageFilter, ImageOps

# Same order as Cat.COATS and cat_roster/regions.gd.
COATS = {
    # coat, ink, accent, iris
    'brit':   ('78869a','333645','515e71','ffd158'),
    'rag':    ('f4dfc9','392a29','594443','82d9ff'),
    'orange': ('f99a39','43261a','d16624','ffdc67'),
    'calico': ('fff4db','2a2021','2d2528','ffcc50'),
    'siam':   ('e0bd92','2a2026','463336','78dfee'),
    'tux':    ('101014','0a090d','09090d','ffc33e'),
    'coon':   ('935b45','312024','58372f','ffcf65'),
    'gold':   ('ffcb70','613a24','e5953b','bce179'),
    'silver': ('e1e6eb','3e4c5e','8a9aaf','62d7a7'),
    'bengal': ('dc9552','402021','61332a','aadd76'),
    'tortie': ('463943','1e191d','bc6036','f5b43c'),
    'lion':   ('fffaf1','7b6a63','d6c1ad','74c9ee'),
    'van':    ('fff3da','64332b','c15430','f9bb54')
}

def rgb(code):
    return np.frombuffer(bytes.fromhex(code),dtype='uint8')

def paint(i,mask,xyz):
    # Keep all patterns on rest coordinates. Only the visible, nontransparent
    # samples are coloured, including occlusions by moving legs and ears.
    h,w = mask.shape
    ypix,xpix = np.nonzero(mask)
    x,y,z = xyz[mask].astype('f').T
    head = x>2.5
    x = x-1-3*head
    y = y-2
    ax = np.abs(x)
    front = head & (y<-.97)
    body = ~head
    tail = body & (z>1.32) & (y>.66)
    u = ax-.267
    v = z-1.82
    lens = np.hypot(u/.136,v/.145)
    ears = head & (z>2.237+.46*(.43-ax))
    # Use the model silhouette as-is. Keep the internal cheek crease.
    scale = w/200
    edge = np.zeros_like(mask)
    edge[ypix,xpix] = head
    cheek = ndimage.distance_transform_edt(edge)[mask]
    crease = head & (cheek<scale*1.15) & (z<1.915)
    foot = body & (z<.17)
    bib = body & (y<-.71) & (z>.77+ax*.92) & (ax<.32)
    blaze = front & (z<1.61+.48*np.exp(-(ax/.162)**1.4))
    puff = front & (z<1.596-.25*ax**2)
    chin = front & (z<1.52-.1*ax)
    stripe = front & (np.hypot((ax-.098*(z-2.02)-.182)/.054,(z-2.29)/.211)<1)
    stripe |= front & (np.hypot(ax/.052,(z-2.264)/.228)<1)
    stripe |= body & (z>1.08) & (y<.52) & (y>-.39) & (np.cos((y-.19*z)*17)>.38+(1.29-z)*2.36)
    stripe |= tail & (np.cos((z-1.29)*15)>.05)
    shadow = (body & ~tail & (z<.65+.18*x-.09*y)) | (head & (z<1.52))
    for name,palette in COATS.items():
        main,ink,dark,iris = map(rgb,palette)
        white = rgb('fff7e8')
        c = np.broadcast_to(main,(len(x),3)).copy()
        if name=='tux':
            # Keep the black silhouette, with a small bib identifying the coat.
            c[body] = dark
            c[bib & (z>1.233+ax*1.35)] = white
        elif name=='brit':
            c[tail & stripe] = dark
            c[foot | bib | puff] = rgb('b9c6d1')
        elif name in ('orange','gold','coon'):
            c[stripe] = dark
            c[bib | puff | foot] = white if name=='orange' else rgb('ffdfac')
            if name=='coon':
                c[ears | (tail & (z>2.25))] = dark
                c[bib | chin] = rgb('f7dab2')
        elif name in ('rag','siam'):
            point = (front & ((x/.552)**2 + ((z-1.82)/.43)**2 < 1))
            c[ears | tail | point] = dark
            if name=='rag':
                c[blaze | foot | bib] = white
                c[body & (((y-.566)/.46)**2+((z-1.45)/.5)**2<1) & ~tail] = rgb('b59a84')
            else:
                c[body & (z<.36)] = dark
                c[chin] = rgb('a77b62')
        elif name=='calico':
            ginger = rgb('f08e39')
            c[(head & (x<-.04-.54*(z-2.12)) & (z>1.7-.15*ax)) | tail] = dark
            c[head & (x>.09+.26*(2.22-z)) & (z>1.68)] = ginger
            c[blaze] = white
            c[body & (y>.04) & (z>.84+.13*np.cos(y*6)) & ~tail] = ginger
            c[body & (x<-.12) & (((y+.54)/.41)**2+((z-.83)/.444)**2<1)] = dark
            c[tail & (z>1.65) & (z<2.06)] = ginger
        elif name=='silver':
            c[ears | (tail & (z>2.14))] = dark
            c[stripe] = rgb('aab7c6')
            c[foot | bib | chin | (front & (z<1.72))] = rgb('fffdf4')
        elif name=='bengal':
            c[foot | bib | puff] = rgb('ffda9c')
            # Paired rosettes in staggered rows, anchored on both flanks.
            dy = ((y + np.where(z>.9,.1,.28)) % .435 - .218)
            dz = (z-.04) % .373 - .187
            spot = (dy/.158)**2 + ((dz+.26*dy)/.132)**2
            flank = body & ~tail & (ax>.33) & (z>.49) & (z<1.35)
            c[flank & (spot<1.)] = dark
            c[flank & (spot<.35)] = rgb('ae592a')
            c[ears | (stripe & (tail | head)) | (tail & (z>2.32))] = dark
            c[front & (ax>.465) & (abs(z-1.75-.26*ax)<.033)] = dark
        elif name=='tortie':
            # Broken copper patches on a warm charcoal coat.
            patch = np.sin(7*x+2*y+4*z)+.8*np.cos(7*y-5*z)+.6*np.sin(9*z-4*x)
            c[patch>.38] = dark
            c[(patch>1.12) | (head & (x>.14) & (z>2.22))] = rgb('f7ad56')
            c[foot & (x<0)] = rgb('ffcc8f')
            c[front & (x<-.03) & (z>1.64) & (z<2.04)] = main
        elif name=='lion':
            c[ears] = rgb('eed5cd')
            c[foot | bib | chin] = rgb('ffffff')
            c[tail & (z>2.18)] = rgb('ece5dd')
            c[shadow] = rgb('e4e0df')
        elif name=='van':
            c[tail | (head & (z>1.91+.22*ax) & (ax>.071+.04*np.cos(12*z)))] = dark
            c[tail & stripe] = rgb('f28d4a')
            c[foot | bib | chin] = white
            c[body & ~tail & (z>1.32) & (y>.17)] = dark
        c[shadow] = (c[shadow].astype('f')*[.97,.96,.95]).astype('uint8')
        c[crease] = rgb('454047') if name=='tux' else (.69*c[crease]+.31*ink)
        if i in (4,5,6,8,9,10,12,13,14,31,32,33):
            # Face-space arcs hug the cheeks even as the head tips back.
            arc = (.05 if 11<=i<15 else -.045)*(1-(u/.122)**2)
            lid = front & (np.abs(v-arc)<.023) & (np.abs(u)<.124)
            c[lid] = np.where(c[lid].mean(axis=1,keepdims=True)<105,iris,ink)
        else:
            c[front & (lens<1.205)] = ink
            c[front & (lens<1.097) & (lens>.75)] = iris
            if name=='lion':
                c[front & (x>0) & (lens<1.097) & (lens>.75)] = rgb('f3b436')
            if name!='tux':
                c[front & (lens<.75)] = rgb('211c1e')
        image = np.zeros((h,w,4),dtype='uint8')
        image[ypix,xpix,3] = 255
        image[ypix,xpix,:3] = c
        im = Image.fromarray(image)
        if i == 28:
            # Keep the portrait framing identical to the previous art.
            crop=ImageOps.expand(im.crop(im.getbbox()),border=round(3*scale))
            crop.thumbnail((625,625),Image.Resampling.LANCZOS)
            im=Image.new('RGBA',(651,660))
            shade=Image.new('L',im.size)
            ImageDraw.Draw(shade).ellipse((104,559,554,637),fill=61)
            im.paste((72,43,33,255),(0,0,651,660),shade.filter(ImageFilter.GaussianBlur(14)))
            im.alpha_composite(crop,((651-crop.width)//2,631-crop.height))
        else:
            l,t,r,b=im.getbbox()
            assert min(l,t,w-r,h-b)>scale*2, (i,im.getbbox())
            im=im.resize((200,184),Image.Resampling.BOX)
        yield im

def main(frames,dest):
    dest.mkdir(parents=True,exist_ok=True)
    count = len(COATS)
    roster = Image.new('RGBA',(4*659+8,4*668+8))
    # Two coats per row for the five-frame get-up transitions.
    stand = Image.new('RGBA',(2000,((count+1)//2)*184))
    # 23 ordinary, 5 stretches, 4 tilts, 12 chase and 6 jump poses.
    # Keep two complete coats together on each streamed page.
    cells = count * 50
    sheets = [Image.new('RGBA',(2000,((min(100,cells-k)+9)//10)*184))
              for k in range(0,cells,100)]
    regions = ['# Generated by scripts/art/sumi/pack.py', 'extends RefCounted', '', 'const REGIONS := {']
    for i in range(56):
        with np.load(frames/('pose%02d.npz'%i)) as a:
            for j,img in enumerate(paint(i,a['alpha'],a['xyz'])):
                if i==28:
                    x,y=8+j%4*659,8+j//4*668
                    roster.paste(img,(x,y))
                    regions.append(f'\t"{list(COATS)[j]}": Rect2({x}, {y}, 651, 660),')
                elif 23<=i<28:
                    stand.paste(img,((j%2*5+i-23)*200,j//2*184))
                else:
                    k=j*50+(i if i<23 else i-6)
                    sheets[k//100].paste(img,(k%10*200,k%100//10*184))
    (dest/'regions.gd').write_text('\n'.join(regions+['}', '']),encoding='utf-8')
    for name,img in [('roster',roster),('stand',stand)]+[(f'movement-{k}',sheet) for k,sheet in enumerate(sheets)]:
        img.save(dest/(name+'.png'),optimize=True)
        print(name, img.size,flush=True)

if __name__ == '__main__':
    main(Path(sys.argv[1]),Path(sys.argv[2]) if len(sys.argv)>2 else
         Path(__file__).resolve().parents[3]/'godot-game/assets/ui/cat_roster')

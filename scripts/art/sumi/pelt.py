"""Breed palettes and markings in model space. Applies equally to all actions."""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from conformation import MODELS


def color(h):
    return np.frombuffer(bytes.fromhex(h),dtype='uint8')


def pigment(start,end,k):
    return np.uint8(np.array(color(start))*(1-k)+np.array(color(end))*k)
paintboxes={
# back   fur tips     socks      iris    pink
'siam':'ecca9e 493438 fde5be 6bccee eeb599',
'lion':'f5ecdf b4a9a1 fffdfa 62cbbb f2aca9',
'norse':'63616a 363340 fff6e4 9ed871 dca295',
'aby':'d57938 723a29 ffd699 82dec2 f9b477',
'sib':'c89b78 744b3e ffe4b9 9fce60 eda889',
'mau':'bac5d3 3f4256 ebf5fa 9ae986 e39f9d',
'chin':'ffebbc d69d60 fff9ec 6bd8b6 fda89c'}
# ear centers, ear angle, width & height, eye half spacing/elevation, dimensions
features={
'siam':(.651,2.479,.58,.121,.21,.287,1.849,.153,.165),
'lion':(.504,2.489,.326,.09,.165,.29,1.873,.153,.17),
'norse':(.555,2.539,.47,.107,.18,.299,1.833,.159,.166),
'aby':(.562,2.519,.43,.145,.24,.307,1.859,.157,.173),
'sib':(.562,2.487,.28,.093,.133,.336,1.872,.167,.173),
'mau':(.531,2.504,.306,.108,.186,.312,1.867,.16,.168),
'chin':(.582,2.441,.36,.107,.14,.335,1.873,.182,.191)}
hexes={'brit': ['8194af','343446','566989','ffcd59','c7d6e4','e0a7a1'],
       'rag': ['f5e0c9','3e3033','584146','82d9ff','fff9ed','e9a794'],
       'coon': ['ac6545','3a2323','613b34','f8d564','ffdfaa','e7a381']}

def detail(b,k,H,T,C,B,x,y,z,ax,F):
    if b=='rag':
        base=pigment('dbc1a7','ffeedd',k)
        seal=pigment('947569','483337',k)
        sand=pigment('c19a81','926859',k)
        white=pigment('f6e8d9','fffcf6',k)
        blue=pigment('9bc4d4','57bdff',k)
        c=np.broadcast_to(base,(len(x),3)).copy()
        c[C|((y<-.62)&(z>1.065)&B)]=white
        c[C&(z<.817+.591*ax+.068*np.cos(16.2*x))]=pigment('edd8c6','f2e3d9',k)
        c[C&(z<.707+.331*ax+.059*np.cos(17*x))]=pigment('ceb5a3','e4cdbf',k)
        c[B&(y>-.151+.212*k+.078*np.sin(7*z))&(z>.913+.174*np.sin(y*4))]=sand
        c[B&(y>.422+.056*k)&(z>1.087+.084*np.cos(y*4))]=seal
        c[B&(z<.184+.164*k+.13*(1-k)*np.sin(x*5+y*4))]=white
        c[T]=seal
        c[T&(z>1.594+.531*k+.092*np.cos(5.71*x))]=pigment('ac8879','6f4d4b',k)
        c[T&(z>1.924+.527*k+.096*np.cos(5.71*x-.697))]=pigment('cda58a','956f60',k)
        c[T&(z>1.978+.328*k)&(x>-.76-.034*k+.055*np.sin(6*z))]=pigment('e1bda1','ffeacb',k)
        c[T&(z>2.012+.35*k)&(x>-.695+.14*k+.05*np.sin(7*z))]=white
        c[H&(z<1.602+.102*ax)]=white
        ear=H&(z>2.304-.498*(ax-.363)+1.56*np.maximum(.351-ax,0)**1.35)
        c[ear]=seal
        c[ear&(np.hypot((ax-.46-.055*k-.374*(z-2.496))/.087,(z-2.482)/.128)<1)&(y<-.926)]=color('e8a795')
        # Deliberately keep both eyes bounded by the same colourpoint mask.
        local=x+.066*(1-k)
        shade=F&(np.hypot((np.abs(local)-.219)/(.349+.031*k),(z-1.926)/(.356+.069*k))<1.)
        c[shade]=seal
        line=x+.068*(1-k)+.032*(1-k)*np.sin(10*z)
        # Higher quality broadens the blaze; the base colour stays inherited.
        dist=np.abs(line)
        blaze=1.608+.038*k+(.343+.292*k)*np.exp(-(dist/(.137+.053*k))**1.553)
        c[F&(z<blaze)]=white
        c[H&(z<blaze)&(ax<.135)&(y<-1.23)]=white
        dx=.284+.014*k;dz=1.85;rx=.15+.005*k;rz=.165+.005*k
    else:
        base=pigment('c68857','e47b29',k)
        seal=pigment('8f5337','522824',k)
        light=pigment('efc294','ffe5a3',k)
        saddle=pigment('b36f47','ac401c',k)
        blue=pigment('a7bf76','83dc96',k)
        c=np.broadcast_to(base,(len(x),3)).copy()
        c[B&(z>1.17-.145*np.cos(y*3))]=saddle
        c[B&(z>1.47-.037*k-.08*np.cos(y*3))]=seal
        c[B&(z<.215+.033*np.cos(x*7))]=saddle
        c[B&(z<.116-.026*np.cos(x*7))]=seal
        c[B&(y<-.521)&(z>.917+.802*ax-.135*k)&(ax<.225+.107*k+.024*np.cos(9*z))]=light
        c[T]=saddle
        c[T&(x<-.707+.071*k)&(z<1.82+.36*k)]=base
        c[T&(z>2.178+.197*k-.134*x)]=seal
        c[T&(z>2.371+.206*k-.087*x)]=pigment('79402c','3e2026',k)
        c[H&(z<1.578+.09*k+.033*np.cos(ax*9))]=light
        c[F&(z>2.113+.035*np.cos(13*x))]=pigment('be7646','c95524',k)
        c[F&((np.hypot(ax/.047,(z-2.412)/(.233+.049*k))<1.)|(np.hypot((ax-.175-.08*(z-2.211))/.035,(z-2.423)/.208)<1.))]=pigment('a66442','7d291c',k)
        c[H&(z>2.148+.628*(.65-ax))]=saddle
        c[H&(z>2.495+.163*k-.313*(ax-.524))]=seal
        long=.156+.099*k
        c[H&(np.hypot((ax-.49-.098*k-(.268+.281*k)*(z-2.477)) /(.111+.024*k),(z-2.397-.107*k)/long)<1)&(y<-.912)]=pigment('f5b284','ffc17c',k)
        c[F&(np.hypot((ax-.562)/.126,(z-1.795-.384*(ax-.445))/.036)<1)]=seal
        c[F&(np.hypot((ax-.565)/.104,(z-1.722-.347*(ax-.445))/.03)<1)]=light
        dx=.30;dz=1.844;rx=.151;rz=.17
    u=ax-dx;v=z-dz
    lens=np.hypot(u/rx,v/rz)
    if b=='aby':
        c[F&(lens<1.385+.065*k)]=light
        c[F&(lens<1.24+.036*k)]=seal
    return c,blue,u,v,lens


def first(b,H,T,C,B,x,y,z,ax,F):
    head,tail,chest,body,face=H,T,C,B,F
    br=b
    main,ink,dark,iris,milk,pink=[color(h) for h in hexes[br]]
    c=np.broadcast_to(main,(len(x),3)).copy()
    foot=body&(z<.207+.043*np.sin(7*x))
    if br=='brit':
        c[head&(z>2.299+.74*(.53-ax))]=color('6c809f')
        ear=(np.hypot((ax-.569-.265*(z-2.417))/.084,(z-2.417)/.098)<1)&(y<-.89)&head
        c[ear]=color('e9b2b1')
        c[(z<1.511+.039*np.cos(6*ax))&face]=color('aabed1')
        c[body&(z>.877+.91*ax)&(y<-.627)&(ax<.369)]=milk
        c[tail&(np.cos((z+.122*ax)*13.8+.05)>.39)&(z>1.05)]=dark
        c[foot]=milk
        c[head&face&(np.hypot(ax/.045,(z-2.419)/.216)<1)]=color('647996')
        c[head&face&(np.hypot((ax-.144-.117*(z-2.34))/.039,(z-2.419)/.17)<1)]=color('647996')
        u=ax-.318;v=z-1.827
        lens=np.hypot(u/.161,v/.169)
    else:
        c[tail]=color('985437')
        c[tail&((np.cos(11.815*z-1.935*x)>.04)|(z>2.789))]=dark
        c[body&(z>1.17)&(y<-.793)]=milk
        c[head&(z>2.345-.356*(ax-.35))&(ax>.142+.13*(z-2.289))]=dark
        c[head&(z>2.749)]=color('422c2c')
        c[head&(y<-.947)&(np.hypot((ax-.478-.38*(z-2.53))/.091,(z-2.529)/.176)<1)]=pink
        c[face&((np.hypot(ax/.059,(z-2.401)/.283)<1)|(np.hypot((ax-.171-.175*(z-2.296))/.045,(z-2.399)/.246)<1))]=dark
        c[head&(y<-1.0)&((np.hypot((ax-.753)/.259,(z-1.86-.342*(ax-.44))/.05)<1)|(np.hypot((ax-.748)/.27,(z-1.737-.09*(ax-.44))/.042)<1))]=dark
        c[head&(z<1.574+ax*.15)]=color('f5bf79')
        c[foot]=color('f5c785')
        c[body&(ax>.444)&(z>.892-.19*np.sin(9*y))&(np.cos((y-.187*z)*13)>.19+(1.204-z)*1.9)]=dark
        c[body&(np.abs(z-.401)<.042)&(ax>.45)]=color('8c4b33')
        c[chest]=color('e79c56')
        c[chest&(z>.641+ax*.987+.091*np.cos(x*15))]=milk
        c[face&(z<1.593-.125*ax**2)]=milk
        u=ax-.304;v=z-1.886
        lens=np.hypot(u/.152,v/.164)
    return c,iris,u,v,lens


def gallery(b,H,T,C,B,x,y,z,ax,F):
    head,tail,chest,body,face=H,T,C,B,F
    main,dark,milk,iris,pink=map(color,paintboxes[b].split())
    ink=color('322534')
    ex,ez,lean,ew,eh,dx,dz,rx,rz=features[b]
    c=np.broadcast_to(main,(len(x),3)).copy()
    c[chest]=milk
    c[body&(y<-.672)&(z>1.164)&(ax<.382)]=milk if b in ('lion','norse','sib','chin') else main
    c[head&(z<1.564+.028*np.cos(x*11))]=milk
    c[body&(z<.209+.057*np.sin(8*x))]=milk
    ear=head&(z>ez-.134-.5*(ax-ex)+1.91*np.maximum(.38-ax,0)**1.25)
    inner=head&(np.hypot((ax-ex-lean*(z-ez))/ew,(z-ez)/eh)<1)&(y<-.883)
    def tabby(width,height=.0):
        return face& ((np.hypot(ax/width,(z-2.398-height)/.261)<1)|(np.hypot((ax-.159-.146*(z-2.287))/(width*.828),(z-2.436-height)/.239)<1))
    def bars(ax,base=.493):
        return head&(y<-1.017)&(ax>base)&((np.hypot((ax-.762)/.263,(z-1.899-.36*(ax-.462))/.048)<1)|(np.hypot((ax-.76)/.239,(z-1.785-.102*(ax-.462))/.041)<1))
    if b=='siam':
        c[tail|ear|(head&(z>2.131+.56*(.669-ax))&(ax>.358))]=dark
        c[face&(np.hypot(ax/.564,(z-1.899)/.385)<1)]=color('634641')
        c[face&(np.hypot(ax/.518,(z-1.812)/.331)<1)]=dark
        c[body&(z<.52-.095*np.cos(8*x))]=color('6d504a')
        c[body&(z<.334-.069*np.cos(8*x))]=dark
        c[body&(z>.791+.928*ax)&(y<-.585)&(ax<.345)]=milk
        c[body&(y>.594)&(z>1.162)]=color('ce9466')
    if b=='lion':
        c[chest&(z<.755+.664*ax-.04*np.cos(17*x))]=color('e7ded9')
        c[head&(z>2.238-.13*ax)]=color('dfd8d5')
        c[ear]=color('d5c8c6')
        c[tail]=color('dfd4d0')
        c[tail&(z>1.812+.13*np.cos(7.6*x))]=main
        c[tail&(z>2.279+.093*np.cos(9*x))]=milk
        c[face&(z>2.23)&(np.hypot((ax-.135)/.075,(z-2.475)/.196)<1)]=color('d6c7c3')
        c[body&(ax>.371)&(z<.42)]=milk
        c[body&(z>.872+.133*np.cos(11*y+.8))]=color('e1d9d7')
    if b=='norse':
        c[ear|tail|(body&(z>.8))]=dark
        c[tail&(z>1.55-.121*np.cos(9.6*x))]=main
        c[tail&(z>2.051-.142*np.cos(9.6*x))]=color('928c91')
        c[tail&(z>2.576-.09*np.cos(8*x))]=milk
        c[head&(z>2.179+.075*np.sin(x*13))]=dark
        c[face&(z<1.624+.573*np.exp(-(ax/.218)**1.4))]=milk
        c[head&(z<1.594+ax*.236)]=milk
        c[face&bars(ax)]=dark
        c[body&(ax>.432)&(z>.97)&(np.cos((y-.22*z)*15)>.44+(1.239-z)*1.84)]=main
        c[chest&(z<.684+.673*ax+.079*np.cos(17*x))]=color('dbcfc2')
        c[body&(z<.319+.045*np.cos(8*x))]=milk
        c[body&(y<-.607)&(z>.78+.77*ax)&(ax<.43)]=milk
    if b=='sib':
        c[ear]=dark
        c[tail&((np.cos(z*11.38+x*1.488)>.091)|(z>2.405))]=dark
        c[tail&(z>2.221)&(x>-.774)]=milk
        c[head&(z<1.625+.137*ax)]=milk
        c[tabby(.064,.015)|bars(ax,.532)]=dark
        c[chest&(z<.728+.51*ax+.086*np.cos(17*x))]=color('e5b689')
        c[body&(ax>.409)&(z>.781-.095*np.sin(y*10.8))&(np.cos((y-.275*z)*12.6)>.2+(1.127-z)*1.737)]=dark
        c[body&(ax>.398)&(np.abs(z-.468-.062*x)<.05)]=color('996144')
    if b=='mau':
        c[ear]=color('757883')
        c[tail&((np.cos(z*14-1.21*x)>.15)|(z>2.552))]=dark
        c[tabby(.049)|bars(ax)]=dark
        flank=body&(ax>.266)&(z>.271)
        p=((y-.174*z+.195*(np.floor((z+.061)/.321)%2))%.46)-.23
        q=((z+.06)%.321)-.155
        c[flank&(np.hypot(p/.093,(q-.166*p)/.075)<1)&(np.abs(y)> .098)]=dark
        c[body&(z<.314)&(z>.215)]=color('757883')
        c[head&(z>2.211+.512*(.612-ax))]=color('757883')
        c[body&(z>.738+.773*ax)&(y<-.617)&(ax<.33)]=milk
        c[head&(z<1.573+.091*ax)]=milk
    if b=='chin':
        c[head&(z>2.267-.22*ax)]=color('f5d69d')
        c[ear]=color('e3b475')
        c[tail]=color('e2ae6c')
        c[tail&(z>1.467+.114*np.cos(x*8))]=color('f8ca82')
        c[tail&(z>2.004+.162*np.cos(x*7))]=main
        c[tail&(z>2.467-.095*np.cos(x*9))]=milk
        c[body&(z>.817+.16*np.cos(y*7))]=color('edbe7b')
        c[head&(z<1.656+.058*np.sin(7*ax))]=milk
        c[chest&(z<.781+.377*ax+.031*np.cos(23*x))]=color('f6dcb1')
        c[tabby(.041,.056)]=color('e7ba7a')
    c[inner&((ax>.476) if b=='siam' else True)]=pink
    u=ax-dx;v=z-dz; lens=np.hypot(u/rx,v/rz)
    return c,iris,u,v,lens

# Colour families: undercoat, points, bib, iris, marking layout.
RELATED = {
    1: 'f5a347 c06029 fff0ca 91c977 tabby',
    2: 'fffbeb 393641 f29b43 cddd73 patches',
    4: 'ffcf75 bd733c fff5d6 79d7a7 tipped',
    5: 'e1e9f3 778599 ffffff 84deac tipped',
    7: 'da914b 55322a ffd28e a3d643 rosette',
    8: 'fff6e6 bc5d30 fffff8 fecc67 van',
    10:'33303a 24202a fff9ee a6da74 tux',
    11:'433239 1f1f29 df8340 f7ba40 patches',
    13:'acb0b9 46444f ece9e4 b7dc73 tabby',
    14:'879bba 495777 c5d8e9 77ef9a smoke',
    16:'ffcb97 b97955 fff6df e99936 tipped',
    17:'f7e3be 624542 fffbef 67bdfe points',
    19:'e6d0b6 51383b fffbea 65ccfc snow',
    20:'c7babe 706275 f5eddf ffc965 smoke',
    22:'d37136 6a332d ffd586 97df70 fox',
    23:'fffdfa d7d6e3 ffffff 83bafb smoke',
    24:'7389a9 3f5576 b6c6d8 8cdf85 smoke',
    26:'e7c2a0 996048 fff9e8 87caca tux',
    27:'596784 37435c 94a2ba f59f3e smoke',
    28:'e5ae82 835042 fff1cd c3db68 curls',
}


def relatives(n,k,H,T,C,B,x,y,z,ax,F):
    palette=RELATED[n].split()
    main,dark,milk,iris=map(color,palette[:4])
    style=palette[-1]
    b=MODELS[n][0]
    ex,ez,lean,ew,eh,dx,dz,rx,rz=features.get(b,
        (.569,2.417,.265,.084,.098,.318,1.827,.161,.169) if b=='brit'
        else (.46+.055*k,2.482,.374,.087,.128,.284+.014*k,1.85,.15,.165))
    if b=='aby':ex,ez,lean,eh=.49+.098*k,2.397+.107*k,.268+.281*k,.156+.099*k
    c=np.broadcast_to(main,(len(x),3)).copy()
    ear=H&(z>ez-.145-.39*(ax-ex)+1.71*np.maximum(.38-ax,0)**1.25)
    inner=H&(np.hypot((ax-ex-lean*(z-ez))/ew,(z-ez)/eh)<1)&(y<-.898)
    bib=B&(z>.69+.88*ax)&(y<-.538)&(ax<.34)
    chin=H&(z<1.548+.086*ax)
    foot=B&(z<.215+.096*k+.054*np.cos(x*7))
    c[ear|T]=dark
    c[C|chin|foot|bib]=milk
    stripe=F&((np.hypot(ax/.047,(z-2.412)/(.236+.039*k))<1.)|(np.hypot((ax-.175-.08*(z-2.211))/.035,(z-2.423)/.216)<1.))
    if style in ('tabby','rosette','curls'):
        c[T&(np.cos(z*12.4+x*1.55)>.091)]=main
        c[stripe| (F&(ax>.52)&(np.cos((z-.28*ax)*42)>.36)&(z>1.733)&(z<1.96))]=dark
        if style=='rosette':
            flank=B&(ax>.281)&(z>.316)
            p=((y-.174*z+.195*(np.floor((z+.061)/.321)%2))%.46)-.23
            q=((z+.06)%.321)-.155
            dist=np.hypot(p/.146,(q-.166*p)/.113)
            c[flank&(dist<1.06)&(dist>.44)]=dark
        elif style=='curls':
            c[C&(np.cos(16*z+np.cos(20*x))>.2)]=main
            c[B&(np.sin(13*z+1.2*np.cos(18*y))>.42)]=dark
            c[H&(z>2.154+.058*np.cos(x*21))]=dark
        else:
            c[B&(ax>.398)&(z>.513+.173*np.sin(y*8))&(np.cos((y-.221*z)*12.85)>.13+(1.125-z)*1.173)]=dark
    if style=='patches':
        c[:]=main
        c[ear|T|(F&(x<-.11)&(z>1.778+.20*x))|(B&(y>.19+.28*np.cos(z*7))&(z>.61))]=dark
        c[(H&(x>.076+.052*np.cos(z*7))&(z>1.831))|(B&(y<.017+.22*np.sin(x*8))&(z>.891))|(T&(z>1.875))]=milk
        c[inner]=color('f2a397')
    if style in ('tipped','smoke'):
        c[B&(z>1.23+.117*np.cos(y*6))]=dark
        c[H&(z>2.26-.162*ax)]=pigment(palette[0],palette[1],.51)
        c[ear]=dark
        c[T&(z>1.56+.15*np.cos(x*6))]=main
        c[T&(z>2.23+.09*np.sin(x*6))]=milk
        if style=='tipped':
            c[stripe]=dark
            c[F&(z<1.67+.09*ax)]=milk
        else:
            c[foot|chin]=main
            c[C&(z<.799+.511*ax)]=main
    if style in ('tux','van','snow'):
        c[F&(z<1.606+(.572+.077*k)*np.exp(-(np.abs(x+.075*(1-k))/.182)**1.558))]=milk
        c[B&(z<.296+.067*np.cos(8*x))]=milk
        if style=='van':
            c[H&(z>2.10+.1*np.cos(7*x))&(ax>.056)]=dark
            c[T&(np.cos(z*9)>.43)]=color('e99762')
        elif style=='tux':
            c[H&(z<1.577+.268*ax)]=milk
            c[B&(y<-.57)&(ax<.32)]=milk
            c[T&(z>2.654)]=milk
    if style in ('points','snow'):
        c[F&(np.hypot((ax-.24)/.327,(z-1.91)/.387)<1)]=dark
        c[B&(z<.577)]=dark
        c[foot]=milk
        if style=='snow':c[F&(z<1.655+.507*np.exp(-(ax/.178)**1.51))]=milk
    if style=='fox':
        c[stripe| (B&(z>1.27)&(y>0))]=dark
        c[T&(z<2.31)]=main
        c[C&(z<.716+.515*ax)]=color('f5ae5e')
    c[inner]=color('f8ad99')
    u=ax-dx;v=z-dz
    return c,iris,u,v,np.hypot(u/rx,v/rz)


def paint(index,i,mask,xyz,size,blink=False):
    n,r=divmod(index,5)
    b=MODELS[n][0]
    k=r*.25
    portrait=i==28
    X,Y,z=xyz[mask].T
    H=(X>2.6)&(X<5.26);T=(X>=5.26)&(X<8.6);C=X>=8.6;B=X<2.6
    x=X-np.select([H,T,C],np.array([4.,7.,10.],dtype='f'),np.float32(1.1))
    y=Y-2.;ax=np.abs(x);F=H&(y<-1.027)
    args=(H,T,C,B,x,y,z,ax,F)
    if n in RELATED:
        c,iris,u,v,lens=relatives(n,k,*args)
    elif b in ('aby','rag'):
        c,iris,u,v,lens=detail(b,k,*args)
    elif b in ('brit','coon'):
        c,iris,u,v,lens=first(b,*args)
    else:
        c,iris,u,v,lens=gallery(b,*args)
    ink=color('332434')
    # Use a progressively clearer undercoat and more strongly defined tips.
    if n not in (3,18):
        c=np.clip(144+(c.astype('f')-144)*(.796+.32*k)+k*6,0,255).astype('uint8')
        iris=np.clip(139+(iris.astype('f')-139)*(.63+.52*k)+k*9,0,255).astype('uint8')
        c[T&(z>2.48-.27*k)]=np.clip(c[T&(z>2.48-.27*k)]*(.72+.46*k),0,255)
        chest=C&(z<.78+.592*ax+.067*np.cos(17*x))
        c[chest]=c[chest]*(.80+.148*k)
    hm=np.zeros_like(mask,dtype='uint8');hm[mask]=H*255
    crease=(np.array(Image.fromarray(hm).filter(ImageFilter.MinFilter(5 if portrait else 3)))[mask]==0)&H&(z<1.807)
    c[crease]=c[crease]*.69+ink*.31
    shadow=(H&(z<1.51))|(B&(z<.697+.171*x-.084*y))|(T&(x>-.5)&(z<1.7))|(C&(z<.715+.351*ax))
    c[shadow]=c[shadow]*[.962,.951,.938]
    shut=blink or i in (4,5,6,8,9,10,12,13,14,31,32,33)
    eye=F&(lens<1.19)
    if shut:
        arc=(.05 if 11<=i<15 else -.049)*(1-(u/.135)**2)
        eye=F&(abs(v-arc)<.025)&(abs(u)<.136)
        c[eye]=np.where(c[eye].mean(axis=1,keepdims=True)<90,iris,ink)
    else:
        pupil=F&(lens<.744)
        glint=F&(np.hypot((np.sign(x)*u+.038)/.026,(v-.06)/.027)<1)
        ring=F&(lens<1.064)
        c[eye]=ink
        c[ring]=iris
        c[ring&(v<-.073)]=np.uint8(.62*iris+.38*color('fffabd'))
        c[pupil]=color('251e27')
        c[glint]=color('fffbf1')
    rgba=np.zeros((*mask.shape,4),dtype='uint8')
    def project():
        return Image.fromarray(rgba).resize(size,Image.Resampling.BOX)
    rgba[mask,:3]=c;rgba[mask,3]=255
    base=project()
    frost=np.empty((len(x),4),dtype='uint8')
    frost[:]=[248,246,248,126]
    frost[(H&(z>2.22))|T]=[194,190,212,135]
    frost[(H&(z>2.324+.24*(.43-ax)))|(T&(z>2.17))]=[126,120,170,204]
    frost[(H&(z>2.433+.24*(.43-ax)))|(T&(z>2.35))]=[255,255,255,246]
    frost[(B&(z<.21))|(T&(z>1.91)&(z<2.02))]=[146,125,155,165]
    frost[F&(np.sqrt(ax/.117)+np.sqrt(np.abs(z-2.071)/.136)<1.04)]=[90,62,108,250]
    frost[eye]=0
    rgba[mask]=frost
    rare=project()
    eyes=[]
    origin=(-1,-1)
    if not shut and eye.any():
        for flip in range(1 if portrait else 2):
            c[ring&((x>0)==flip)]=color('33d3ff')
            c[ring&((x>0)!=flip)]=color('ffb334')
            c[pupil]=color('251e27')
            c[glint]=color('fffbf1')
            rgba.fill(0)
            rgba[mask,:3]=c
            rgba[mask,3]=eye*255
            layer=project()
            x0,y0,x1,y1=layer.getbbox()
            w,h=(192,128) if portrait else (56,40)
            assert x1-x0<=w-2 and y1-y0<=h-2,(index,i,x0,y0,x1,y1)
            x0,y0=(x0+x1-w)//2,(y0+y1-h)//2
            origin=(x0,y0)
            eyes.append(layer.crop((x0,y0,x0+w,y0+h)))
    return base,rare,eyes,origin

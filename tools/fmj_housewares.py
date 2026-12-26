"""Blender -b -t 4 -P tools/fmj_housewares.py. Small props, front is +Z."""
import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from craft import *

def part(name):
    obj = finish(name)
    i = len(bpy.context.scene.objects)-1
    obj.location = pt((i%6*3,0,i//6*3))

reed = ['b47a3a','cb9150','84502b','996334','ce9f54']
iron = '394146'
def hoop(y, radius, tube, color, x=0, z=0):
    lathe(x,y,z,[(tube*sin(i*pi/6),radius+tube*cos(i*pi/6)) for i in range(13)],
          color,n=26,cap_lo=False,cap_hi=False)

def basket(loaded, tall):
    h = .65 if tall else .4
    lathe(0,0,0,[(0,.29),(h,.4),(h,.37),(.06,.26)],'713719',28)
    for i in range(24):
        a = pi*i/12
        pole((.29*cos(a),0,.29*sin(a)),(.4*cos(a),h,.4*sin(a)),.015,pick(reed),n=6)
    for j in range(1,round(h*31)):
        # The cane winds alternately inside and outside the upright ribs.
        t = j*.032/h
        points=[]
        for i in range(97):
            a = pi*i/48
            radius = .299+.11*t+.014*cos(12*a+j*pi)
            points.append((cos(a)*radius,t*h,sin(a)*radius))
        sweep(points,.017,pick(reed),n=5)
    for y,rad in [(.03,.304),(h-.035,.4),(h,.4)]: hoop(y,rad,.021,'d7a652')
    if tall:
        for i in range(9): hoop(h+.025-.002*i,.362-i*.04,.026,pick(reed))
        post(0,0,h,.10,.044,dark)
    else:
        for z,c in [(-.012,'97602b'),(.012,'d7a15b')]:
            sweep([(.391*cos(t*pi/32),h+.56*sin(t*pi/32),z) for t in range(33)],.021,c)
    if loaded:
        for j in range(11):
            a = j*2.4
            x,z = .255*cos(a),.255*sin(a)
            oval(x,h-.03+.012*j,z,.102,.089,.095,pick(['b7311b','d88627','e2b742']))
            blade((x,h+.046+.012*j,z),(.12,.024,.04),.047,.03,'71934d')
        oval(0,h-.05,0,.205,.168,.21,'f5d795')
for name in ['Trug','Hamper','Fruit']:
    basket(name=='Fruit',name=='Hamper')
    part(name)
lathe(0,0,0,[(0,.26),(.59,.32),(.59,.282),(.07,.23)],wood,24)
for i in range(20):
    a = pi*i/10
    sweep([(.255*cos(a),.012,.255*sin(a)),(.316*cos(a),.55,.316*sin(a))],.043,pick(reed))
for y in [.085,.446,.525]: hoop(y,.299+y*.108,.019,iron)
sweep([(.34*cos(t*pi/28),.495+.45*sin(t*pi/28),0) for t in range(29)],.019,iron)
pole((-.115,.94,0),(.115,.94,0),.034,dark)
part('Pail')

for j in range(4):
    for i in range(5-j):
        x,y = (i-(4-j)*.5)*.182,.096+j*.163
        a,b = (x,y,r(-.48,-.28)),(x,y,r(.27,.49))
        pole(a,b,.093,pick([dark,wood,'6a3c27','49342b']),n=12)
        for k in range(8):
            q = pi*k*.25
            u,v = .092*cos(q),.092*sin(q)
            pole((x+u,y+v,a[2]+.016),(x+u,y+v,b[2]-.017),r(.004,.011),pick([dark,'84543a']),n=5)
        for p,s in [(a,-1),(b,1)]:
            for k,rad in enumerate([.076,.062,.058,.038,.034,.011]):
                pole((x,y,p[2]),(x,y,p[2]+s*(.003+.001*k)),rad,('d09955','ac7136')[k%2])
for z in [-.18,.18]:
    sweep([(-.466,.09,z),(-.18,.69,z),(.18,.69,z),(.466,.09,z)],.023,'bc945a')
part('Logs')

def bowl(x,y,z,s):
    lathe(x,y,z,[(0,.12*s),(.04*s,.115*s),(.09*s,.21*s),(.23*s,.293*s),
                 (.23*s,.272*s),(.106*s,.18*s),(.075*s,.11*s)],'c2d5c9',24)
    hoop(y+.215*s,.286*s,.011*s,'27526b',x,z)
bowl(0,0,0,1.25)
for j in range(8):
    oval(.18*cos(j*2.4),.252+.009*j,.18*sin(j*2.4),.093,.085,.093,pick(['d18834','af3721']))
part('Offering')
def stand():
    for x in [-.32,.32]:
        for z in [-.27,.27]:
            post(x,z,0,.67,.048,dark,tip=.038)
        cbox(x,.16,0,.06,.065,.59,wood)
    for y in [.156,.645]:
        cbox(0,y,0,.72,.05,.49,wood)
    cbox(0,.67,0,.85,.083,.77,'823524')
    cbox(0,.716,0,.79,.017,.71,'ca9657',.006)
def pot(y):
    lathe(0,y,0,[(0,.154),(.042,.149),(.21,.237),(.245,.254),(.28,.248),(.28,.22),(.20,.197)],'416368',24)
    hoop(y+.24,.246,.012,gilt)
    for i in range(42):
        a = 2.4*i
        w = .11+i*.007
        blade((0,y+.22,0),(w*cos(a),r(.09,.275)+.4-w,w*sin(a)),.048,.142,pick(green),True)
    for i in range(5):
        x,z = .143*cos(i*1.26),.143*sin(i*1.26)
        pole((0,y+.22,0),(x,y+.74,z),.008,'5e892d',n=6)
        for j in range(6):
            oval(x+.035*cos(j*1.05),y+.758,z+.035*sin(j*1.05),.026,.024,.026,'f8c477',8,5)
pot(0)
part('Orchid')
stand()
pot(.727)
part('PlantStand')
stand()
for j in range(7):
    lathe(.21*cos(j*2.4),.723,.18*sin(j*2.4),[(0,.079),(.17,.089),(.208,.064),(.218,.034),(.28,.034)],pick(jade),12)
part('Pantry')
lathe(0,0,0,[(0,.35),(.078,.35),(.11,.29),(.14,.31),(.19,.213),(.52,.19),(.58,.333),(.64,.34)],stone[1],8)
for y in [.16,.51,.59]:hoop(y,.253 if y<.55 else .306,.018,gilt)
oval(0,.876,0,.255,.249,.255,'59947d')
for i in range(14):
    a=i*pi/7
    blade((0,.635,0),(.32*cos(a),.192,.32*sin(a)),.07,-.046,gilt)
part('Finial')
for j in range(5):
    for i in range(4):
        if j<3 and i in (1,2):continue
        cbox((i-1.5)*.234,j*.141+.072,0,.23,.137,.76,pick(stone))
cbox(0,.348,-.221,.482,.682,.228,dark)
for i in range(5):pole((-.18+i*.09,.1,.13),(-.18+i*.09,.085,.39),.046,pick(reed))
lathe(0,.707,0,[(0,.213),(.117,.397),(.175,.411),(.182,.39),(.048,.241)],iron,26)
for s in [-1,1]:pole((s*.34,.85,0),(s*.488,.929,0),.034,iron)
part('Hearth')
# Rolled silk, suspended brushes, painted mountain ridges and sun.
for kind in ['Silk','Landscape','Utensils','Armour','SwordRack']:
    for y in [.036,1.39]:
        pole((-.49,y,0),(.49,y,0),.034,dark)
        for s in [-1,1]:pole((s*.47,y,0),(s*.516,y,0),.038,gilt)
    cbox(0,.716,-.015,.868,1.34,.062,'704535' if kind not in ['Silk','Landscape'] else 'c4a572')
    if kind in ['Silk','Landscape']:
        cbox(0,.716,.024,.756,1.128,.03,plaster,.005)
        oval(.18,1.054,.042,.102,.102,.009,'b7452d')
        for j in range(3):
            for i in range(45):
                x=(i-22)*.016
                h=.215+.26*j*-1*.25+(.46-.115*j)*(.5+.41*sin(x*12+j*2)+.08*sin(x*36))
                box(x,.161+h*.5,.045+j*.006,.017,h,.01,['85a19c','567470','335458'][j])
        cbox(-.275,1.09,.047,.065,.097,.018,red,.003)
    elif kind=='Armour':
        for i in range(10):
            for j in range(7):
                cbox((j-3)*.078,.274+i*.079,.116-.005*(j-3)**2,.081,.11,.042,pick(tile),.009)
                oval((j-3)*.078,.244+i*.079,.14-.005*(j-3)**2,.011,.011,.009,gilt,6,4)
        for s in [-1,1]:oval(s*.298,1.032,.119,.134,.091,.161,iron)
    else:
        for i in range(3):
            x = (i-1)*.251
            pole((x,1.199,.079),(x,.79,.079),.029,wood)
            if kind=='SwordRack':
                cbox(x,.795,.078,.191,.049,.083,gilt)
                cbox(x,.476,.077,.073,.59,.044,'99aab2')
                pole((x,.165,.105),(x,.763,.105),.009,'d8e8eb')
            else:
                pole((x,1.03,.08),(x,.588,.148),.015,iron)
                oval(x,.513,.153,.093,.128,.041,pick(['ae7339','798280']))
    part(kind)
# Recessed swung gate and cut limestone doorway.
for s in [-1,1]:
    for j in range(9): cbox(s*.417,.1+j*.2,0,.163,.196,.384,pick(stone))
for i in range(5):cbox((i-2)*.2,1.9,0,.196,.214,.43,pick(stone))
part('Portal')
for i in range(8):
    x=(i-3.5)*.116
    cbox(x,.854,0,.113,1.704,.146,pick([dark,wood,'8d4127']))
    for y in [.26,1.44]:pole((x,y,.074),(x,y,.095),.026,gilt)
for y in [.14,.96,1.56]:cbox(0,y,.063,.96,.083,.065,iron)
part('Shutter')
for i in range(7):cbox(0,.023*(i+1),.423-i*.141,.94,.046*(i+1),.145,pick(stone))
part('StoneFlight')
pole((0,0,0),(0,1.03,0),.043,'9caebb',tip=.011)
cbox(0,1.027,0,.327,.063,.07,gilt)
post(0,0,1.036,.29,.046,jade[1])
oval(0,1.342,0,.055,.056,.056,gilt)
part('Sword')
for i in range(43):
    a=i*2.4
    sweep([(.364*cos(a),0,.364*sin(a)),(.214*cos(a),.428,.214*sin(a)),(.046*cos(a),r(.57,.81),.046*sin(a))],[.054,.05,.029],pick(reed),n=6)
hoop(.345,.233,.026,wood)
part('Straw')
lathe(0,0,0,[(0,.359),(.071,.353),(.116,.294),(.551,.261),(.664,.215),(.779,.091)],'7d7543',28)
for y in [.051,.134,.47,.61]:hoop(y,.344-y*.159,.022,gilt)
hoop(.845,.063,.021,iron)
part('Bell')
oval(0,.536,0,.346,.202,.128,'82b39a')
sweep([(.184,.516,0),(.321,.869,0),(.446,.784,0)], [.154,.118,.091],'8ebda6')
for s in [-1,1]:
    for z in [-.085,.085]:pole((.218*s,0,z),(.203*s,.52,z),.049,'88b6a6',tip=.081)
    pole((.35,.848,s*.051),(.316,.995,s*.082),.042,jade[2],tip=.008)
sweep([(-.25,.57,0),(-.454,.48,0),(-.404,.099,0)],[.09,.048,.025],jade[2])
part('JadeHorse')
for i in range(7):
    cbox(0,.045+i*.065,0,.583,.06,.43,plaster,.009)
    cbox(0,.078+i*.065,0,.61,.017,.45,jade[1],.003)
cbox(-.153,.55,0,.094,.012,.311,plaster,.002)
part('Tomes')
save('housewares')

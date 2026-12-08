import math
ARP=(18+25/60+46.79/3600, -(69+40/60+8.13/3600))
MLAT=110693.0  # m/deg lat at 18.43N
MLON=111412.84*math.cos(math.radians(ARP[0]))-93.5*math.cos(3*math.radians(ARP[0]))
def dms(s):
    s=s.rstrip('NW'); 
    if len(s.split('.')[0])==6: d,m,sec=int(s[0:2]),int(s[2:4]),float(s[4:])
    else: d,m,sec=int(s[0:3]),int(s[3:5]),float(s[5:])
    return d+m/60+sec/3600
def ll2m(lat,lon):
    return ((-(dms(lon)) - ARP[1])*MLON, (dms(lat)-ARP[0])*MLAT)
THR18=ll2m('182629.03N','0694030.76W'); THR36=ll2m('182457.20N','0693957.03W')
P18=(1275,1086); P36=(2103,3537)   # pixeles carta AD 2-15 a 400 dpi
# similitud pixel->metros (y pixel hacia abajo)
def _fit():
    a=complex(P18[0],-P18[1]); b=complex(P36[0],-P36[1])
    A=complex(*THR18); B=complex(*THR36)
    k=(B-A)/(b-a); return k, A-k*a
K,T=_fit()
def px2m(x,y):
    z=K*complex(x,-y)+T; return (z.real,z.imag)
def m2px(x,y):
    z=(complex(x,y)-T)/K; return (z.real,-z.imag)
if __name__=='__main__':
    print(THR18,THR36,math.dist(THR18,THR36),abs(K),math.degrees(math.atan2(K.imag,K.real)))

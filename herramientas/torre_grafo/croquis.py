"""Croquis de la terminal y el satélite dibujado por el usuario
(Untitled_Artwork-15.png, coordenadas en píxeles de la imagen a 1390x2000).
Se ajusta a metros con una similitud por mínimos cuadrados contra las
coordenadas de los puestos del AD 2-17."""
import math
from puestos import PUESTOS

# Punta de cada pasarela (donde queda la nariz) y arranque en el edificio.
PASARELAS = {
    'P18': ((470, 205), (530, 125)),
    'P17': ((452, 262), (545, 190)),
    'P16': ((530, 380), (655, 370)),
    'P15': ((530, 525), (640, 525)),
    'P14': ((530, 655), (665, 685)),
    'P13': ((530, 795), (640, 765)),
    'P11': ((590, 865), (700, 845)),
    'L7': ((622, 1112), (682, 1112)),
    'L6': ((695, 1610), (695, 1535)),
    'L5': ((835, 1668), (905, 1660)),
    'L4': ((845, 1810), (908, 1832)),
    'L3': ((782, 1850), (805, 1922)),
    'L2': ((700, 1876), (668, 1940)),
    'L1': ((580, 1820), (528, 1862)),
}
TERMINAL = [(65, 335), (240, 210), (295, 290), (400, 235), (470, 205), (452, 262), (500, 345), (530, 380),
            (530, 850), (590, 865), (600, 930), (622, 960), (622, 1165), (550, 1170), (572, 1370), (510, 1378),
            (500, 1575), (450, 1600), (215, 1590), (140, 420)]
HEXAGONO = [(695, 1610), (835, 1660), (845, 1810), (720, 1885), (580, 1820), (575, 1670)]
ANEXO = [(205, 1690), (260, 1620), (450, 1700), (395, 1780)]
CONECTOR = [(430, 1625), (445, 1600), (580, 1665), (570, 1700)]

_orig = [k for k in PASARELAS if k != 'P17']
_a = [complex(PASARELAS[k][1][0], -PASARELAS[k][1][1]) for k in _orig]
_b = [complex(*PUESTOS[k]) for k in _orig]
_ma = sum(_a) / len(_a); _mb = sum(_b) / len(_b)
K = sum((b - _mb) * (a - _ma).conjugate() for a, b in zip(_a, _b)) / sum(abs(a - _ma) ** 2 for a in _a)
T = _mb - K * _ma


def a_metros(p):
    z = K * complex(p[0], -p[1]) + T
    return (z.real, z.imag)


# Centro de cada avión estacionado (píxeles del croquis). Se reparten parejos
# frente al edificio y alrededor del hexágono para que queden separados y en
# orden, como en el croquis.
_HC = (715, 1748)  # centro del hexágono
_R = 285


def _radial(grados):
    return (_HC[0] + _R * math.cos(math.radians(grados)), _HC[1] - _R * math.sin(math.radians(grados)))


CENTROS = {
    'P18': (565, 80), 'P17': (615, 250),
    'P16': (725, 350), 'P15': (690, 485), 'P14': (725, 620), 'P13': (690, 755), 'P11': (725, 890),
    'L7': (715, 1112),
    'L6': _radial(92), 'L5': _radial(30), 'L4': _radial(-20), 'L3': _radial(-62), 'L2': _radial(-104), 'L1': _radial(-150),
}


def puesto(k):
    return a_metros(CENTROS[k])


def pasarela(k, corta=19.0):
    """Del edificio hasta [corta] m antes del centro del avión (la puerta)."""
    a, c = a_metros(PASARELAS[k][0]), a_metros(CENTROS[k])
    d = math.dist(a, c)
    t = max(0.2, (d - corta) / d)
    return a, (a[0] + (c[0] - a[0]) * t, a[1] + (c[1] - a[1]) * t)


if __name__ == '__main__':
    print('escala m/px', abs(K), 'giro', math.degrees(math.atan2(K.imag, K.real)))
    for k in PASARELAS:
        print(k, round(math.dist(a_metros(PASARELAS[k][1]), PUESTOS[k])), 'm de la coordenada AIP')

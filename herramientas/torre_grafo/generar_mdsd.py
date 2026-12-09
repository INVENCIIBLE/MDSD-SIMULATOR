#!/usr/bin/env python3
"""Genera lib/juego/torre/mdsd_datos.dart a partir de las cartas del AIP.

Fuentes:
  - MDSD AD 2-15 Plano de aeródromo (efectiva 04 SEP 25, AMDT AIRAC 6-25)
  - MDSD AD 2-17 Plano de estacionamiento (efectiva 22 ENE 26, AMDT AIRAC 1-26)

Georreferencia: umbrales THR 18 / THR 36 del plano de aeródromo. Los puestos
salen de la tabla de coordenadas del plano de estacionamiento. Las calles se
marcaron en píxeles sobre la carta AD 2-15 rasterizada a 400 dpi y se pasan a
metros con una transformación de similitud (x al este, y al norte, origen ARP).

Uso:  python3 generar_mdsd.py [carta_400dpi.png]
  Con la carta, además dibuja docs/grafo_mdsd.png para validar el grafo.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from geo import px2m, m2px, ll2m, THR18, THR36
from puestos import PUESTOS
import croquis

# Terminal y satélite: los puestos se colocan según el croquis del usuario.
PUESTOS = dict(PUESTOS)
for _k in croquis.PASARELAS:
    PUESTOS[_k] = croquis.puesto(_k)

RAIZ = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..')

nodos = {}   # id -> (x, y) metros
aristas = []  # [a, b, calle, pista]


def nodo_px(i, x, y):
    nodos[i] = px2m(x, y)


def arista(a, b, calle, pista=0):
    aristas.append((a, b, calle, pista))


# ---------- Pista 18/36 ----------
ux, uy = (THR36[0] - THR18[0], THR36[1] - THR18[1])
L = math.hypot(ux, uy)
ux, uy = ux / L, uy / L  # dirección 18 -> 36
nodos['T18'] = THR18
nodos['T36'] = THR36
nodos['R_N'] = (THR18[0] - ux * 60, THR18[1] - uy * 60)  # extremo norte, unión con A


def sobre_eje(px, py):
    """Proyecta un punto (píxeles) sobre el eje de pista."""
    x, y = px2m(px, py)
    s = (x - THR18[0]) * ux + (y - THR18[1]) * uy
    return (THR18[0] + ux * s, THR18[1] + uy * s)


nodos['R_C'] = sobre_eje(1483, 1702)
nodos['R_D'] = sobre_eje(1663, 2234)
nodos['R_F'] = sobre_eje(1878, 2890)  # a la altura de la calle F: giro de 180° en pista
arista('R_N', 'T18', 'RWY', 1)
arista('T18', 'R_C', 'RWY', 1)
arista('R_C', 'R_D', 'RWY', 1)
arista('R_D', 'R_F', 'RWY', 1)
arista('R_F', 'T36', 'RWY', 1)

# ---------- Calle A (plataforma norte -> cabecera 18) ----------
nodo_px('A_PL', 1045, 1092)
nodo_px('A_H', 1165, 1048)   # punto de espera pista 18
nodo_px('A_2', 1215, 1024)
arista('A_PL', 'A_H', 'A')
arista('A_H', 'A_2', 'A', 1)
arista('A_2', 'R_N', 'A', 1)

# ---------- Calle C ----------
nodo_px('J_C', 1262, 1822)   # unión de C con las plataformas
nodo_px('C_1', 1320, 1792)
nodo_px('C_H', 1415, 1740)   # punto de espera
arista('J_C', 'C_1', 'C')
arista('C_1', 'C_H', 'C')
arista('C_H', 'R_C', 'C', 1)

# ---------- Calle D ----------
nodo_px('J_D', 1405, 2212)   # unión de D con la plataforma
nodo_px('D_1', 1483, 2219)
nodo_px('D_H', 1585, 2227)   # punto de espera
arista('J_D', 'D_1', 'D')
arista('D_1', 'D_H', 'D')
arista('D_H', 'R_D', 'D', 1)

# ---------- Carriles de plataforma ----------
CARRIL_CARGA = [(993, 1108), (1156, 1566), (1205, 1690), (1240, 1770), (1262, 1822)]
CARRIL_TERMINAL = [(1262, 1822), (1262, 1880), (1280, 1960), (1300, 2050),
                   (1322, 2120), (1352, 2168), (1405, 2212), (1430, 2260),
                   (1432, 2310), (1405, 2355), (1330, 2385), (1262, 2372)]
FIJOS = {(1262, 1822): 'J_C', (1405, 2212): 'J_D'}
# Puntos de carril forzados (píxeles) para puestos cuya entrada no es la
# proyección más corta.
FORZADOS = {}


def proyectar(p, poli):
    """Devuelve (indice_tramo, t, punto) del punto de la polilínea más cercano."""
    mejor = None
    for i in range(len(poli) - 1):
        ax, ay = poli[i]; bx, by = poli[i + 1]
        dx, dy = bx - ax, by - ay
        t = max(0.0, min(1.0, ((p[0] - ax) * dx + (p[1] - ay) * dy) / (dx * dx + dy * dy)))
        q = (ax + dx * t, ay + dy * t)
        d = math.dist(p, q)
        if mejor is None or d < mejor[0]:
            mejor = (d, i, t, q)
    return mejor[1], mejor[2], mejor[3]


def carril(nombre, poli_px, puestos):
    poli = [px2m(*p) for p in poli_px]
    puntos = []  # (tramo + t, id)
    for i, p in enumerate(poli_px):
        nid = FIJOS.get(p, f'{nombre}{i}')
        nodos[nid] = poli[i]
        puntos.append((float(i), nid))
    for pid in puestos:
        obj = px2m(*FORZADOS[pid]) if pid in FORZADOS else PUESTOS[pid]
        i, t, q = proyectar(obj, poli)
        nodos[f'P_{pid}'] = PUESTOS[pid]
        nodos[f'C_{pid}'] = q
        puntos.append((i + t, f'C_{pid}'))
        arista(f'C_{pid}', f'P_{pid}', 'PUESTO')
    puntos.sort()
    # Fusiona puntos casi coincidentes (un vértice del carril con un C_x).
    limpio = []
    for s, nid in puntos:
        if limpio and math.dist(nodos[limpio[-1]], nodos[nid]) < 3:
            viejo = limpio[-1]
            if viejo.startswith(nombre):  # el vértice anónimo cede
                reemplazar(viejo, nid); limpio[-1] = nid
            elif nid.startswith(nombre):
                del nodos[nid]
            else:
                limpio.append(nid)
            continue
        limpio.append(nid)
    for a, b in zip(limpio, limpio[1:]):
        arista(a, b, 'PLAT')
    return limpio


def reemplazar(viejo, nuevo):
    global aristas
    del nodos[viejo]
    aristas = [(nuevo if a == viejo else a, nuevo if b == viejo else b, c, p) for a, b, c, p in aristas]


CARGA = [f'C{i}' for i in range(16, 0, -1)]
TERMINAL = ['P18', 'P17', 'P16', 'P15', 'P14', 'P13', 'P11', 'L7', 'L6', 'L5', 'L4', 'L3', 'L2', 'L1']
carga_nodos = carril('KC', CARRIL_CARGA, CARGA)
terminal_nodos = carril('KT', CARRIL_TERMINAL, TERMINAL)
arista('A_PL', carga_nodos[0], 'PLAT')
# Quita el rabo del carril de terminal más allá del último puesto.
while True:
    grado = {}
    for a, b, c, p in aristas:
        grado[a] = grado.get(a, 0) + 1; grado[b] = grado.get(b, 0) + 1
    rabos = [n for n in nodos if n.startswith('KT') and grado.get(n, 0) <= 1]
    if not rabos:
        break
    for n in rabos:
        del nodos[n]
        aristas[:] = [e for e in aristas if n not in (e[0], e[1])]

# ---------- Decoración (no navegable): pista 17/35 cerrada y calles al este ----------
THR17 = ll2m('182638.24N', '0694027.07W')
THR35 = ll2m('182455.30N', '0693949.25W')
deco = [
    ('RWY1735', [THR17, THR35]),
    ('A', [nodos['A_2'], px2m(1240, 950), px2m(1265, 895), px2m(1300, 866), px2m(1340, 853)]),
    ('C', [nodos['R_C'], px2m(1530, 1672), px2m(1560, 1640), px2m(1590, 1590)]),
    ('D', [nodos['R_D'], px2m(1740, 2240), px2m(1790, 2252), px2m(1830, 2290)]),
    ('F', [nodos['R_F'], px2m(1930, 2935), px2m(2040, 3000)]),
    ('G', [px2m(2075, 3440), px2m(2130, 3470), px2m(2200, 3490)]),
    ('H', [nodos['T36'], px2m(2150, 3560), px2m(2230, 3600), px2m(2310, 3590)]),
]

# ---------- Comprobación: todo conectado ----------
ady = {}
for a, b, c, p in aristas:
    assert a in nodos and b in nodos, (a, b)
    ady.setdefault(a, set()).add(b); ady.setdefault(b, set()).add(a)
vistos = {'T18'}; cola = ['T18']
while cola:
    n = cola.pop()
    for m in ady.get(n, ()):
        if m not in vistos:
            vistos.add(m); cola.append(m)
assert vistos == set(nodos), sorted(set(nodos) - vistos)

# ---------- Salida Dart ----------
def f(v):
    return f'{v:.1f}'


lineas = [
    '// ARCHIVO GENERADO por herramientas/torre_grafo/generar_mdsd.py. No editar a mano.',
    '//',
    '// Aeródromo: MDSD Aeropuerto Internacional de Las Américas (Santo Domingo).',
    '// Cartas: AD 2-15 Plano de aeródromo (efectiva 04 SEP 25, AMDT AIRAC 6-25) y',
    '//         AD 2-17 Plano de estacionamiento (efectiva 22 ENE 26, AMDT AIRAC 1-26).',
    '// Unidades: metros, x al este, y al norte, origen en el ARP (18°25\'46.79"N 069°40\'08.13"W).',
    '// Pista simulada: 18/36 (2991 x 45 m). La 17/35 se dibuja cerrada y no es navegable.',
    '',
    '/// id -> [x, y]',
    'const Map<String, List<double>> mdsdNodos = {',
]
for k in sorted(nodos):
    lineas.append(f"  '{k}': [{f(nodos[k][0])}, {f(nodos[k][1])}],")
lineas += ['};', '', '/// [nodoA, nodoB, calle, pista] (pista: 0 = ninguna, 1 = ocupa la 18/36)',
           'const List<List<Object>> mdsdAristas = [']
for a, b, c, p in aristas:
    lineas.append(f"  ['{a}', '{b}', '{c}', {p}],")
lineas += ['];', '', '/// Puestos de estacionamiento por zona.',
           'const List<String> mdsdPuestosCarga = [' + ', '.join(f"'{p}'" for p in reversed(CARGA)) + '];',
           'const List<String> mdsdPuestosTerminal = [' + ', '.join(f"'{p}'" for p in TERMINAL) + '];',
           '', '/// Trazos decorativos: [nombre, [x, y, x, y, ...]]',
           'const List<List<Object>> mdsdDecoracion = [']
for nombre, pts in deco:
    lineas.append(f"  ['{nombre}', [" + ', '.join(f'{f(x)}, {f(y)}' for x, y in pts) + ']],')
lineas += ['];', '', '/// Edificios del croquis: [nombre, [x, y, ...]] (polígonos cerrados).', 'const List<List<Object>> mdsdEdificios = [']
for nombre, poli in (('TERMINAL', croquis.TERMINAL), ('SATELITE', croquis.HEXAGONO), ('ANEXO', croquis.ANEXO), ('CONECTOR', croquis.CONECTOR)):
    lineas.append(f"  ['{nombre}', [" + ', '.join(f'{f(x)}, {f(y)}' for x, y in map(croquis.a_metros, poli)) + ']],')
lineas += ['];', '', '/// Pasarelas: puesto -> [x0, y0, x1, y1].', 'const Map<String, List<double>> mdsdPasarelas = {']
for k in croquis.PASARELAS:
    a, b = croquis.pasarela(k)
    lineas.append(f"  '{k}': [{f(a[0])}, {f(a[1])}, {f(b[0])}, {f(b[1])}],")
terminal_nodos = [n for n in terminal_nodos if n in nodos]
lineas += ['};', '', '/// Nodos del carril de la terminal, de norte a sur.',
           'const List<String> mdsdCarrilTerminal = [' + ', '.join(f"'{n}'" for n in terminal_nodos) + '];', '']
with open(os.path.join(RAIZ, 'lib', 'juego', 'torre', 'mdsd_datos.dart'), 'w') as fh:
    fh.write('\n'.join(lineas))
print(len(nodos), 'nodos,', len(aristas), 'aristas')
for k in TERMINAL:
    print(k, 'a', round(math.dist(nodos['P_' + k], nodos['C_' + k])), 'm del carril')
for k in ('T18', 'R_C', 'R_D', 'R_F', 'T36'):
    print(k, round(math.dist(nodos['T18'], nodos[k])))

# ---------- Dibujo sobre la carta ----------
if len(sys.argv) > 1:
    from PIL import Image, ImageDraw, ImageFont
    im = Image.open(sys.argv[1]).convert('RGB')
    d = ImageDraw.Draw(im, 'RGBA')
    try:
        fu = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', 15)
    except OSError:
        fu = ImageFont.load_default()
    COL = {'RWY': (220, 0, 0, 200), 'A': (0, 110, 255, 220), 'C': (0, 160, 60, 220),
           'D': (200, 0, 200, 220), 'PLAT': (255, 130, 0, 220), 'PUESTO': (140, 70, 0, 230)}
    for poli in (croquis.TERMINAL, croquis.HEXAGONO, croquis.ANEXO, croquis.CONECTOR):
        d.polygon([m2px(*croquis.a_metros(q)) for q in poli], outline=(0, 200, 255, 255), fill=(0, 200, 255, 60))
    for k in croquis.PASARELAS:
        a, b = croquis.pasarela(k)
        d.line([m2px(*a), m2px(*b)], fill=(0, 200, 255, 255), width=3)
    for a, b, c, p in aristas:
        d.line([m2px(*nodos[a]), m2px(*nodos[b])], fill=COL[c], width=5 if c != 'PUESTO' else 3)
    for k, (x, y) in nodos.items():
        px, py = m2px(x, y)
        if k.startswith('P_'):
            d.ellipse([px - 5, py - 5, px + 5, py + 5], fill=(255, 0, 0, 255))
            if k[2:] in croquis.CENTROS:
                d.text((px + 6, py - 16), k[2:], fill=(200, 0, 0, 255), font=fu)
        elif k.endswith('_H'):
            d.ellipse([px - 8, py - 8, px + 8, py + 8], fill=(255, 220, 0, 255), outline=(0, 0, 0, 255))
            d.text((px + 10, py - 22), k, fill=(0, 0, 0, 255), font=fu)
        elif not k.startswith(('C_', 'KC', 'KT')) or k in ('C_1', 'C_H'):
            d.ellipse([px - 5, py - 5, px + 5, py + 5], fill=(0, 0, 0, 255))
            d.text((px + 8, py - 8), k, fill=(0, 0, 160, 255), font=fu)
        else:
            d.ellipse([px - 3, py - 3, px + 3, py + 3], fill=(255, 130, 0, 255))
    os.makedirs(os.path.join(RAIZ, 'docs'), exist_ok=True)
    im.crop((820, 930, 2330, 3680)).save(os.path.join(RAIZ, 'docs', 'grafo_mdsd.png'))
    im.crop((880, 1000, 1760, 2460)).save(os.path.join(RAIZ, 'docs', 'grafo_mdsd_plataformas.png'))

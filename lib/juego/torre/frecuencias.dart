// Ejercicio «Frecuencias»: las de torre, aproximación, superficie,
// autorizaciones y ACC de la República Dominicana, de memoria.
//
// Fuente: lista COM n.º 3 de la OACI (Región CAR), 2025-02-11. Solo las
// principales: las secundarias y auxiliares no se usan (wellington, 2026-12-29).

import 'dart:math';

enum GrupoFrec {
  torre('Torre'),
  aproximacion('Aproximación'),
  superficie('Superficie y autorizaciones'),
  acc('ACC');

  final String nombre;
  const GrupoFrec(this.nombre);
}

class Frecuencia {
  final GrupoFrec grupo;

  /// Como se pregunta: «Torre Las Américas».
  final String dependencia;

  /// Aeropuerto (vacío en el ACC).
  final String oaci;
  final String mhz;
  const Frecuencia(this.grupo, this.dependencia, this.oaci, this.mhz);
}

const List<Frecuencia> frecuencias = [
  Frecuencia(GrupoFrec.torre, 'Torre Las Américas', 'MDSD', '118.1'),
  Frecuencia(GrupoFrec.torre, 'Torre El Higüero', 'MDJB', '118.9'),
  Frecuencia(GrupoFrec.torre, 'Torre La Romana', 'MDLR', '118.6'),
  Frecuencia(GrupoFrec.torre, 'Torre Punta Cana', 'MDPC', '118.8'),
  Frecuencia(GrupoFrec.torre, 'Torre Santiago', 'MDST', '118.3'),
  Frecuencia(GrupoFrec.torre, 'Torre Puerto Plata', 'MDPP', '118.0'),
  Frecuencia(GrupoFrec.torre, 'Torre El Catey (Samaná)', 'MDCY', '118.35'),
  Frecuencia(GrupoFrec.torre, 'Torre Barahona', 'MDBH', '118.5'),
  Frecuencia(GrupoFrec.torre, 'Torre Arroyo Barril', 'MDAB', '118.45'),
  Frecuencia(GrupoFrec.torre, 'Torre San Isidro', '', '122.7'),
  Frecuencia(GrupoFrec.aproximacion, 'Aproximación Las Américas', 'MDSD', '119.3'),
  Frecuencia(GrupoFrec.aproximacion, 'Aproximación Punta Cana', 'MDPC', '119.75'),
  // La lista la da como APP-U (espacio superior), no como secundaria.
  Frecuencia(GrupoFrec.aproximacion, 'Aproximación Punta Cana, espacio superior', 'MDPC', '120.7'),
  Frecuencia(GrupoFrec.aproximacion, 'Aproximación Puerto Plata', 'MDPP', '119.0'),
  Frecuencia(GrupoFrec.aproximacion, 'Aproximación Barahona', 'MDBH', '119.5'),
  Frecuencia(GrupoFrec.superficie, 'Superficie Las Américas', 'MDSD', '121.9'),
  Frecuencia(GrupoFrec.superficie, 'Superficie El Higüero', 'MDJB', '121.7'),
  Frecuencia(GrupoFrec.superficie, 'Superficie La Romana', 'MDLR', '121.6'),
  Frecuencia(GrupoFrec.superficie, 'Superficie Punta Cana', 'MDPC', '121.9'),
  Frecuencia(GrupoFrec.superficie, 'Superficie Santiago', 'MDST', '121.9'),
  Frecuencia(GrupoFrec.superficie, 'Superficie Puerto Plata', 'MDPP', '121.9'),
  Frecuencia(GrupoFrec.superficie, 'Superficie El Catey (Samaná)', 'MDCY', '121.7'),
  Frecuencia(GrupoFrec.superficie, 'Superficie Barahona', 'MDBH', '121.8'),
  Frecuencia(GrupoFrec.superficie, 'Autorizaciones Las Américas', 'MDSD', '121.25'),
  Frecuencia(GrupoFrec.superficie, 'Autorizaciones Punta Cana', 'MDPC', '121.65'),
  Frecuencia(GrupoFrec.acc, 'Control Santo Domingo, sector norte', '', '124.3'),
  Frecuencia(GrupoFrec.acc, 'Control Santo Domingo, sector sur', '', '125.65'),
  Frecuencia(GrupoFrec.acc, 'Santo Domingo Información', '', '126.9'),
];

List<Frecuencia> frecuenciasDe(GrupoFrec? grupo) => [for (final f in frecuencias) if (grupo == null || f.grupo == grupo) f];

/// Lo escrito, en kHz: vale 118.1, 118,1, 118.100, 1181 o «118 decimal 1».
/// null si no es una frecuencia.
int? kHzEscritos(String texto) {
  final cifras = texto.replaceAll(RegExp(r'\D'), '');
  if (cifras.length < 3 || cifras.length > 6) return null;
  // Con separador, la parte entera tiene que ser de tres cifras.
  final entera = RegExp(r'^\D*(\d+)').firstMatch(texto)!.group(1)!;
  if (entera.length != cifras.length && entera.length != 3) return null;
  return int.parse(cifras.padRight(6, '0'));
}

bool frecuenciaCorrecta(Frecuencia f, String texto) => kHzEscritos(texto) == kHzEscritos(f.mhz);

class PreguntaFrec {
  final Frecuencia frec;

  /// Se da la frecuencia y se pide la dependencia (solo al elegir).
  final bool alReves;

  /// Opciones al elegir; una sola es correcta. Vacía al escribir.
  final List<String> opciones;
  const PreguntaFrec(this.frec, {this.alReves = false, this.opciones = const []});

  String get enunciado => alReves ? '¿De quién es la ${frec.mhz}?' : '¿Cuál es la frecuencia de ${frec.dependencia}?';
  String get respuesta => alReves ? frec.dependencia : frec.mhz;
  bool correcta(String dicho) => alReves ? dicho == frec.dependencia : frecuenciaCorrecta(frec, dicho);
}

/// Una pregunta por frecuencia del grupo (null = todas), mezcladas. Al elegir,
/// la mitad va al revés: de la frecuencia a la dependencia.
List<PreguntaFrec> armarFrecuencias({GrupoFrec? grupo, bool escribir = false, Random? azar}) {
  final r = azar ?? Random();
  final lista = frecuenciasDe(grupo)..shuffle(r);
  return [for (final (i, f) in lista.indexed) escribir ? PreguntaFrec(f) : preguntaElegir(f, alReves: i.isOdd, azar: r)];
}

/// Cuatro opciones: primero las del mismo grupo. Ninguna otra tiene la misma
/// frecuencia (la 121.9 es de cuatro aeropuertos).
PreguntaFrec preguntaElegir(Frecuencia f, {required bool alReves, required Random azar}) {
  final otras = [...frecuencias]..shuffle(azar);
  final vistas = {f.mhz};
  final malas = [
    for (final x in [...otras.where((x) => x.grupo == f.grupo), ...otras.where((x) => x.grupo != f.grupo)])
      if (vistas.add(x.mhz)) x,
  ].take(3);
  return PreguntaFrec(f, alReves: alReves, opciones: [for (final x in [f, ...malas]) alReves ? x.dependencia : x.mhz]..shuffle(azar));
}

// Ejercicio «Radiotelefonía»: cómo se habla por la radio, no qué frase toca.
//
// Fuente única: RAD 10, Volumen II, «Procedimientos de Comunicaciones» (IDAC),
// enmienda 7, aplicable desde el 10/12/2025. Solo lo que usa un controlador de
// torre: 10.67, 10.69, 10.71, 10.79 y 10.81.

import 'dart:math';

import 'fraseologia_twr.dart';

enum TemaRtf implements TemaFrases {
  llamada('Llamadas y distintivos'),
  palabra('Palabras'),
  numero('Números y deletreo'),
  colacion('Colación y correcciones'),
  prueba('Prueba y falla de radio'),
  socorro('Socorro y urgencia');

  @override
  final String nombre;
  const TemaRtf(this.nombre);
}

/// 10.69 b).
const alfabetoRtf = {
  'A': 'Alfa', 'B': 'Bravo', 'C': 'Charlie', 'D': 'Delta', 'E': 'Echo', 'F': 'Foxtrot', 'G': 'Golf', 'H': 'Hotel', 'I': 'India', //
  'J': 'Juliett', 'K': 'Kilo', 'L': 'Lima', 'M': 'Mike', 'N': 'November', 'O': 'Oscar', 'P': 'Papá', 'Q': 'Quebec', 'R': 'Romeo',
  'S': 'Sierra', 'T': 'Tango', 'U': 'Uniform', 'V': 'Víctor', 'W': 'Whiskey', 'X': 'X-ray', 'Y': 'Yankee', 'Z': 'Zulu',
};

/// Como las escribe el micrófono en español.
const _oidas = {
  'J': ['julieta', 'juliet'], 'W': ['whisky', 'güisqui'], 'X': ['x ray', 'rayos x', 'exrey'], 'Y': ['yanqui', 'yanki'], 'K': ['quilo'], //
  'U': ['uniforme'], 'N': ['noviembre'], 'C': ['charli', 'charly'], 'Q': ['quebeck'],
};

const _malDeletreo = {
  'H': 'Habana', 'K': 'Karina', 'Q': 'Quito', 'Y': 'Yogur', 'V': 'Venezuela', 'X': 'Xilófono', 'P': 'París', 'J': 'Julio', 'C': 'Carlos', //
  'W': 'Walter', 'U': 'Uruguay', 'N': 'Norte', 'Z': 'Zapato', 'G': 'Gato', 'S': 'Santiago', 'D': 'Dedo', 'L': 'Luna', 'M': 'María',
};

final ejercicioRadiotelefonia = EjercicioFrases(
  titulo: 'Radiotelefonía',
  intro: 'Cómo se habla por la radio. Elija entre cuatro, o hable: entonces salen solo las que tienen una frase que decir. La que falle vuelve al final.',
  documento: 'RAD 10 Vol. II',
  fuente: 'RAD 10, Volumen II (IDAC), enmienda 7, aplicable desde el 10/12/2025. Confirme que no haya una posterior.',
  temas: TemaRtf.values,
  banco: bancoRtf,
  armar: _armar,
  elegirPrimero: true,
  apuntes: {
    TemaRtf.numero: alfabetoRtf.entries.map((e) => '${e.key} ${e.value}').join(' · '),
    TemaRtf.prueba: 'Legibilidad: 1 ilegible · 2 legible de vez en cuando · 3 legible con dificultad · 4 legible · 5 perfectamente legible',
    TemaRtf.socorro:
        'Prioridad: 1 socorro (MAYDAY) · 2 urgencia (PAN, PAN) · 3 radiogoniometría · 4 seguridad de los vuelos · 5 meteorología · 6 regularidad de los vuelos',
  },
);

/// El tema entero, o dos de cada uno.
List<PreguntaTwr> _armar(TemaFrases? tema, Random azar, bool soloHabladas) {
  final todas = bancoRtf(azar).where((q) => q.hablada || !soloHabladas).toList()..shuffle(azar);
  if (tema != null) return [for (final q in todas) if (q.fase == tema) q];
  return [for (final t in TemaRtf.values) ...todas.where((q) => q.fase == t).take(2)]..shuffle(azar);
}

ParteTwr _p(String frase, [List<String> otras = const []]) => ParteTwr(frase, [frase, ...otras]);

/// De reglamento: solo se elige.
PreguntaTwr _regla(String id, TemaRtf tema, String seccion, String pregunta, String buena, List<String> malas,
        {String nota = '', String instruccion = '', String piloto = ''}) =>
    PreguntaTwr(
        id: id, fase: tema, seccion: seccion, situacion: pregunta, indicativo: '', partes: const [], modelo: buena, malas: malas, nota: nota, instruccion: instruccion, piloto: piloto);

/// Con frase: se dice o se elige. [a] vacío = no lleva distintivo de aeronave.
PreguntaTwr _frase(String id, TemaRtf tema, String seccion, String a, String situacion, List<ParteTwr> partes, String modelo, List<String> malas,
    {String nota = '', String instruccion = '', String piloto = '', bool enOrden = false, List<String> noDecir = const []}) {
  String con(String f) => a.isEmpty ? '$f.' : '$a, $f.';
  return PreguntaTwr(
      id: id, fase: tema, seccion: seccion, situacion: situacion, indicativo: a, partes: partes, modelo: con(modelo), malas: [for (final m in malas) con(m)], //
      nota: nota, instruccion: instruccion, piloto: piloto, enOrden: enOrden, noDecir: noDecir);
}

PreguntaTwr _deletrear(String id, String letras) {
  final bien = [for (final l in letras.split('')) alfabetoRtf[l]!];
  return PreguntaTwr(
    id: id,
    fase: TemaRtf.numero,
    seccion: '10.69 b)',
    situacion: 'Deletree «$letras».',
    indicativo: '',
    partes: [for (final (i, l) in letras.split('').indexed) _p(bien[i], _oidas[l] ?? const [])],
    enOrden: true,
    modelo: '${bien.join(', ')}.',
    malas: [for (final (i, l) in letras.split('').indexed) '${([...bien]..[i] = _malDeletreo[l]!).join(', ')}.'],
  );
}

List<PreguntaTwr> bancoRtf(Random r) {
  T uno<T>(List<T> l) => l[r.nextInt(l.length)];
  final a = uno(['Copa 242', 'Avianca 121', 'Sky High 717', 'República 651']);
  final n = a.split(' ').last;
  final p = uno(['18', '36']), otra = p == '18' ? '36' : '18';
  final viento = uno(['150', '170', '190']);
  const l = TemaRtf.llamada, w = TemaRtf.palabra, m = TemaRtf.numero, c = TemaRtf.colacion, x = TemaRtf.prueba, s = TemaRtf.socorro;
  const aqui = 'Las Américas Torre';
  PreguntaTwr significa(String id, String significado, String buena, List<String> malas, {String nota = ''}) =>
      _regla(id, w, '10.69 d) 8)', '¿Con qué palabra se dice «$significado»?', buena, malas, nota: nota);

  return [
    // Llamadas y distintivos
    _frase('contestar', l, '10.69 d) 8) y f) 3)', a, 'Primera llamada de un avión que está en el punto de espera. Contéstele sin una palabra que pueda entender como permiso para avanzar.',
        [ParteTwr('Después del suyo, su estación: $aqui', ['$n $aqui', '$n Torre Las Américas'])], aqui, ['prosiga', 'continúe', 'Torre, prosiga'],
        piloto: '$aqui, $a.', noDecir: ['prosiga', 'continúe'],
        nota: 'Primero a quién se llama y después quién llama. «Prosiga» no se usa si puede entenderse mal; se contesta con los dos distintivos.'),
    _frase('desconocida', l, '10.69 f) 3) ii) D)', '', 'Alguien llama a la torre y no se entendió quién. Contéstele.',
        [_p('estación que llama a $aqui', ['estación que llama a Torre Las Américas']), _p('repita su distintivo de llamada', ['repita distintivo de llamada', 'repita su distintivo'])],
        'Estación que llama a $aqui, repita su distintivo de llamada', ['Aeronave llamando, ¿quién es?', '$aqui, prosiga con su mensaje', 'Estación que llama, espere en frecuencia'],
        piloto: '$aqui… cuatro dos…', enOrden: true),
    _frase('todas', l, '10.69 f) 3) ii) B)', '', 'Tiene que avisar a todos los que estén en la frecuencia de que la pista $p está cerrada.',
        [_p('a todas las estaciones'), _p(aqui, ['Torre Las Américas']), _p('pista $p cerrada', ['pista $p está cerrada'])], 'A todas las estaciones, $aqui, pista $p cerrada',
        ['Atención todos, pista $p cerrada', '$aqui, a todas las estaciones, pista $p cerrada', 'A todas las estaciones, pista $p cerrada'],
        enOrden: true, nota: 'Llamada general y después quién llama. No se espera respuesta.'),
    _regla('completos', l, '10.69 f) 3) ii) A)', '¿Qué distintivos se usan al establecer la comunicación?', 'Los completos, siempre', ['Los abreviados, para ir más rápido', 'Solo el de la torre', 'El que prefiera el piloto']),
    _regla('quien_abrevia', l, '10.69 f) 3) iii) A)', '¿Cuándo puede el piloto usar su distintivo abreviado?', 'Después de que la torre lo haya llamado así',
        ['Desde la primera llamada', 'Cuando haya mucho tránsito', 'Cuando ya esté en tierra'],
        nota: 'Antes tiene que haber comunicación satisfactoria y ningún riesgo de confusión.'),
    _regla('abreviar_vuelo', l, '10.69 f) 2) ii)', '¿Cómo se abrevia «$a», aerolínea y número de vuelo?', 'No se abrevia', [a.split(' ').first, n, '${a.split(' ').first} ${n.substring(1)}'],
        nota: 'El tipo c), empresa más identificación del vuelo, va siempre completo.'),
    _regla('abreviar_matricula', l, '10.69 f) 2) ii)', 'Una avioneta usa su matrícula, HI1099. ¿Cuál es un distintivo abreviado válido?', 'Hotel 99', ['India 10', '99', 'Hotel India'],
        nota: 'El primer carácter y, por lo menos, los dos últimos.'),
    _regla('no_transmitir', l, '10.69 f) 3) i) A)', '¿Cuándo no se le transmite a un avión, salvo por seguridad?', 'En el despegue, la última parte de la final y el recorrido de aterrizaje',
        ['En el retroceso, el rodaje y el punto de espera', 'En el tramo a favor del viento y en el básico', 'En el ascenso, después de cambiar de frecuencia']),
    _regla('varias', l, '10.67 i)', 'Tres aviones llaman a la vez. ¿Quién decide en qué orden hablan?', 'La torre', ['El que está más cerca de la pista', 'El primero que repita la llamada', 'El de mayor estela turbulenta']),
    _regla('diez_segundos', l, '10.67 h)', 'Un avión llama a la torre y no le contestan. ¿Cuánto debe esperar para volver a llamar?', 'Por lo menos 10 segundos', ['Nada, repite enseguida', 'Por lo menos 1 minuto', 'Por lo menos 5 minutos'],
        nota: 'La torre puede estar preparándose para contestar.'),
    _regla('superficie', l, '10.69 f) 1) ii)', '¿Con qué nombre se identifica el control del movimiento en la superficie?', 'Control Terrestre', ['Plataforma', 'Rodaje', 'Entrega'],
        nota: 'Plataforma es el control de la plataforma y Entrega, el de las autorizaciones.'),
    _regla('distintivo_autorizacion', l, '10.69 f) 3) iii) C)', 'Ya está hablando con el avión y le da una autorización. ¿Lleva el distintivo?',
        'Sí: al darla y al colacionarla', ['No: la comunicación ya está establecida', 'Solo cuando la da la torre', 'Solo cuando la colaciona el piloto'],
        nota: 'En lo demás se puede seguir sin repetirlo hasta terminar el contacto.'),
    _regla('idioma', l, '10.69 a)', 'Un avión extranjero pide que le hablen en inglés. ¿Qué hace?', 'Le habla en inglés', ['Sigue en español: es el idioma del país', 'Lo pasa a otra frecuencia', 'Le pide que busque un traductor'],
        nota: 'Se usa el inglés a petición de la aeronave en los aeropuertos designados y las rutas internacionales.'),

    // Palabras
    _frase('espere', w, '10.69 d) 8)', a, 'Le pide algo y usted necesita un momento para resolverlo. Dígale que usted lo llamará.', [_p('espere')], 'espere', ['prosiga', 'recibido', 'aprobado'],
        piloto: 'Torre, $a, solicito cambio de pista.', nota: '«Espere» no aprueba ni niega.'),
    _frase('afirmo', w, '10.69 d) 8)', a, 'Le pregunta si la pista en uso es la $p. Sí lo es: contéstele.', [_p('afirmo')], 'afirmo', ['recibido', 'comprendido', 'aprobado'],
        piloto: 'Torre, $a, ¿la pista en uso es la $p?', nota: '«Recibido» nunca sirve para contestar sí o no.'),
    _frase('imposible', w, '10.69 d) 8)', a, 'Pide algo que usted no puede cumplir porque hay tránsito en final. Use la palabra que significa «no puedo cumplir su solicitud» y dé el motivo.',
        [_p('imposible'), _p('tránsito en final')], 'imposible, tránsito en final', ['espere, tránsito en final', 'anule, tránsito en final', 'imposible'],
        piloto: 'Torre, $a, solicito cruzar la pista.', nota: '«Imposible» normalmente va seguido del motivo.'),
    _frase('hable_lento', w, '10.69 d) 8)', a, 'Habla tan rápido que cuesta seguirlo. Pídale que baje la velocidad.', [_p('hable más lento')], 'hable más lento', ['espere', 'repito', 'dos veces cada palabra']),
    _frase('repita', w, '10.69 h) 4)', a, 'Dio su posición y usted no la entendió. Pídale solo esa parte.', [_p('repita posición', ['repita su posición', 'repita la posición'])], 'repita posición',
        ['repito posición', 'colacione posición', 'compruebe posición'], nota: '«Repita» lo pide; «repito» lo dice quien vuelve a transmitir.'),
    significa('recibido', 'He recibido toda su transmisión anterior', 'Recibido', ['Comprendido', 'Correcto', 'Afirmo'], nota: 'No sirve donde hace falta colación, «afirmo» o «negativo».'),
    significa('comprendido', 'He comprendido su mensaje y procederé de acuerdo', 'Comprendido', ['Recibido', 'Afirmo', 'Correcto'], nota: 'Es el «wilco» del inglés: además de oír, promete cumplir.'),
    significa('colacione', 'Repítame todo este mensaje exactamente como lo haya recibido', 'Colacione', ['Repita', 'Acuse recibo', 'Confirme']),
    significa('acuse', 'Comuníqueme si ha recibido y comprendido este mensaje', 'Acuse recibo', ['Colacione', 'Notifique', 'Compruebe']),
    significa('aprobado', 'Autorización concedida para la medida propuesta', 'Aprobado', ['Correcto', 'Comprendido', 'Afirmo']),
    significa('cancele', 'Anular la autorización transmitida anteriormente', 'Cancele', ['Anule', 'Negativo', 'Corrección'], nota: '«Anule» es «haga caso omiso de esto».'),
    significa('anule', 'Haga caso omiso de esto', 'Anule', ['Cancele', 'Negativo', 'Imposible'], nota: '«Cancele» anula una autorización ya dada.'),
    significa('confirme', 'Solicito verificación de la autorización, instrucción o información', 'Confirme', ['Colacione', 'Compruebe', 'Correcto'],
        nota: '«Compruebe» es solo para examinar un sistema o procedimiento.'),
    significa('separacion', 'Separo mensajes para distintas aeronaves en un ambiente muy atareado', 'Separación, separación', ['Cambio', 'Terminado', 'A todas las estaciones'], nota: 'Es el «break, break» del inglés.'),
    _regla('cambio', w, '10.69 d) 8)', '¿Se dice «cambio» o «terminado» al acabar de hablar por VHF?', 'Normalmente no', ['Sí, siempre', '«Cambio» sí, «terminado» no', 'Solo con aviones de aerolínea']),

    // Números y deletreo
    _deletrear('deletreo_1', uno(['HKQ', 'YVX', 'HPJ'])),
    _deletrear('deletreo_2', uno(['CWU', 'NZG', 'SLD'])),
    _regla('frecuencia', m, '10.69 c) 1)', '¿Cómo se dice la frecuencia 118.1?', 'Uno uno ocho decimal uno', ['Ciento dieciocho decimal uno', 'Uno uno ocho punto uno', 'Uno dieciocho uno'],
        nota: 'Cada cifra por separado y la palabra «decimal».'),
    _regla('altitud', m, '10.69 c) 1) v)', '¿Cómo se dice una altitud de 2500 pies?', 'Dos mil cinco cientos pies', ['Dos cinco cero cero pies', 'Veinticinco cientos pies', 'Dos decimal cinco mil pies'],
        nota: 'La cifra de los millares, «mil», la de las centenas y «cientos».'),
    _regla('altitud_diez', m, '10.69 c) 1) v)', '¿Cómo se dice una altitud de 12 000 pies?', 'Uno dos mil pies', ['Doce mil pies', 'Uno dos cero cero cero pies', 'Ciento veinte pies']),
    _regla('nivel', m, '10.69 c) 1) ii)', '¿Cómo se dice el nivel de vuelo 180?', 'Nivel de vuelo uno ocho cero', ['Nivel de vuelo ciento ochenta', 'Nivel de vuelo uno ochenta', 'Nivel de vuelo dieciocho mil']),
    _regla('nivel_redondo', m, '10.69 c) 1) ii)', '¿Cómo se dice el nivel de vuelo 200?', 'Nivel de vuelo dos cientos', ['Nivel de vuelo dos cero cero', 'Nivel de vuelo veinte', 'Nivel de vuelo dos mil'],
        nota: 'Las centenas redondas llevan «cientos»; el 100 es «cien».'),
    _regla('altimetro', m, '10.69 c) 1) iii)', '¿Cómo se dice un reglaje de altímetro de 1013?', 'Uno cero uno tres', ['Mil trece', 'Diez trece', 'Uno mil trece'], nota: 'La excepción es 1000, que se dice «mil».'),
    _regla('transpondedor', m, '10.69 c) 1) iv)', '¿Cómo se dice el código de transpondedor 7600?', 'Siete seis cero cero', ['Setenta y seis cero cero', 'Siete mil seis cientos', 'Setenta y seis cientos'],
        nota: 'Solo los millares redondos cambian: 2000 es «dos mil».'),
    _regla('reloj', m, '10.69 c) 1) vi)', 'Hay tránsito en la posición de las 11 del reloj. ¿Cómo se dice?', 'A las once', ['A las uno uno', 'A las veintitrés', 'A la izquierda once'], nota: 'Diez, once y doce se dicen enteros.'),
    _regla('hora', m, '10.69 c) 1) viii)', 'Son las 14:35 y no hay riesgo de confusión. ¿Cómo basta con decirlo?', 'Tres cinco', ['Treinta y cinco', 'Catorce treinta y cinco', 'Dos y treinta y cinco'],
        nota: 'Los minutos, cifra por cifra. Si puede haber confusión, se incluye la hora.'),
    _regla('velocidad', m, '10.69 d) 3) ii)', '¿Cuál es la velocidad máxima al hablar?', '100 palabras por minuto', ['60 palabras por minuto', '150 palabras por minuto', '200 palabras por minuto'],
        nota: 'Más despacio si el piloto tiene que anotar.'),
    _regla('tono', m, '10.69 d)', '¿Cómo se habla por la radio?', 'Conciso, tono normal y volumen constante', ['Fuerte y rápido, para ahorrar tiempo', 'Subiendo la voz en lo importante', 'Deletreando siempre los nombres'],
        nota: 'Una pausa pequeña antes y después de las cifras ayuda a entenderlas.'),

    // Colación y correcciones
    _frase('colacion_pista', c, '10.69 h) 4) vi)', a, 'La colación tiene un error. Corríjala.', [_p('negativo'), _p('repito'), _p('pista $p')], 'negativo, repito, pista $p',
        ['corrección, pista $p', 'negativo, repito, pista $otra', 'recibido, pista $p'],
        instruccion: '$a, ruede a punto de espera, pista $p.', piloto: 'Ruedo a punto de espera, pista $otra, $a.', enOrden: true, nota: 'Al terminar la colación: «negativo, repito» y la versión correcta de lo que falló.'),
    _frase('colacion_frecuencia', c, '10.69 h) 4) vi)', a, 'La colación tiene un error. Corríjala.', [_p('negativo'), _p('repito'), _p('121.9')], 'negativo, repito, 121.9',
        ['corrección, 121.9', 'afirmo, 121.7', 'negativo, repito, 121.7'],
        instruccion: '$a, contacte control terrestre 121.9.', piloto: 'Control terrestre 121.7, $a.', enOrden: true),
    _frase('correccion', c, '10.69 h) 4) i)', a, 'Usted se equivocó: el viento es de 12 nudos, no de 8. Corríjase.', [_p('corrección'), _p('viento $viento grados 12 nudos', ['viento $viento grados con 12 nudos'])],
        'corrección, viento $viento grados 12 nudos', ['negativo, viento $viento grados 12 nudos', 'repito, viento $viento grados 12 nudos', 'anule, viento $viento grados 12 nudos'],
        instruccion: '$a, viento $viento grados 8 nudos.', enOrden: true, nota: '«Negativo, repito» corrige al piloto; «corrección» corrige lo que dijo uno mismo.'),
    _frase('pedir_colacion', c, '10.69 d) 8)', a, 'Esa respuesta no basta. Pídale que le repita la instrucción como la recibió.', [_p('colacione')], 'colacione', ['correcto', 'acuse recibo', 'repito'],
        instruccion: '$a, mantenga fuera de pista $p.', piloto: 'Recibido, $a.', nota: '«Recibido» no se acepta donde hace falta colacionar.'),
    _regla('colacion_final', c, '10.69 h) 2) ii)', '¿Con qué termina el piloto la colación?', 'Con su distintivo de llamada', ['Con «recibido»', 'Con «cambio»', 'Con el nombre de la torre']),
    _regla('duda', c, '10.69 h) 4) iv)', 'Duda de haber oído bien un mensaje. ¿Qué hace?', 'Pide que lo repitan, entero o en parte', ['Acusa recibo y lo comprueba después', 'Contesta «comprendido»', 'Espera a que el piloto vuelva a llamar'],
        nota: 'No se acusa recibo sin estar seguro de haber recibido bien.'),
    _regla('dificil', c, '10.69 h) 4) iii)', 'Cree que al piloto le costará recibir el mensaje. ¿Qué hace?', 'Transmite dos veces lo más importante', ['Lo dice más rápido, antes de perderlo', 'Lo grita', 'Espera a que mejore la recepción']),

    // Prueba y falla de radio
    _frase('prueba_5', x, '10.69 g)', a, 'Lo oye perfectamente. Contéstele la prueba de radio.', [ParteTwr('Su estación: $aqui', ['$n $aqui', '$n Torre Las Américas']), _p('legibilidad 5', ['le recibo 5', 'lo recibo 5'])],
        '$aqui, legibilidad 5', ['$aqui, legibilidad 1', 'legibilidad 5', 'le oigo fuerte y claro'],
        piloto: '$aqui, $a, verificación radio, 118.1.', nota: 'Distintivo de la aeronave, el de la torre y la legibilidad, del 1 al 5.'),
    _frase('prueba_3', x, '10.69 g)', a, 'Lo entiende, pero con dificultad. Contéstele la prueba de radio.',
        [ParteTwr('Su estación: $aqui', ['$n $aqui', '$n Torre Las Américas']), _p('legibilidad 3', ['le recibo 3', 'lo recibo 3'])], '$aqui, legibilidad 3',
        ['$aqui, legibilidad 2', '$aqui, legibilidad 4', '$aqui, le oigo regular'],
        piloto: '$aqui, $a, verificación radio, 118.1.', nota: '2 es legible de vez en cuando; 3, con dificultad; 4, legible.'),
    _regla('escala', x, '10.69 g) 4)', '¿Qué significa «legibilidad 1»?', 'Ilegible', ['Perfectamente legible', 'Legible con dificultad', 'Legible de vez en cuando']),
    _regla('prueba_tiempo', x, '10.67 f)', '¿Cuánto puede durar, como máximo, una señal de prueba?', '10 segundos', ['30 segundos', '1 minuto', 'Lo que haga falta'], nota: 'Números hablados y después el distintivo de quien prueba.'),
    _regla('no_contesta', x, '10.79 b) 1)', 'Un avión no contesta en ninguna de sus frecuencias. ¿Qué hace?', 'Pide a otras estaciones y aviones que lo llamen',
        ['Espera a que aterrice', 'Le autoriza a ciegas el aterrizaje', 'Cierra la frecuencia'], nota: 'También pueden retransmitirle los mensajes.'),
    _regla('ciegas', x, '10.79 b) 4)', '¿Se le transmiten a ciegas autorizaciones de control a un avión que no contesta?', 'No, salvo que lo pida quien las originó', ['Sí, dos veces cada una', 'Sí, pero solo en 121,5', 'Sí, si está en final']),
    _regla('falla_receptor', x, '10.79 a) 4)', 'Un piloto dice «transmitiendo a ciegas debido a falla de receptor». ¿Qué le pasa?', 'Transmite, pero no puede oírlo a usted',
        ['Lo oye, pero no puede transmitir', 'No ve la pista', 'Perdió el transpondedor'], nota: 'Dirá cada mensaje completo dos veces y la hora de su próxima transmisión.'),
    _regla('emergencia', x, '10.71 c)', '¿Cuándo se escucha 121,5 en una dependencia que tiene esa frecuencia?', 'Siempre, durante las horas de servicio', ['Solo si hay una emergencia', 'Cuando un avión deja de contestar', 'Cinco minutos cada hora']),

    // Socorro y urgencia
    _frase('silencio', s, '10.81 b) 3)', '', 'Usted controla el tráfico de socorro y otros siguen hablando. Imponga silencio a todos.',
        [_p('a todas las estaciones'), _p('cese de transmitir', ['cesen de transmitir']), _p('MAYDAY', ['mayday mayday', 'mey dey', 'mei dei', 'may day'])], 'A todas las estaciones, cese de transmitir, MAYDAY',
        ['A todas las estaciones, silencio, por favor', 'A todas las estaciones, esperen, PAN, PAN', 'A todas las estaciones, cambien de frecuencia'], enOrden: true),
    _frase('fin_socorro', s, '10.81 b) 5) iii)', '', 'El avión anuló el peligro y usted ya tiene la autorización para terminar el silencio. Dígaselo a todos.',
        [_p('a todas las estaciones'), _p('tráfico de socorro terminado')], 'A todas las estaciones, $aqui, tráfico de socorro terminado',
        ['A todas las estaciones, $aqui, MAYDAY cancelado', 'A todas las estaciones, $aqui, ya pueden hablar', 'A todas las estaciones, $aqui, frecuencia libre'], enOrden: true,
        nota: 'Lo anuncia solo la estación que controla las comunicaciones de socorro.'),
    _regla('mayday_primero', s, '10.81 b) 2)', 'Un avión le transmite MAYDAY. ¿Qué hace primero?', 'Acusa recibo inmediatamente', ['Llama a la aerolínea', 'Espera a que dé todos los datos', 'Lo pasa a otra frecuencia'],
        nota: 'Después se hace cargo de las comunicaciones, informa a la dependencia ATS y avisa a otras estaciones.'),
    _regla('peligro', s, '10.81 a) 1)', '¿Qué distingue el peligro (MAYDAY) de la urgencia (PAN, PAN)?', 'El peligro exige ayuda inmediata', ['El peligro es solo por fallo de motor', 'La urgencia solo la declara la torre', 'La urgencia es más grave']),
    _regla('prioridad', s, '10.67 k)', 'Llegan a la vez. ¿Cuál se atiende primero?', 'MAYDAY', ['PAN, PAN MEDICAL', 'Un aviso meteorológico', 'Una solicitud de rodaje'],
        nota: 'Socorro, urgencia, radiogoniometría, seguridad de los vuelos, meteorología y regularidad.'),
    _regla('medical', s, '10.81 c) 4)', '¿Qué indica «PAN, PAN MEDICAL»?', 'Un transporte sanitario protegido', ['Un pasajero mareado', 'Que la torre necesita un médico', 'Un avión en peligro inminente'],
        nota: 'Protegido por los Convenios de Ginebra.'),
    _regla('datos', s, '10.81 b) 1)', 'Después de la estación y la identificación, ¿qué dice un mensaje de socorro?', 'La naturaleza del peligro y la intención del piloto',
        ['El número de pasajeros y el combustible', 'El aeropuerto de salida y el de destino', 'La aerolínea y el tipo de avión'], nota: 'Termina con la posición, el nivel y el rumbo.'),
    _regla('minimo', s, '10.81 a) 3)', '¿Cuánto se le habla a un avión en peligro?', 'Lo mínimo que exija la situación', ['Todo lo posible, para acompañarlo', 'Nada, hasta que aterrice', 'Una vez por minuto']),
    _regla('otras_estaciones', s, '10.81 b) 4)', 'Oye un MAYDAY que atiende otra estación y usted no puede ayudar. ¿Qué hace?', 'Sigue escuchando hasta que sea evidente que lo auxilian',
        ['Deja la frecuencia', 'También acusa recibo', 'Pide datos al avión'], nota: 'Sin transmitir en esa frecuencia.'),
  ];
}

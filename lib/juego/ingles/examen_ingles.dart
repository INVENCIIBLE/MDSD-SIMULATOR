// Examen de inglés de la sección secreta: las 50 preguntas del examen en
// papel (fotos de Moodle), con la respuesta correcta y una explicación corta.
// Donde la foto trae una corrección en rojo, manda la corrección.

import 'dart:math';

/// Código de 6 dígitos que abre la sección secreta.
const codigoSeccionSecreta = '252500';

bool codigoSecretoValido(String texto) => texto.trim() == codigoSeccionSecreta;

class PreguntaIngles {
  final int n;
  final String tema;
  final String enunciado; // «___» marca cada hueco
  final List<String> opciones;
  final Set<int> correctas; // casi siempre una; la 38 acepta dos
  final String explicacion;

  const PreguntaIngles({
    required this.n,
    required this.tema,
    required this.enunciado,
    required this.opciones,
    required this.correctas,
    required this.explicacion,
  });

  int get correcta => correctas.first;
  bool esCorrecta(int? opcion) => opcion != null && correctas.contains(opcion);
}

/// Mezcla el orden de las preguntas y, si [opciones], también el de sus
/// opciones (ajustando cuáles son las correctas).
List<PreguntaIngles> mezclarExamen(List<PreguntaIngles> base, {bool opciones = false, Random? azar}) {
  final r = azar ?? Random();
  final lista = [...base]..shuffle(r);
  if (!opciones) return lista;
  return [
    for (final p in lista)
      () {
        final orden = List<int>.generate(p.opciones.length, (i) => i)..shuffle(r);
        return PreguntaIngles(
          n: p.n,
          tema: p.tema,
          enunciado: p.enunciado,
          opciones: [for (final i in orden) p.opciones[i]],
          correctas: {for (var k = 0; k < orden.length; k++) if (p.correctas.contains(orden[k])) k},
          explicacion: p.explicacion,
        );
      }(),
  ];
}

const examenIngles = <PreguntaIngles>[
  PreguntaIngles(n: 1, tema: 'Wh- questions', enunciado: '___ are you from?', opciones: ['Where', 'How', 'Why', 'When'], correctas: {0},
      explicacion: '«Where» pregunta por el lugar: Where are you from? = ¿De dónde eres?'),
  PreguntaIngles(n: 2, tema: 'Possessives', enunciado: '___ ring is this? It\'s ___.', opciones: ['Whose… my', 'What… your', 'Whose… Mary\'s', 'Who… hers'], correctas: {2},
      explicacion: '«Whose» pregunta de quién es algo. La respuesta necesita un posesivo completo: It\'s Mary\'s (de Mary). «It\'s my» queda incompleto.'),
  PreguntaIngles(n: 3, tema: 'Demonstratives', enunciado: '___ are my books.', opciones: ['That', 'These', 'This', 'But'], correctas: {1},
      explicacion: '«Books» es plural y el verbo es «are»: plural cercano = These. This/That son singulares.'),
  PreguntaIngles(n: 4, tema: 'Modals', enunciado: '___ you lend me your pencil?', opciones: ['Can', 'Why', 'May', 'Might'], correctas: {0},
      explicacion: 'Para pedirle algo a otra persona: Can you…? «May» se usa con I/we (May I…?), no con you.'),
  PreguntaIngles(n: 5, tema: 'Subject pronouns', enunciado: '___ is a dog.', opciones: ['She', 'He', 'They', 'It'], correctas: {3},
      explicacion: 'Para animales y cosas en general se usa «It».'),
  PreguntaIngles(n: 6, tema: 'Possessive adjectives', enunciado: '___ name is Juan.', opciones: ['Her', 'He\'s', 'Their', 'His'], correctas: {3},
      explicacion: 'Juan es hombre: su nombre = His name. «He\'s» es «he is».'),
  PreguntaIngles(n: 7, tema: 'Simple past', enunciado: '___ she ___ the food?', opciones: ['Did… ate', 'Did… eated', 'Did… eat', 'Do… ate'], correctas: {2},
      explicacion: 'Con «Did» el verbo va en forma base: Did she eat…? Nunca «did… ate».'),
  PreguntaIngles(n: 8, tema: 'Verb to be', enunciado: '___ you married?', opciones: ['Is', 'Was', 'Am', 'Are'], correctas: {3},
      explicacion: 'Con «you» el verbo to be es «are»: Are you married?'),
  PreguntaIngles(n: 9, tema: 'Offers', enunciado: '___ I get you another piece of cake? Yes, please.', opciones: ['I\'ll', 'Could', 'Would', 'Did'], correctas: {1},
      explicacion: 'Ofrecer algo con cortesía: Could I get you…? (¿Le puedo traer…?).'),
  PreguntaIngles(n: 10, tema: 'There is / there are', enunciado: '___ aren\'t ___ tables.', opciones: ['There… any', 'There… some', 'There… much', 'They… much'], correctas: {0},
      explicacion: 'En negativo se usa «any»: There aren\'t any tables. «Much» es para incontables.'),
  PreguntaIngles(n: 11, tema: 'Possessive adjectives', enunciado: '___ names are Pedro and Graciela.', opciones: ['Them', 'They\'re', 'They', 'Their'], correctas: {3},
      explicacion: 'Posesivo de «they» = Their (sus nombres). «They\'re» es «they are».'),
  PreguntaIngles(n: 12, tema: 'Quantifiers', enunciado: 'Are there ___ hot dogs on the table?', opciones: ['any', 'many', 'a lot', 'some'], correctas: {0},
      explicacion: 'En preguntas generales se usa «any»: Are there any…?'),
  PreguntaIngles(n: 13, tema: 'Reflexive pronouns', enunciado: 'Did they hear ___ on the cassette player?', opciones: ['mine', 'themself', 'themselves', 'our'], correctas: {2},
      explicacion: 'Reflexivo de «they» = themselves. «Themself» no se usa aquí.'),
  PreguntaIngles(n: 14, tema: 'Expressions', enunciado: 'Give my ___ to your family.', opciones: ['regards', 'night', 'happiness', 'hello'], correctas: {0},
      explicacion: 'Expresión fija: Give my regards to… = Dale mis saludos a…'),
  PreguntaIngles(n: 15, tema: 'Present perfect', enunciado: 'Have you finished the work ___? Yes, I\'ve ___ done it.', opciones: ['yet… never', 'yet… already', 'still… already', 'yet… still'], correctas: {1},
      explicacion: '«Yet» al final de preguntas; «already» en afirmativo, entre have y el participio.'),
  PreguntaIngles(n: 16, tema: 'Vocabulary', enunciado: 'He was so impolite with dad, he should ___.', opciones: ['congratulate', 'refuse', 'apologize', 'agree'], correctas: {2},
      explicacion: 'Fue maleducado, así que debería disculparse: apologize.'),
  PreguntaIngles(n: 17, tema: 'Adverbs', enunciado: 'How did he walk? He walked ___.', opciones: ['hard', 'hardly', 'slowly', 'slow'], correctas: {2},
      explicacion: 'El verbo «walked» pide un adverbio de modo: slowly. «Hardly» significa «apenas».'),
  PreguntaIngles(n: 18, tema: 'Do / does', enunciado: 'How many children ___ they ___?', opciones: ['do… has', 'do… have', 'does… have', 'does… has'], correctas: {1},
      explicacion: 'Con «they» se usa «do», y después el verbo en forma base: have.'),
  PreguntaIngles(n: 19, tema: 'Present perfect', enunciado: 'I have ___ to Spain.', opciones: ['to see', 'a book', 'seen', 'been'], correctas: {3},
      explicacion: 'Haber estado en un lugar: have been to. «Seen» no va con «to».'),
  PreguntaIngles(n: 20, tema: 'Object pronouns', enunciado: 'I love ___.', opciones: ['she', 'him', 'he', 'my'], correctas: {1},
      explicacion: 'Después del verbo va un pronombre objeto: him (a él).'),
  PreguntaIngles(n: 21, tema: 'Past continuous', enunciado: 'I was listening to the radio ___ I was taking a shower.', opciones: ['what', 'when', 'while', 'whose'], correctas: {2},
      explicacion: 'Dos acciones largas al mismo tiempo se unen con «while» (mientras).'),
  PreguntaIngles(n: 22, tema: 'Verb to be (past)', enunciado: 'I ___ sick.', opciones: ['is', 'do', 'were', 'was'], correctas: {3},
      explicacion: 'Pasado de to be con «I» = was.'),
  PreguntaIngles(n: 23, tema: 'Verb to be', enunciado: 'I ___ Maria.', opciones: ['is', 'has', 'are', 'am'], correctas: {3},
      explicacion: 'Con «I» el verbo to be es «am»: I am Maria.'),
  PreguntaIngles(n: 24, tema: 'Reporting verbs', enunciado: 'I ___ you to keep exercising if you didn\'t want to gain weight.', opciones: ['warned', 'threaten', 'said', 'tell'], correctas: {0},
      explicacion: 'Estructura «warn someone to do something» en pasado: I warned you to… «Said» no lleva persona directa.'),
  PreguntaIngles(n: 25, tema: 'Going to', enunciado: 'I\'m ___ to travel tomorrow.', opciones: ['will', 'going', 'go', 'today'], correctas: {1},
      explicacion: 'Planes: am/is/are + going to + verbo.'),
  PreguntaIngles(n: 26, tema: 'Since / for', enunciado: 'I\'ve lived here ___ 1994.', opciones: ['since', 'for', 'in', 'on'], correctas: {0},
      explicacion: '«Since» + punto de inicio (1994); «for» + duración (for 30 years).'),
  PreguntaIngles(n: 27, tema: 'Phrasal verbs', enunciado: 'If you don\'t ___ you\'re going to arrive late!', opciones: ['look for', 'hesitate', 'wait a minute', 'hurry up'], correctas: {3},
      explicacion: '«Hurry up» = apurarse. Si no te apuras, llegas tarde.'),
  PreguntaIngles(n: 28, tema: 'Present perfect', enunciado: 'Jack and Jill have ___ each other for a long time.', opciones: ['known', 'saw', 'knowing', 'eaten'], correctas: {0},
      explicacion: 'Have + participio: know → known.'),
  PreguntaIngles(n: 29, tema: 'Prepositions of place', enunciado: 'John is ___ the airport.', opciones: ['at', 'on', 'with', 'for'], correctas: {0},
      explicacion: '«At» para un punto o lugar concreto: at the airport, at school.'),
  PreguntaIngles(n: 30, tema: 'Comparatives', enunciado: 'Lisa is pretty but Jane is ___.', opciones: ['prettiest', 'prettier', 'prettyer', 'more pretty'], correctas: {1},
      explicacion: 'Adjetivo corto terminado en -y: pretty → prettier (la y cambia a i).'),
  PreguntaIngles(n: 31, tema: 'Prepositions of place', enunciado: 'Santo Domingo is ___ the Dominican Republic.', opciones: ['in', 'on', 'near', 'at'], correctas: {0},
      explicacion: '«In» para países y ciudades: in the Dominican Republic.'),
  PreguntaIngles(n: 32, tema: 'Simple present', enunciado: 'She ___ to be a ___.', opciones: ['wants… waiter', 'want… secretary', 'want… women', 'wants… doctor'], correctas: {3},
      explicacion: 'Con «she» el verbo lleva -s: wants. Respuesta del examen: She wants to be a doctor.'),
  PreguntaIngles(n: 33, tema: 'Passive', enunciado: 'Smoking is not ___ here.', opciones: ['looted', 'allowed', 'endure', 'ought to'], correctas: {1},
      explicacion: '«Be allowed» = estar permitido. Smoking is not allowed here.'),
  PreguntaIngles(n: 34, tema: 'Articles', enunciado: 'That is ___ apple.', opciones: ['an', 'or', 'nice', 'a'], correctas: {0},
      explicacion: '«An» delante de sonido vocal: an apple.'),
  PreguntaIngles(n: 35, tema: 'Superlatives', enunciado: 'That ring is expensive but this necklace is the ___.', opciones: ['more expensive', 'expensier', 'expensiest', 'most expensive'], correctas: {3},
      explicacion: 'Con «the» va superlativo; adjetivo largo: the most expensive.'),
  PreguntaIngles(n: 36, tema: 'Prepositions of place', enunciado: 'The bookstore is ___ the library and the bank.', opciones: ['between', 'over', 'close', 'at'], correctas: {0},
      explicacion: '«Between A and B» = entre dos cosas.'),
  PreguntaIngles(n: 37, tema: 'Vocabulary', enunciado: 'There are a lot of guests. The room is ___.', opciones: ['empty', 'forward', 'alone', 'crowded'], correctas: {3},
      explicacion: 'Mucha gente = crowded (lleno, abarrotado). Empty es vacío.'),
  PreguntaIngles(n: 38, tema: 'Irregular plurals', enunciado: 'There are five ___ here.', opciones: ['ladys', 'men', 'class', 'women'], correctas: {1, 3},
      explicacion: 'Plurales irregulares: man → men, woman → women. Las dos valen. «Ladys» está mal (es ladies) y «class» es singular.'),
  PreguntaIngles(n: 39, tema: 'Quantifiers', enunciado: 'There is ___ milk in the refrigerator.', opciones: ['a lot', 'any', 'many', 'some'], correctas: {3},
      explicacion: 'Afirmativo con incontable: some milk. «A lot» necesita «of» y «many» es para contables.'),
  PreguntaIngles(n: 40, tema: 'There was / there were', enunciado: 'There ___ no towels in the bathroom.', opciones: ['aren\'t', 'were', 'is', 'was'], correctas: {1},
      explicacion: '«Towels» es plural: There were. «Aren\'t no» sería doble negación.'),
  PreguntaIngles(n: 41, tema: 'Question tags', enunciado: 'They don\'t have kids, ___ they?', opciones: ['have', 'has', 'will', 'do'], correctas: {3},
      explicacion: 'Frase negativa con «don\'t» → coletilla positiva con «do»: do they?'),
  PreguntaIngles(n: 42, tema: 'Possessive pronouns', enunciado: 'This is his book. It\'s ___.', opciones: ['hers', 'mine', 'ours', 'his'], correctas: {3},
      explicacion: 'El libro es de él: It\'s his.'),
  PreguntaIngles(n: 43, tema: 'Quantifiers', enunciado: 'We need ___ tomatoes.', opciones: ['a little', 'a lot', 'any', 'a few'], correctas: {3},
      explicacion: '«A few» con contables en plural (tomatoes); «a little» es para incontables.'),
  PreguntaIngles(n: 44, tema: 'One / ones', enunciado: 'This house is a big ___.', opciones: ['ones', 'one', 'apple', 'seat'], correctas: {1},
      explicacion: '«One» reemplaza un sustantivo singular: a big one (una grande).'),
  PreguntaIngles(n: 45, tema: 'Future', enunciado: 'We ___ visit New York one day.', opciones: ['will', 'never', 'go', 'go to'], correctas: {0},
      explicacion: 'Futuro: will + verbo base. We will visit…'),
  PreguntaIngles(n: 46, tema: 'Vocabulary', enunciado: 'What will the ___ be like in the spring?', opciones: ['warm', 'weather', 'rainy', 'hour'], correctas: {1},
      explicacion: 'Hace falta un sustantivo: the weather (el clima). Warm y rainy son adjetivos.'),
  PreguntaIngles(n: 47, tema: 'Past continuous', enunciado: 'When he called, she ___ a shower.', opciones: ['took', 'did take', 'takes', 'was taking'], correctas: {3},
      explicacion: 'Acción en progreso interrumpida por otra: was taking (past continuous).'),
  PreguntaIngles(n: 48, tema: 'Would rather', enunciado: 'Would you ___ live here or in the country?', opciones: ['prefer', 'rather', 'love', 'further'], correctas: {1},
      explicacion: '«Would rather» + verbo base = preferir. «Would prefer» pediría «to live».'),
  PreguntaIngles(n: 49, tema: 'Going to', enunciado: 'Yes, ___ going to bed.', opciones: ['we', 'she\'s', 'I', 'they\'s'], correctas: {1},
      explicacion: 'Falta el verbo to be: she\'s (she is) going to bed. «They\'s» no existe.'),
  PreguntaIngles(n: 50, tema: 'Question tags', enunciado: 'You\'re a model, ___ you?', opciones: ['is', 'aren\'t', 'are', 'am'], correctas: {1},
      explicacion: 'Frase afirmativa → coletilla negativa: You\'re…, aren\'t you?'),
];

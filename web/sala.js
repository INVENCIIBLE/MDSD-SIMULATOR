// Clase con instructor: conexión directa entre navegadores (WebRTC con
// PeerJS, MIT, en peerjs.min.js).
//
// Datos: en estrella. El instructor abre la sala; el estudiante y los
// invitados se conectan a él. El instructor reparte: lo que manda el
// estudiante (foto del turno, frecuencia) les llega también a los invitados;
// las órdenes del instructor van solo al estudiante; los cursores, a todos.
//
// Voz: entre todos. Cada uno llama a cada uno de los demás con su micrófono
// y contesta las llamadas de los otros solo para escuchar (llamadas de un
// solo sentido). Si un micrófono falla, se reintenta sin cortar nada.
//
// La señalización la hace el servidor público gratuito de PeerJS
// (0.peerjs.com) y, si las redes no se ven directamente, la voz y los datos
// pasan por los servidores TURN públicos de PeerJS.
//
// Dart lo usa desde lib/services/sala/sala_web.dart.
(function () {
  'use strict';
  var PREFIJO = 'mdsd-sim-';
  var SOLO_ESTUDIANTE = { orden: 1, config: 1 };
  var DEL_ESTUDIANTE = { foto: 1, radio: 1, resultado: 1 };
  // Lo que cualquiera manda y les llega a todos (con quién lo mandó).
  var DE_TODOS = { cursor: 1, trazo: 1, borrarDibujo: 1 };

  var s = {
    rol: null, // 'instructor' | 'estudiante' | 'invitado'
    anfitrion: false, // la sala es de alguien que practica solo y deja mirar
    nombre: '',
    codigo: '',
    peer: null,
    conns: {}, // id -> { conn, rol, nombre }   (los demás: solo el instructor)
    gente: {}, // id -> { id, rol, nombre }      (todos menos yo)
    salidas: {}, // id -> llamada con mi voz hacia esa persona
    entradas: {}, // id -> { llamada, audio, remota, medidor }
    otros: {}, // id -> último vozdiag de esa persona
    mic: null,
    micId: null,
    micEstado: 'sin pedir', // sin pedir | pidiendo | listo | error
    micError: '',
    pidiendo: null,
    silenciado: false,
    errorSonido: '',
    cerrado: true,
    reintento: null,
    unido: false,
    alMensaje: null, // function(texto)
    alEstado: null, // function(estado, detalle)
    stats: {}, // id -> { salida, entrada }
    ctx: null,
    medidorMic: null,
    nivelMic: 0,
    reloj: null,
  };

  function miId() {
    return s.peer ? s.peer.id : '';
  }

  function estado(e, d) {
    s.estadoActual = e;
    s.detalle = d || '';
    try {
      if (s.alEstado) s.alEstado(e, d || '');
    } catch (err) {
      console.warn('sala alEstado', err);
    }
  }

  function aDart(obj) {
    if (!s.alMensaje) return;
    try {
      s.alMensaje(typeof obj === 'string' ? obj : JSON.stringify(obj));
    } catch (e) {
      console.warn('sala alMensaje', e);
    }
  }

  function estudiante() {
    for (var id in s.conns) if (s.conns[id].rol === 'estudiante') return s.conns[id];
    return null;
  }

  function conectado() {
    if (s.rol === 'instructor' && !s.anfitrion) {
      var e = estudiante();
      return !!(e && e.conn.open);
    }
    for (var id in s.conns) if (s.conns[id].conn.open) return true;
    return false;
  }

  function detalleVoz() {
    var partes = [];
    if (s.micEstado === 'error') partes.push('sin micrófono');
    for (var id in s.entradas) if (s.entradas[id].remota) { partes.push('voz'); break; }
    return partes.join(', ');
  }

  function avisarEstado() {
    if (s.cerrado) return;
    if (s.rol === 'instructor') estado(conectado() ? 'conectado' : 'esperando', detalleVoz());
    else if (conectado()) estado('conectado', detalleVoz());
  }

  // ------------------------------------------------------------ micrófono

  function pedirMic() {
    if (s.mic && s.mic.getAudioTracks().some(function (t) { return t.readyState === 'live'; })) return Promise.resolve(s.mic);
    if (s.pidiendo) return s.pidiendo;
    if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
      s.micEstado = 'error';
      s.micError = 'Este navegador no deja usar el micrófono (¿la página no es https?).';
      return Promise.reject(new Error(s.micError));
    }
    var audio = { echoCancellation: true, noiseSuppression: true, autoGainControl: true };
    if (s.micId) audio.deviceId = { ideal: s.micId };
    s.micEstado = 'pidiendo';
    s.pidiendo = navigator.mediaDevices
      .getUserMedia({ audio: audio })
      .then(function (m) {
        s.mic = m;
        s.micEstado = 'listo';
        s.micError = '';
        m.getAudioTracks().forEach(function (t) {
          t.enabled = !s.silenciado;
          t.addEventListener('ended', function () {
            s.micEstado = 'error';
            s.micError = 'El micrófono se desconectó.';
          });
        });
        s.medidorMic = medidor(m);
        return m;
      })
      .catch(function (e) {
        s.micEstado = 'error';
        var n = e && e.name ? e.name : String(e);
        s.micError =
          n === 'NotAllowedError'
            ? 'El navegador no tiene permiso para el micrófono. Toque el candado junto a la dirección y permita el micrófono.'
            : n === 'NotFoundError'
            ? 'No se encontró ningún micrófono.'
            : n === 'NotReadableError'
            ? 'Otro programa está usando el micrófono (Zoom, WhatsApp, Discord…). Ciérrelo y reintente.'
            : 'No se pudo abrir el micrófono (' + n + ').';
        throw e;
      })
      .finally(function () {
        s.pidiendo = null;
      });
    return s.pidiendo;
  }

  // ------------------------------------------------------------ medidores

  function contexto() {
    if (!s.ctx) {
      var C = window.AudioContext || window.webkitAudioContext;
      if (!C) return null;
      s.ctx = new C();
    }
    if (s.ctx.state === 'suspended') s.ctx.resume().catch(function () {});
    return s.ctx;
  }

  function medidor(stream) {
    try {
      var ctx = contexto();
      if (!ctx) return null;
      var src = ctx.createMediaStreamSource(stream);
      var an = ctx.createAnalyser();
      an.fftSize = 512;
      src.connect(an); // no va a los parlantes: solo se mide
      var datos = new Uint8Array(an.fftSize);
      return function () {
        an.getByteTimeDomainData(datos);
        var max = 0;
        for (var i = 0; i < datos.length; i++) {
          var v = Math.abs(datos[i] - 128);
          if (v > max) max = v;
        }
        return Math.min(1, max / 64);
      };
    } catch (e) {
      return null;
    }
  }

  // ------------------------------------------------------------- sonido

  function sonar(en) {
    if (!en || !en.audio) return Promise.resolve(false);
    var p = en.audio.play();
    if (!p || !p.then) return Promise.resolve(true);
    return p.then(
      function () {
        s.errorSonido = '';
        return true;
      },
      function () {
        // El navegador pide un clic antes de sonar: se reintenta con el próximo.
        s.errorSonido = 'El navegador bloqueó el sonido hasta que se toque la página.';
        document.addEventListener('pointerdown', function u() {
          document.removeEventListener('pointerdown', u);
          sonar(en);
        });
        return false;
      }
    );
  }

  function sonarTodo() {
    for (var id in s.entradas) sonar(s.entradas[id]);
  }

  // ------------------------------------------------------------ llamadas

  /// Mi voz hacia una persona.
  function llamar(id) {
    if (s.cerrado || !s.peer || !id || id === miId()) return;
    pedirMic()
      .then(function (m) {
        if (s.cerrado || !s.peer || !s.gente[id]) return;
        var vieja = s.salidas[id];
        if (vieja) {
          try { vieja.close(); } catch (e) {}
        }
        var c = s.peer.call(id, m, { metadata: { tipo: 'voz', de: s.rol } });
        if (!c) return;
        s.salidas[id] = c;
        c.on('close', function () {
          if (s.salidas[id] === c) delete s.salidas[id];
        });
        c.on('error', function (e) {
          console.warn('sala voz salida', e);
        });
        avisarEstado();
      })
      .catch(function () {
        avisarEstado();
      });
  }

  /// La voz de otra persona: se contesta sin micrófono (solo escuchar).
  function contestar(c) {
    var id = c.peer;
    var vieja = s.entradas[id];
    if (vieja && vieja.llamada !== c) {
      try { vieja.llamada.close(); } catch (e) {}
    }
    var en = vieja && vieja.audio ? vieja : { audio: null };
    en.llamada = c;
    en.remota = null;
    s.entradas[id] = en;
    c.on('stream', function (remota) {
      en.remota = remota;
      if (!en.audio) {
        en.audio = document.createElement('audio');
        en.audio.autoplay = true;
        en.audio.setAttribute('playsinline', '');
        en.audio.style.display = 'none';
        document.body.appendChild(en.audio);
      }
      en.audio.srcObject = remota;
      en.medidor = medidor(remota);
      sonar(en);
      avisarEstado();
    });
    c.on('close', function () {
      if (s.entradas[id] && s.entradas[id].llamada === c) quitarEntrada(id);
    });
    c.on('error', function (e) {
      console.warn('sala voz entrada', e);
    });
    c.answer();
  }

  function quitarEntrada(id) {
    var en = s.entradas[id];
    if (!en) return;
    try { if (en.llamada) en.llamada.close(); } catch (e) {}
    if (en.audio) {
      en.audio.srcObject = null;
      en.audio.remove();
    }
    delete s.entradas[id];
  }

  function quitarPersona(id) {
    var c = s.salidas[id];
    if (c) {
      try { c.close(); } catch (e) {}
      delete s.salidas[id];
    }
    quitarEntrada(id);
    delete s.otros[id];
    delete s.stats[id];
  }

  /// Nueva lista de la sala: llamo a los nuevos y suelto a los que se fueron.
  function ponerGente(lista) {
    var nueva = {};
    lista.forEach(function (p) {
      if (p.id && p.id !== miId()) nueva[p.id] = p;
    });
    for (var id in s.gente) if (!nueva[id]) quitarPersona(id);
    var antes = s.gente;
    s.gente = nueva;
    for (var id2 in nueva) if (!antes[id2] || !s.salidas[id2]) llamar(id2);
    aDart({ t: 'gente', yo: miId(), lista: lista });
  }

  // ------------------------------------------------------------- datos

  /// Lista de la sala (la arma el instructor y se la manda a todos).
  function listaSala() {
    var l = [{ id: miId(), rol: s.anfitrion ? 'anfitrion' : 'instructor', nombre: s.nombre }];
    for (var id in s.conns) {
      var c = s.conns[id];
      if (c.conn.open) l.push({ id: id, rol: c.rol, nombre: c.nombre });
    }
    return l;
  }

  function repartirGente() {
    var l = listaSala();
    var texto = JSON.stringify({ t: 'gente', lista: l });
    for (var id in s.conns) mandar(s.conns[id].conn, texto);
    ponerGente(l);
  }

  function mandar(conn, texto) {
    if (!conn || !conn.open) return false;
    try {
      conn.send(texto);
      return true;
    } catch (e) {
      return false;
    }
  }

  /// El instructor reparte un mensaje a todos menos a quien lo mandó.
  function repartir(texto, excepto, soloInvitados) {
    for (var id in s.conns) {
      if (id === excepto) continue;
      if (soloInvitados && s.conns[id].rol !== 'invitado') continue;
      mandar(s.conns[id].conn, texto);
    }
  }

  function recibir(c, texto) {
    var j;
    try {
      j = JSON.parse(texto);
    } catch (e) {
      return;
    }
    var t = j && j.t;
    if (t === 'vozdiag') {
      j.de = c.peer === undefined ? j.de : s.rol === 'instructor' ? c.peer : j.de;
      if (j.de && j.de !== miId()) s.otros[j.de] = { datos: j, t: Date.now() };
      if (s.rol === 'instructor') repartir(JSON.stringify(j), c.peer);
      return;
    }
    if (t === 'gente' && s.rol !== 'instructor') {
      ponerGente(j.lista || []);
      return;
    }
    if (DE_TODOS[t]) {
      if (s.rol === 'instructor') {
        var quien = s.conns[c.peer];
        j.de = c.peer;
        j.nombre = quien ? quien.nombre : '';
        j.rol = quien ? quien.rol : '';
        repartir(JSON.stringify(j), c.peer);
      }
      aDart(j);
      return;
    }
    if (s.rol === 'instructor') {
      var de = s.conns[c.peer];
      if (!de || de.rol !== 'estudiante') return; // los invitados solo mandan cursores
      if (DEL_ESTUDIANTE[t]) repartir(texto, c.peer, true);
    }
    aDart(texto);
  }

  function usarConexion(c, rol, nombre) {
    var id = c.peer;
    if (s.rol === 'instructor') {
      // Un estudiante nuevo reemplaza al anterior (por ejemplo, al reconectar).
      if (rol === 'estudiante') {
        for (var otro in s.conns) {
          if (otro !== id && s.conns[otro].rol === 'estudiante') {
            try { s.conns[otro].conn.close(); } catch (e) {}
          }
        }
      }
      var viejo = s.conns[id];
      if (viejo && viejo.conn !== c) {
        try { viejo.conn.close(); } catch (e) {}
      }
    } else {
      for (var k in s.conns) {
        if (s.conns[k].conn !== c) {
          try { s.conns[k].conn.close(); } catch (e) {}
        }
      }
      s.conns = {};
    }
    s.conns[id] = { conn: c, rol: rol, nombre: nombre };
    c.on('open', function () {
      s.unido = true;
      if (s.rol === 'instructor') repartirGente();
      avisarEstado();
    });
    c.on('data', function (d) {
      if (!s.conns[id] || s.conns[id].conn !== c) return;
      recibir(c, typeof d === 'string' ? d : JSON.stringify(d));
    });
    c.on('close', function () {
      if (!s.conns[id] || s.conns[id].conn !== c) return;
      delete s.conns[id];
      if (s.cerrado) return;
      if (s.rol === 'instructor') {
        quitarPersona(id);
        repartirGente();
        if (rol === 'estudiante' && !s.anfitrion) estado('esperando', 'El estudiante se desconectó.');
        else avisarEstado();
        aDart({ t: 'cursor', de: id, x: null, y: null });
      } else {
        for (var p in s.gente) quitarPersona(p);
        s.gente = {};
        estado('reconectando', 'Se perdió la conexión con el instructor.');
        reintentar();
      }
    });
    c.on('error', function (e) {
      console.warn('sala datos', e);
    });
  }

  function conectarAlInstructor() {
    var c = s.peer.connect(PREFIJO + s.codigo, { reliable: true, serialization: 'json', metadata: { rol: s.rol, nombre: s.nombre } });
    usarConexion(c, 'instructor', '');
    return c;
  }

  function reintentar() {
    if (s.reintento || s.cerrado) return;
    s.reintento = setTimeout(function () {
      s.reintento = null;
      if (s.cerrado || !s.peer) return;
      if (s.peer.disconnected) s.peer.reconnect();
      conectarAlInstructor();
    }, 3000);
  }

  // ------------------------------------------------------------ diagnóstico

  function statsDe(llamada, tipo) {
    var pc = llamada && llamada.peerConnection;
    if (!pc || !pc.getStats) return Promise.resolve(null);
    return pc
      .getStats()
      .then(function (r) {
        var o = { ice: pc.iceConnectionState, bytes: 0, ruta: '' };
        var pares = {};
        var elegido = null;
        r.forEach(function (x) {
          if (x.type === tipo && (x.kind === 'audio' || x.mediaType === 'audio')) o.bytes += tipo === 'outbound-rtp' ? x.bytesSent || 0 : x.bytesReceived || 0;
          if (x.type === 'transport' && x.selectedCandidatePairId) elegido = x.selectedCandidatePairId;
          if (x.type === 'candidate-pair') pares[x.id] = x;
        });
        var par = elegido ? pares[elegido] : null;
        if (!par) {
          for (var k in pares) if (pares[k].nominated && pares[k].state === 'succeeded') par = pares[k];
        }
        if (par) {
          r.forEach(function (x) {
            if (x.id === par.localCandidateId || x.id === par.remoteCandidateId) {
              if (x.candidateType === 'relay') o.ruta = 'relay';
              else if (!o.ruta) o.ruta = 'directa';
            }
          });
        }
        return o;
      })
      .catch(function () {
        return null;
      });
  }

  function medir() {
    s.nivelMic = s.medidorMic ? s.medidorMic() : 0;
    for (var id in s.entradas) {
      var en = s.entradas[id];
      en.nivel = en.medidor ? en.medidor() : 0;
      en.pico = Math.max((en.pico || 0) * 0.85, en.nivel);
    }
  }

  var tStats = 0;
  function actualizar() {
    if (s.cerrado) return;
    medir();
    if (Date.now() - tStats < 1000) return;
    tStats = Date.now();
    var ids = Object.keys(s.gente);
    Promise.all(
      ids.map(function (id) {
        return Promise.all([statsDe(s.salidas[id], 'outbound-rtp'), statsDe(s.entradas[id] && s.entradas[id].llamada, 'inbound-rtp')]);
      })
    ).then(function (res) {
      var recibo = {};
      ids.forEach(function (id, i) {
        var antes = s.stats[id] || {};
        var ahora = { salida: res[i][0], entrada: res[i][1] };
        if (ahora.salida) ahora.salida.fluye = !!(antes.salida && ahora.salida.bytes > antes.salida.bytes);
        if (ahora.entrada) ahora.entrada.fluye = !!(antes.entrada && ahora.entrada.bytes > antes.entrada.bytes);
        s.stats[id] = ahora;
        var en = s.entradas[id];
        recibo[id] = {
          recibiendo: !!(ahora.entrada && ahora.entrada.fluye),
          sonando: !!(en && en.audio && !en.audio.paused && en.remota),
          nivel: Math.round(((en && en.pico) || 0) * 100) / 100,
        };
      });
      // Le cuento a la sala cómo me llega la voz de cada uno (para sus diagnósticos).
      var texto = JSON.stringify({
        t: 'vozdiag',
        de: miId(),
        micEstado: s.micEstado,
        micError: s.micError,
        silenciado: s.silenciado,
        errorSonido: s.errorSonido,
        recibo: recibo,
      });
      for (var c in s.conns) mandar(s.conns[c].conn, texto);
    });
  }

  function arrancarReloj() {
    if (!s.reloj) s.reloj = setInterval(actualizar, 150);
  }

  // ---------------------------------------------------------------- peer

  // Para pruebas locales: «?peerhost=localhost:9000» usa un servidor PeerJS propio.
  function opciones() {
    var o = { debug: 1 };
    var h = new URLSearchParams(location.search).get('peerhost');
    if (h && /^(localhost|127\.0\.0\.1)(:\d+)?$/.test(h)) {
      var partes = h.split(':');
      o.host = partes[0];
      o.port = Number(partes[1] || 9000);
      o.path = '/';
      o.secure = false;
      o.config = { iceServers: [] };
    }
    return o;
  }

  function nuevoPeer(id) {
    if (typeof Peer === 'undefined') throw new Error('No cargó la librería de conexión (peerjs).');
    return id ? new Peer(id, opciones()) : new Peer(opciones());
  }

  function vigilar(p, alAbrir, alFallar) {
    var abierto = false;
    p.on('open', function () {
      abierto = true;
      alAbrir();
    });
    p.on('disconnected', function () {
      // Perdió el servidor de señalización; las conexiones directas pueden seguir.
      if (!s.cerrado && !p.destroyed) setTimeout(function () { if (!s.cerrado && !p.destroyed) p.reconnect(); }, 2000);
    });
    p.on('call', contestar);
    p.on('error', function (e) {
      var tipo = e && e.type ? e.type : '';
      if (!abierto) {
        alFallar(tipo || String(e));
        return;
      }
      if (tipo === 'peer-unavailable') {
        if (s.rol !== 'instructor' && s.unido && !conectado()) {
          estado('reconectando', 'No se encuentra la sala ' + s.codigo + '. ¿El instructor la cerró?');
          reintentar();
        }
        return;
      }
      console.warn('sala', tipo, e);
    });
  }

  function empezar(rol, codigo, micId, nombre, anfitrion) {
    s.rol = rol;
    s.anfitrion = !!anfitrion;
    s.codigo = codigo;
    s.micId = micId || null;
    s.nombre = String(nombre || '').slice(0, 24) || (rol === 'instructor' ? 'Instructor' : rol === 'estudiante' ? 'Estudiante' : 'Invitado');
    s.cerrado = false;
    s.unido = false;
    s.conns = {};
    s.gente = {};
    s.otros = {};
    s.stats = {};
    arrancarReloj();
    estado('conectando', '');
  }

  window.salaMdsd = {
    set alMensaje(f) { s.alMensaje = f; },
    set alEstado(f) { s.alEstado = f; },
    get estado() { return s.estadoActual || 'cerrado'; },

    /// Instructor: abre la sala con ese código. Resuelve 'ok' o rechaza con
    /// 'ocupado' (código en uso) u otro motivo. Con tipo 'anfitrion' la sala
    /// es de quien practica solo: los que entran son espectadores (invitados).
    crear: function (codigo, micId, nombre, tipo) {
      this.cerrar();
      empezar('instructor', codigo, micId, nombre, tipo === 'anfitrion');
      return new Promise(function (ok, mal) {
        var p;
        try {
          p = nuevoPeer(PREFIJO + codigo);
        } catch (e) {
          mal(String(e.message || e));
          return;
        }
        s.peer = p;
        vigilar(
          p,
          function () {
            estado('esperando', '');
            pedirMic().catch(function () {});
            ok('ok');
          },
          function (tipo) {
            p.destroy();
            s.peer = null;
            mal(tipo === 'unavailable-id' ? 'ocupado' : tipo);
          }
        );
        p.on('connection', function (c) {
          var md = c.metadata || {};
          var rol = md.rol === 'invitado' || s.anfitrion ? 'invitado' : 'estudiante';
          usarConexion(c, rol, String(md.nombre || '').slice(0, 24) || (rol === 'invitado' ? 'Invitado' : 'Estudiante'));
        });
      });
    },

    /// Estudiante o invitado: entra a la sala del instructor.
    unir: function (codigo, micId, nombre, rol) {
      this.cerrar();
      empezar(rol === 'invitado' ? 'invitado' : 'estudiante', codigo, micId, nombre);
      return new Promise(function (ok, mal) {
        var p;
        try {
          p = nuevoPeer(null);
        } catch (e) {
          mal(String(e.message || e));
          return;
        }
        s.peer = p;
        var listo = false;
        vigilar(
          p,
          function () {
            pedirMic().catch(function () {});
            var c = conectarAlInstructor();
            c.on('open', function () {
              if (!listo) { listo = true; ok('ok'); }
            });
          },
          function (tipo) {
            p.destroy();
            s.peer = null;
            mal(tipo);
          }
        );
        // Si la sala no existe, PeerJS avisa con un error después de abrir.
        p.on('error', function (e) {
          if (!listo && e && e.type === 'peer-unavailable') {
            listo = true;
            s.cerrado = true;
            if (s.reintento) { clearTimeout(s.reintento); s.reintento = null; }
            p.destroy();
            s.peer = null;
            estado('cerrado', '');
            mal('sin-sala');
          }
        });
      });
    },

    /// Manda un mensaje. El instructor lo reparte: órdenes y configuración
    /// solo al estudiante; lo demás a todos.
    enviar: function (texto) {
      var t = '';
      try { t = JSON.parse(texto).t; } catch (e) {}
      if (s.rol !== 'instructor') {
        var ok = false;
        for (var id in s.conns) ok = mandar(s.conns[id].conn, texto) || ok;
        return ok;
      }
      if (DE_TODOS[t]) {
        var j = JSON.parse(texto);
        j.de = miId();
        j.nombre = s.nombre;
        j.rol = s.anfitrion ? 'anfitrion' : 'instructor';
        texto = JSON.stringify(j);
      }
      if (SOLO_ESTUDIANTE[t]) {
        var e = estudiante();
        return e ? mandar(e.conn, texto) : false;
      }
      var alguno = false;
      for (var k in s.conns) alguno = mandar(s.conns[k].conn, texto) || alguno;
      return alguno;
    },

    /// Apaga o prende el micrófono del chat de voz.
    silenciar: function (si) {
      s.silenciado = !!si;
      if (s.mic) s.mic.getAudioTracks().forEach(function (t) { t.enabled = !s.silenciado; });
    },

    /// Volumen de la voz de los demás (0 a 1).
    volumen: function (v) {
      for (var id in s.entradas) if (s.entradas[id].audio) s.entradas[id].audio.volume = Math.max(0, Math.min(1, v));
    },

    /// Vuelve a pedir el micrófono y a mandar mi voz a todos; también reactiva el sonido.
    reintentarVoz: function () {
      contexto();
      sonarTodo();
      for (var id in s.salidas) {
        try { s.salidas[id].close(); } catch (e) {}
      }
      s.salidas = {};
      if (s.mic) s.mic.getTracks().forEach(function (t) { t.stop(); });
      s.mic = null;
      s.medidorMic = null;
      var hay = false;
      for (var p in s.gente) {
        hay = true;
        llamar(p);
      }
      if (!hay) pedirMic().catch(function () {});
    },

    /// Intenta que suene la voz de los demás (tras un clic del usuario).
    activarSonido: function () {
      contexto();
      sonarTodo();
    },

    /// Estado de la voz para el panel de diagnóstico (texto JSON).
    diagnostico: function () {
      contexto();
      medir();
      var track = s.mic ? s.mic.getAudioTracks()[0] : null;
      var yo = miId();
      var gente = [];
      for (var id in s.gente) {
        var p = s.gente[id];
        var st = s.stats[id] || {};
        var en = s.entradas[id];
        var o = s.otros[id] && Date.now() - s.otros[id].t < 5000 ? s.otros[id].datos : null;
        var meOye = o && o.recibo ? o.recibo[yo] : null;
        gente.push({
          id: id,
          nombre: p.nombre,
          rol: p.rol,
          salida: st.salida || null,
          entrada: st.entrada || null,
          nivel: en ? en.nivel || 0 : 0,
          sonando: !!(en && en.audio && !en.audio.paused && en.remota),
          meOye: meOye || null,
          suMic: o ? o.micEstado : null,
          suSilencio: o ? !!o.silenciado : false,
        });
      }
      return JSON.stringify({
        rol: s.rol,
        estado: s.estadoActual || 'cerrado',
        datos: conectado() || (s.rol === 'instructor' && Object.keys(s.conns).length > 0),
        micEstado: s.micEstado,
        micError: s.micError,
        micNombre: track ? track.label : '',
        micViva: !!(track && track.readyState === 'live'),
        silenciado: s.silenciado,
        nivelMic: s.nivelMic || 0,
        errorSonido: s.errorSonido,
        gente: gente,
      });
    },

    cerrar: function () {
      s.cerrado = true;
      if (s.reintento) { clearTimeout(s.reintento); s.reintento = null; }
      if (s.reloj) { clearInterval(s.reloj); s.reloj = null; }
      for (var id in s.gente) quitarPersona(id);
      for (var e in s.entradas) quitarEntrada(e);
      for (var c in s.conns) {
        try { s.conns[c].conn.close(); } catch (err) {}
      }
      try { if (s.peer) s.peer.destroy(); } catch (err) {}
      if (s.mic) s.mic.getTracks().forEach(function (t) { t.stop(); });
      s.conns = {};
      s.gente = {};
      s.salidas = {};
      s.peer = s.mic = null;
      s.medidorMic = null;
      s.micEstado = 'sin pedir';
      s.micError = '';
      if (s.rol) estado('cerrado', '');
      s.rol = null;
    },
  };
})();

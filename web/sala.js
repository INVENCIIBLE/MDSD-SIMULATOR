// Clase con instructor: conexión directa entre dos navegadores (WebRTC con
// PeerJS, MIT, en peerjs.min.js). Un canal de datos para el juego y voz
// siempre abierta entre instructor y estudiante.
//
// La voz va en dos llamadas de un solo sentido: cada lado llama al otro con
// su micrófono y contesta la llamada del otro sin micrófono. Así, si un lado
// no consigue el micrófono al principio, la voz del otro sigue llegando y el
// micrófono se puede reintentar sin cortar nada.
//
// La señalización la hace el servidor público gratuito de PeerJS
// (0.peerjs.com) y, si las dos redes no se ven directamente, la voz y los
// datos pasan por los servidores TURN públicos de PeerJS.
//
// Dart lo usa desde lib/services/sala/sala_web.dart.
(function () {
  'use strict';
  var PREFIJO = 'mdsd-sim-';

  var s = {
    rol: null, // 'instructor' | 'estudiante'
    codigo: '',
    peer: null,
    conn: null,
    salida: null, // llamada con mi voz hacia el otro
    entrada: null, // llamada con la voz del otro
    mic: null, // MediaStream local
    micId: null,
    micEstado: 'sin pedir', // sin pedir | pidiendo | listo | error
    micError: '',
    pidiendo: null, // promesa de getUserMedia en curso
    silenciado: false,
    audio: null, // <audio> con la voz del otro
    remota: null,
    errorSonido: '',
    cerrado: true,
    reintento: null,
    unido: false,
    alMensaje: null, // function(texto)
    alEstado: null, // function(estado, detalle)
    // diagnóstico
    diag: {},
    otro: null, // lo que el otro lado reporta de sí mismo
    tOtro: 0,
    ctx: null,
    medidorMic: null,
    medidorRemoto: null,
    reloj: null,
  };

  function estado(e, d) {
    s.estadoActual = e;
    s.detalle = d || '';
    try {
      if (s.alEstado) s.alEstado(e, d || '');
    } catch (err) {
      console.warn('sala alEstado', err);
    }
  }

  function detalleVoz() {
    var partes = [];
    if (s.micEstado === 'error') partes.push('sin micrófono');
    if (s.entrada && s.remota) partes.push('voz');
    return partes.join(', ');
  }

  function avisarVoz() {
    if (s.conn && s.conn.open) estado('conectado', detalleVoz());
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

  function oir(remota) {
    s.remota = remota;
    if (!s.audio) {
      s.audio = document.createElement('audio');
      s.audio.autoplay = true;
      s.audio.setAttribute('playsinline', '');
      s.audio.style.display = 'none';
      document.body.appendChild(s.audio);
    }
    s.audio.srcObject = remota;
    s.medidorRemoto = medidor(remota);
    sonar();
  }

  function sonar() {
    if (!s.audio) return Promise.resolve(false);
    var p = s.audio.play();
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
          sonar();
        });
        return false;
      }
    );
  }

  // ------------------------------------------------------------ llamadas

  function otroId() {
    if (s.rol === 'estudiante') return PREFIJO + s.codigo;
    return s.conn ? s.conn.peer : null;
  }

  /// Mi voz hacia el otro.
  function llamar() {
    if (s.cerrado || !s.peer) return;
    if (!otroId()) return;
    pedirMic()
      .then(function (m) {
        var destino = otroId();
        if (s.cerrado || !s.peer || !destino) return;
        if (s.salida) {
          try { s.salida.close(); } catch (e) {}
        }
        var c = s.peer.call(destino, m, { metadata: { tipo: 'voz', de: s.rol } });
        if (!c) return;
        s.salida = c;
        c.on('close', function () {
          if (s.salida === c) s.salida = null;
        });
        c.on('error', function (e) {
          console.warn('sala voz salida', e);
        });
        avisarVoz();
      })
      .catch(function () {
        avisarVoz();
      });
  }

  /// La voz del otro: se contesta sin micrófono (solo escuchar).
  function contestar(c) {
    if (s.entrada && s.entrada !== c) {
      try { s.entrada.close(); } catch (e) {}
    }
    s.entrada = c;
    c.on('stream', function (remota) {
      oir(remota);
      avisarVoz();
    });
    c.on('close', function () {
      if (s.entrada === c) s.entrada = null;
    });
    c.on('error', function (e) {
      console.warn('sala voz entrada', e);
    });
    c.answer();
  }

  // ------------------------------------------------------------- datos

  function usarConexion(c) {
    if (s.conn && s.conn !== c) {
      try { s.conn.close(); } catch (e) {}
    }
    s.conn = c;
    c.on('open', function () {
      s.unido = true;
      avisarVoz();
      llamar(); // cada lado manda su voz
    });
    c.on('data', function (d) {
      if (s.conn !== c) return;
      var t = typeof d === 'string' ? d : JSON.stringify(d);
      if (t.indexOf('{"t":"vozdiag"') === 0) {
        try {
          s.otro = JSON.parse(t);
          s.tOtro = Date.now();
        } catch (e) {}
        return;
      }
      if (s.alMensaje) s.alMensaje(t);
    });
    c.on('close', function () {
      if (s.conn !== c) return;
      s.conn = null;
      s.otro = null;
      if (s.salida) { try { s.salida.close(); } catch (e) {} s.salida = null; }
      if (s.cerrado) return;
      if (s.rol === 'estudiante') {
        estado('reconectando', 'Se perdió la conexión con el instructor.');
        reintentar();
      } else {
        estado('esperando', 'El estudiante se desconectó.');
      }
    });
    c.on('error', function (e) {
      console.warn('sala datos', e);
    });
  }

  function reintentar() {
    if (s.reintento || s.cerrado) return;
    s.reintento = setTimeout(function () {
      s.reintento = null;
      if (s.cerrado || !s.peer) return;
      if (s.peer.disconnected) s.peer.reconnect();
      usarConexion(s.peer.connect(PREFIJO + s.codigo, { reliable: true, serialization: 'json' }));
    }, 3000);
  }

  // ------------------------------------------------------------ diagnóstico

  function statsDe(llamada, tipo) {
    var pc = llamada && llamada.peerConnection;
    if (!pc || !pc.getStats) return Promise.resolve(null);
    return pc.getStats().then(function (r) {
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
    }).catch(function () {
      return null;
    });
  }

  function medir() {
    var d = s.diag;
    d.nivelMic = s.medidorMic ? s.medidorMic() : 0;
    d.nivelOtro = s.medidorRemoto ? s.medidorRemoto() : 0;
    // El nivel más alto del último segundo (para el otro lado).
    d.picoOtro = Math.max((d.picoOtro || 0) * 0.85, d.nivelOtro);
  }

  var tStats = 0;
  function actualizar() {
    if (s.cerrado) return;
    medir();
    if (Date.now() - tStats < 1000) return;
    tStats = Date.now();
    Promise.all([statsDe(s.salida, 'outbound-rtp'), statsDe(s.entrada, 'inbound-rtp')]).then(function (r) {
      var d = s.diag;
      var antesS = d.salida, antesE = d.entrada;
      d.salida = r[0];
      d.entrada = r[1];
      // ¿siguen creciendo los bytes? (hay voz pasando)
      if (d.salida) d.salida.fluye = !!(antesS && d.salida.bytes > antesS.bytes);
      if (d.entrada) d.entrada.fluye = !!(antesE && d.entrada.bytes > antesE.bytes);
      // Le cuento al otro cómo me llega su voz (para su diagnóstico).
      if (s.conn && s.conn.open) {
        try {
          s.conn.send(
            JSON.stringify({
              t: 'vozdiag',
              micEstado: s.micEstado,
              micError: s.micError,
              silenciado: s.silenciado,
              enviando: !!(d.salida && d.salida.fluye),
              recibiendo: !!(d.entrada && d.entrada.fluye),
              nivelQueMeLlega: Math.round((d.picoOtro || 0) * 100) / 100,
              sonando: !!(s.audio && !s.audio.paused && s.remota),
              errorSonido: s.errorSonido,
            })
          );
        } catch (e) {}
      }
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
      // Perdió el servidor de señalización; la conexión directa puede seguir.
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
        if (s.rol === 'estudiante' && s.unido) {
          estado('reconectando', 'No se encuentra la sala ' + s.codigo + '. ¿El instructor la cerró?');
          reintentar();
        }
        return;
      }
      console.warn('sala', tipo, e);
    });
  }

  function empezar(rol, codigo, micId) {
    s.rol = rol;
    s.codigo = codigo;
    s.micId = micId || null;
    s.cerrado = false;
    s.unido = false;
    s.diag = {};
    s.otro = null;
    arrancarReloj();
    estado('conectando', '');
  }

  window.salaMdsd = {
    set alMensaje(f) { s.alMensaje = f; },
    set alEstado(f) { s.alEstado = f; },
    get estado() { return s.estadoActual || 'cerrado'; },

    /// Instructor: abre la sala con ese código. Resuelve 'ok' o rechaza con
    /// 'ocupado' (código en uso) u otro motivo.
    crear: function (codigo, micId) {
      this.cerrar();
      empezar('instructor', codigo, micId);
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
          usarConexion(c);
        });
      });
    },

    /// Estudiante: entra a la sala del instructor.
    unir: function (codigo, micId) {
      this.cerrar();
      empezar('estudiante', codigo, micId);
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
            var c = p.connect(PREFIJO + codigo, { reliable: true, serialization: 'json' });
            usarConexion(c);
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

    enviar: function (texto) {
      if (!s.conn || !s.conn.open) return false;
      try {
        s.conn.send(texto);
        return true;
      } catch (e) {
        return false;
      }
    },

    /// Apaga o prende el micrófono del chat de voz.
    silenciar: function (si) {
      s.silenciado = !!si;
      if (s.mic) s.mic.getAudioTracks().forEach(function (t) { t.enabled = !s.silenciado; });
    },

    /// Volumen de la voz del otro (0 a 1).
    volumen: function (v) {
      if (s.audio) s.audio.volume = Math.max(0, Math.min(1, v));
    },

    /// Vuelve a pedir el micrófono y a mandar mi voz; también reactiva el sonido.
    reintentarVoz: function () {
      contexto();
      sonar();
      if (s.salida) { try { s.salida.close(); } catch (e) {} s.salida = null; }
      if (s.mic) s.mic.getTracks().forEach(function (t) { t.stop(); });
      s.mic = null;
      s.medidorMic = null;
      if (s.conn && s.conn.open) llamar();
      else pedirMic().catch(function () {});
    },

    /// Intenta que suene la voz del otro (tras un clic del usuario).
    activarSonido: function () {
      contexto();
      return sonar();
    },

    /// Estado de la voz para el panel de diagnóstico (texto JSON).
    diagnostico: function () {
      contexto();
      medir();
      var d = s.diag;
      var track = s.mic ? s.mic.getAudioTracks()[0] : null;
      var otro = s.otro && Date.now() - s.tOtro < 5000 ? s.otro : null;
      return JSON.stringify({
        rol: s.rol,
        estado: s.estadoActual || 'cerrado',
        datos: !!(s.conn && s.conn.open),
        micEstado: s.micEstado,
        micError: s.micError,
        micNombre: track ? track.label : '',
        micViva: !!(track && track.readyState === 'live'),
        silenciado: s.silenciado,
        nivelMic: d.nivelMic || 0,
        salida: d.salida || null,
        entrada: d.entrada || null,
        nivelOtro: d.nivelOtro || 0,
        sonando: !!(s.audio && !s.audio.paused && s.remota),
        errorSonido: s.errorSonido,
        otro: otro,
      });
    },

    cerrar: function () {
      s.cerrado = true;
      if (s.reintento) { clearTimeout(s.reintento); s.reintento = null; }
      if (s.reloj) { clearInterval(s.reloj); s.reloj = null; }
      try { if (s.salida) s.salida.close(); } catch (e) {}
      try { if (s.entrada) s.entrada.close(); } catch (e) {}
      try { if (s.conn) s.conn.close(); } catch (e) {}
      try { if (s.peer) s.peer.destroy(); } catch (e) {}
      if (s.mic) s.mic.getTracks().forEach(function (t) { t.stop(); });
      if (s.audio) { s.audio.srcObject = null; }
      s.salida = s.entrada = s.conn = s.peer = s.mic = s.remota = null;
      s.medidorMic = s.medidorRemoto = null;
      s.micEstado = 'sin pedir';
      s.micError = '';
      if (s.rol) estado('cerrado', '');
      s.rol = null;
    },
  };
})();

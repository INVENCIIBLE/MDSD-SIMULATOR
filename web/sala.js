// Clase con instructor: conexión directa entre dos navegadores (WebRTC con
// PeerJS, MIT, en peerjs.min.js). Un canal de datos para el juego y un canal
// de voz siempre abierto entre instructor y estudiante.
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
    llamada: null,
    mic: null, // MediaStream local
    micId: null,
    silenciado: false,
    audio: null, // <audio> con la voz del otro
    cerrado: true,
    reintento: null,
    alMensaje: null, // function(texto)
    alEstado: null, // function(estado, detalle)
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

  function pedirMic() {
    if (s.mic) return Promise.resolve(s.mic);
    var audio = { echoCancellation: true, noiseSuppression: true, autoGainControl: true };
    if (s.micId) audio.deviceId = { ideal: s.micId };
    return navigator.mediaDevices.getUserMedia({ audio: audio }).then(function (m) {
      s.mic = m;
      m.getAudioTracks().forEach(function (t) {
        t.enabled = !s.silenciado;
      });
      return m;
    });
  }

  function oir(remota) {
    if (!s.audio) {
      s.audio = document.createElement('audio');
      s.audio.autoplay = true;
      s.audio.setAttribute('playsinline', '');
      s.audio.style.display = 'none';
      document.body.appendChild(s.audio);
    }
    s.audio.srcObject = remota;
    var p = s.audio.play();
    if (p && p.catch) p.catch(function () {
      // El navegador pide un clic antes de sonar: se reintenta con el próximo.
      document.addEventListener('pointerdown', function u() {
        document.removeEventListener('pointerdown', u);
        if (s.audio) s.audio.play().catch(function () {});
      });
    });
  }

  function usarLlamada(c) {
    if (s.llamada && s.llamada !== c) {
      try { s.llamada.close(); } catch (e) {}
    }
    s.llamada = c;
    c.on('stream', function (remota) {
      oir(remota);
      estado('conectado', 'voz');
    });
    c.on('close', function () {
      if (s.llamada === c) s.llamada = null;
    });
    c.on('error', function (e) {
      console.warn('sala voz', e);
    });
  }

  function usarConexion(c) {
    if (s.conn && s.conn !== c) {
      try { s.conn.close(); } catch (e) {}
    }
    s.conn = c;
    c.on('open', function () {
      s.unido = true;
      estado('conectado', s.llamada ? 'voz' : '');
      if (s.rol === 'estudiante') llamar();
    });
    c.on('data', function (d) {
      if (s.alMensaje && s.conn === c) s.alMensaje(typeof d === 'string' ? d : JSON.stringify(d));
    });
    c.on('close', function () {
      if (s.conn !== c) return;
      s.conn = null;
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

  function llamar() {
    if (s.cerrado || !s.peer) return;
    pedirMic()
      .then(function (m) {
        usarLlamada(s.peer.call(PREFIJO + s.codigo, m));
      })
      .catch(function (e) {
        estado('conectado', 'sin micrófono: ' + (e && e.name ? e.name : e));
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

  window.salaMdsd = {
    set alMensaje(f) { s.alMensaje = f; },
    set alEstado(f) { s.alEstado = f; },
    get estado() { return s.estadoActual || 'cerrado'; },

    /// Instructor: abre la sala con ese código. Resuelve 'ok' o rechaza con
    /// 'ocupado' (código en uso) u otro motivo.
    crear: function (codigo, micId) {
      this.cerrar();
      s.rol = 'instructor';
      s.codigo = codigo;
      s.micId = micId || null;
      s.cerrado = false;
      estado('conectando', '');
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
        p.on('call', function (c) {
          pedirMic()
            .then(function (m) { c.answer(m); })
            .catch(function () { c.answer(); })
            .then(function () { usarLlamada(c); });
        });
      });
    },

    /// Estudiante: entra a la sala del instructor.
    unir: function (codigo, micId) {
      this.cerrar();
      s.rol = 'estudiante';
      s.unido = false;
      s.codigo = codigo;
      s.micId = micId || null;
      s.cerrado = false;
      estado('conectando', '');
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

    cerrar: function () {
      s.cerrado = true;
      if (s.reintento) { clearTimeout(s.reintento); s.reintento = null; }
      try { if (s.llamada) s.llamada.close(); } catch (e) {}
      try { if (s.conn) s.conn.close(); } catch (e) {}
      try { if (s.peer) s.peer.destroy(); } catch (e) {}
      if (s.mic) s.mic.getTracks().forEach(function (t) { t.stop(); });
      if (s.audio) { s.audio.srcObject = null; }
      s.llamada = s.conn = s.peer = s.mic = null;
      if (s.rol) estado('cerrado', '');
      s.rol = null;
    },
  };
})();

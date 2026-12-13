// Vestíbulo: quién tiene el simulador abierto ahora mismo y qué salas dejan
// mirar. Sin servidor propio: el primer navegador que abre la página se queda
// con el nombre fijo «mdsd-sim-vestibulo-v1» en el servidor público de PeerJS
// y hace de central; los demás se le conectan y le cuentan su estado. La
// central arma la lista y se la manda a todos. Si la central se va, los demás
// se pelean el nombre (con una espera al azar) y el que gana sigue.
//
// Solo se comparte: nombre (si lo escribió), qué está haciendo, la pista, y el
// código de la sala solo si esa persona deja mirar.
//
// Dart lo usa desde lib/services/sala/sala_web.dart.
(function () {
  'use strict';
  var CENTRAL = 'mdsd-sim-vestibulo-v1';
  var LATIDO = 20000; // cada cuánto cada uno repite su estado
  var VENCE = 65000; // sin noticias en este tiempo = se fue

  var v = {
    peer: null,
    central: false,
    conn: null, // mi conexión a la central (si no soy la central)
    clientes: {}, // (central) id -> { conn, info, t }
    yo: { estado: 'menu', nombre: '', sala: null, espectadores: false, pista: '' },
    lista: [],
    alLista: null,
    eligiendo: null,
    reloj: null,
    armando: null,
    activo: false,
  };

  function opciones() {
    var o = { debug: 0 };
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

  function avisar(lista) {
    v.lista = lista;
    if (!v.alLista) return;
    try {
      v.alLista(JSON.stringify(lista));
    } catch (e) {
      console.warn('vestibulo', e);
    }
  }

  function limpiar(info) {
    info = info || {};
    var esp = !!info.espectadores && typeof info.sala === 'string' && /^[A-Z0-9]{4,8}$/.test(info.sala);
    return {
      estado: String(info.estado || 'menu').slice(0, 20),
      nombre: String(info.nombre || '').slice(0, 24),
      sala: esp ? info.sala : null,
      espectadores: esp,
      libre: esp && !!info.libre,
      pista: String(info.pista || '').slice(0, 4),
    };
  }

  // ------------------------------------------------------------ central

  function armarLista() {
    if (v.armando) return;
    v.armando = setTimeout(function () {
      v.armando = null;
      if (!v.central || !v.peer) return;
      var ahora = Date.now();
      var lista = [Object.assign({ id: v.peer.id }, limpiar(v.yo))];
      for (var id in v.clientes) {
        var c = v.clientes[id];
        if (!c.conn.open || ahora - c.t > VENCE) {
          try { c.conn.close(); } catch (e) {}
          delete v.clientes[id];
          continue;
        }
        if (c.info) lista.push(Object.assign({ id: id }, c.info));
      }
      var texto = JSON.stringify({ t: 'lista', lista: lista });
      for (var k in v.clientes) {
        try {
          if (v.clientes[k].conn.open) v.clientes[k].conn.send(texto);
        } catch (e) {}
      }
      avisar(lista);
    }, 250);
  }

  function aceptar(c) {
    var id = c.peer;
    var viejo = v.clientes[id];
    if (viejo && viejo.conn !== c) {
      try { viejo.conn.close(); } catch (e) {}
    }
    v.clientes[id] = { conn: c, info: null, t: Date.now() };
    c.on('open', armarLista);
    c.on('data', function (d) {
      var j;
      try {
        j = typeof d === 'string' ? JSON.parse(d) : d;
      } catch (e) {
        return;
      }
      var cl = v.clientes[id];
      if (!cl || cl.conn !== c || !j || j.t !== 'yo') return;
      cl.info = limpiar(j);
      cl.t = Date.now();
      armarLista();
    });
    c.on('close', function () {
      if (v.clientes[id] && v.clientes[id].conn === c) {
        delete v.clientes[id];
        armarLista();
      }
    });
    c.on('error', function () {});
  }

  // ------------------------------------------------------------- elegir

  function soltar() {
    if (v.conn) {
      try { v.conn.close(); } catch (e) {}
    }
    v.conn = null;
    for (var id in v.clientes) {
      try { v.clientes[id].conn.close(); } catch (e) {}
    }
    v.clientes = {};
    if (v.peer) {
      try { v.peer.destroy(); } catch (e) {}
    }
    v.peer = null;
    v.central = false;
  }

  /// Se fue la central (o la perdí): espero un poco al azar y pruebo quedarme con el nombre.
  function reelegir(espera) {
    if (!v.activo || v.eligiendo) return;
    soltar();
    v.eligiendo = setTimeout(function () {
      v.eligiendo = null;
      serCentral();
    }, espera === undefined ? 300 + Math.random() * 2500 : espera);
  }

  function serCentral() {
    if (!v.activo || typeof Peer === 'undefined') return;
    var p;
    try {
      p = new Peer(CENTRAL, opciones());
    } catch (e) {
      return;
    }
    v.peer = p;
    var abierto = false;
    p.on('open', function () {
      abierto = true;
      v.central = true;
      armarLista();
    });
    p.on('connection', aceptar);
    p.on('disconnected', function () {
      // Perdí el servidor de señalización: intento volver; si otro se quedó con el nombre, paso a ser cliente.
      if (v.peer === p && !p.destroyed) setTimeout(function () { if (v.peer === p && !p.destroyed) p.reconnect(); }, 2000);
    });
    p.on('error', function (e) {
      if (v.peer !== p) return;
      var tipo = e && e.type;
      if (tipo === 'unavailable-id') {
        if (abierto) reelegir();
        else {
          try { p.destroy(); } catch (err) {}
          v.peer = null;
          serCliente();
        }
      } else if (!abierto) {
        reelegir(8000 + Math.random() * 4000); // sin servidor: reintento más tarde
      }
    });
  }

  function serCliente() {
    if (!v.activo) return;
    var p;
    try {
      p = new Peer(opciones());
    } catch (e) {
      return;
    }
    v.peer = p;
    v.central = false;
    p.on('open', function () {
      var c = p.connect(CENTRAL, { reliable: true, serialization: 'json' });
      v.conn = c;
      c.on('open', mandarYo);
      c.on('data', function (d) {
        var j;
        try {
          j = typeof d === 'string' ? JSON.parse(d) : d;
        } catch (e) {
          return;
        }
        if (j && j.t === 'lista' && Array.isArray(j.lista)) avisar(j.lista);
      });
      c.on('close', function () {
        if (v.conn === c) reelegir();
      });
      c.on('error', function () {});
    });
    p.on('error', function (e) {
      if (v.peer !== p) return;
      var tipo = e && e.type;
      if (tipo === 'peer-unavailable' || tipo === 'network' || tipo === 'server-error' || tipo === 'socket-error') reelegir(tipo === 'peer-unavailable' ? undefined : 8000);
    });
    p.on('disconnected', function () {
      if (v.peer === p && !p.destroyed) setTimeout(function () { if (v.peer === p && !p.destroyed) p.reconnect(); }, 2000);
    });
  }

  function mandarYo() {
    if (v.central) {
      armarLista();
      return;
    }
    if (v.conn && v.conn.open) {
      try {
        v.conn.send(JSON.stringify(Object.assign({ t: 'yo' }, limpiar(v.yo))));
      } catch (e) {}
    }
  }

  window.vestibuloMdsd = {
    set alLista(f) {
      v.alLista = f;
      if (f && v.lista.length) avisar(v.lista);
    },
    iniciar: function () {
      if (v.activo) return;
      v.activo = true;
      serCentral();
      v.reloj = setInterval(function () {
        if (v.central) armarLista();
        else mandarYo();
      }, LATIDO);
      window.addEventListener('pagehide', function () {
        v.activo = false;
        soltar();
      });
    },
    /// Mi estado (texto JSON): { estado, nombre, sala, espectadores, pista }.
    estado: function (texto) {
      try {
        v.yo = JSON.parse(texto);
      } catch (e) {
        return;
      }
      mandarYo();
    },
    get miId() {
      return v.peer ? v.peer.id : '';
    },
    /// Para revisar desde la consola: la última lista y si soy la central.
    get lista() {
      return v.lista;
    },
    get soyCentral() {
      return v.central;
    },
  };
})();

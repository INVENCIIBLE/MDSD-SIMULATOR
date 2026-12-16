// Whisper en el propio navegador (Transformers.js), para el reconocimiento
// de voz del simulador. Es gratis: el modelo se descarga de Hugging Face la
// primera vez (unos 80 MB) y queda guardado en el navegador.
//
// Se usa con la barra espaciadora (pulsar para hablar): graba mientras se
// mantiene la barra y, al soltarla, Whisper escribe lo que se dijo.

const LIBRERIA = 'https://cdn.jsdelivr.net/npm/@huggingface/transformers@3';
const MODELO = 'onnx-community/whisper-base';

// Frases que Whisper inventa cuando solo hay silencio o ruido.
const INVENTADAS = [
  /subt[ií]tulos/i, /amara\.org/i, /gracias por ver/i, /suscr[ií]bete/i, /thanks? for watching/i,
  /^\W*(gracias|thank you|you)\W*$/i, /^\W*$/,
];

let asr = null;
let cargando = null;
let estado = 'sin_cargar'; // sin_cargar | cargando | listo | error
let progreso = 0; // 0 a 1 mientras se descarga
let error = '';
let dispositivo = '';
let stream = null;
let grabadora = null;
let trozos = [];
// Whisper hace una cosa a la vez: lo que se va oyendo y la frase final van en cola.
let cola = Promise.resolve();
function enCola(f) {
  const p = cola.then(f, f);
  cola = p.catch(() => {});
  return p;
}

async function decodificar(blob) {
  if (!blob.size) return null;
  const ctx = new AudioContext({ sampleRate: 16000 });
  try {
    const buf = await ctx.decodeAudioData(await blob.arrayBuffer());
    return buf.getChannelData(0);
  } finally {
    ctx.close();
  }
}

async function escribir(audio, idioma) {
  if (!audio || audio.length < 16000 * 0.4) return '';
  if (!(await cargar())) throw new Error(error || 'Whisper no cargó');
  const opciones = { task: 'transcribe' };
  if (idioma === 'es') opciones.language = 'spanish';
  if (idioma === 'en') opciones.language = 'english';
  const r = await asr(audio, opciones);
  const texto = String((r && r.text) || '').replace(/\s+/g, ' ').trim();
  return INVENTADAS.some((x) => x.test(texto)) ? '' : texto;
}

async function crear(pipeline, opciones) {
  return pipeline('automatic-speech-recognition', MODELO, opciones);
}

async function cargar() {
  if (asr) return true;
  if (!cargando) {
    cargando = (async () => {
      estado = 'cargando';
      error = '';
      progreso = 0;
      const { pipeline } = await import(LIBRERIA);
      const archivos = {};
      const alProgreso = (p) => {
        if (p && p.file && typeof p.loaded === 'number' && p.total) {
          archivos[p.file] = [p.loaded, p.total];
          let l = 0, t = 0;
          for (const [a, b] of Object.values(archivos)) { l += a; t += b; }
          progreso = t ? l / t : 0;
        }
      };
      let gpu = false;
      try {
        gpu = !!(navigator.gpu && (await navigator.gpu.requestAdapter()));
      } catch (_) { gpu = false; }
      if (gpu) {
        try {
          asr = await crear(pipeline, { device: 'webgpu', dtype: { encoder_model: 'fp32', decoder_model_merged: 'q4' }, progress_callback: alProgreso });
          dispositivo = 'webgpu';
        } catch (_) { asr = null; }
      }
      if (!asr) {
        asr = await crear(pipeline, { dtype: 'q8', progress_callback: alProgreso });
        dispositivo = 'wasm';
      }
      estado = 'listo';
      progreso = 1;
    })().catch((e) => {
      estado = 'error';
      error = String((e && e.message) || e);
      asr = null;
      cargando = null;
    });
  }
  await cargando;
  return !!asr;
}

function soltarMicrofono() {
  if (stream) stream.getTracks().forEach((t) => t.stop());
  stream = null;
}

async function grabar(idMicrofono) {
  cancelar();
  try {
    const audio = { echoCancellation: true, noiseSuppression: true, autoGainControl: true };
    if (idMicrofono) audio.deviceId = { exact: idMicrofono };
    stream = await navigator.mediaDevices.getUserMedia({ audio });
    trozos = [];
    grabadora = new MediaRecorder(stream);
    grabadora.ondataavailable = (e) => { if (e.data && e.data.size) trozos.push(e.data); };
    grabadora.start();
    return true;
  } catch (e) {
    error = String((e && e.message) || e);
    soltarMicrofono();
    grabadora = null;
    return false;
  }
}

// idioma: 'es', 'en' o '' (que Whisper lo detecte).
async function transcribir(idioma) {
  const rec = grabadora;
  if (!rec) return '';
  grabadora = null;
  if (rec.state !== 'inactive') {
    const parado = new Promise((r) => { rec.onstop = r; });
    rec.stop();
    await parado;
  }
  soltarMicrofono();
  const blob = new Blob(trozos, { type: rec.mimeType || 'audio/webm' });
  trozos = [];
  return enCola(async () => escribir(await decodificar(blob), idioma));
}

// Lo que se lleva dicho mientras todavía se mantiene la barra (para verlo
// en pantalla). Devuelve '' si no hay nada nuevo o el modelo no está listo.
async function parcial(idioma) {
  const rec = grabadora;
  if (!rec || rec.state !== 'recording' || !asr) return '';
  const llego = new Promise((r) => {
    const f = () => { rec.removeEventListener('dataavailable', f); r(); };
    rec.addEventListener('dataavailable', f);
  });
  rec.requestData();
  await llego;
  if (grabadora !== rec) return '';
  const blob = new Blob(trozos, { type: rec.mimeType || 'audio/webm' });
  return enCola(async () => {
    if (grabadora !== rec) return '';
    try {
      return await escribir(await decodificar(blob), idioma);
    } catch (_) {
      return '';
    }
  });
}

function cancelar() {
  if (grabadora && grabadora.state !== 'inactive') {
    try { grabadora.stop(); } catch (_) {}
  }
  grabadora = null;
  trozos = [];
  soltarMicrofono();
}

window.whisperMdsd = {
  cargar,
  grabar: (id) => grabar(id || ''),
  transcribir: (idioma) => transcribir(idioma || ''),
  parcial: (idioma) => parcial(idioma || ''),
  cancelar,
  get estado() { return estado; },
  get progreso() { return progreso; },
  get error() { return error; },
  get dispositivo() { return dispositivo; },
  get disponible() { return !!(navigator.mediaDevices && window.MediaRecorder && window.AudioContext); },
};

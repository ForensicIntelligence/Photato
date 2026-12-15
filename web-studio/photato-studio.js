'use strict';
const $ = id => document.getElementById(id);

// ---------- Global State ----------
const state = {
  mode: 'sandbox', // 'sandbox' | 'live'
  baseUrl: 'http://127.0.0.1:49152',
  token: '',
  tool: 'brush',
  width: 720,
  height: 480,
  docId: 'sandbox-doc-001',
  docName: 'Sunset_Poster.photato',
  revision: 1,
  layers: [],
  activeLayerId: null,
  selection: null, // { type:'rect'|'ellipse', x, y, w, h, inverted:false }
  history: [],
  historyIdx: -1,
  wire: [],
  selectedWire: -1,
  liveImageURL: null,
  busy: false,
  antsOffset: 0
};

const stageCanvas = $('stageCanvas');
const stageCtx = stageCanvas.getContext('2d');
const overlayCanvas = $('overlayCanvas');
const overlayCtx = overlayCanvas.getContext('2d');

// ---------- Utility Helpers ----------
function uid() {
  return crypto.randomUUID ? crypto.randomUUID() : 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, c => {
    const r = Math.random() * 16 | 0; return (c === 'x' ? r : (r & 0x3 | 0x8)).toString(16);
  });
}
function hexToRgba(hex, a = 1) {
  return {
    r: +(parseInt(hex.slice(1, 3), 16) / 255).toFixed(4),
    g: +(parseInt(hex.slice(3, 5), 16) / 255).toFixed(4),
    b: +(parseInt(hex.slice(5, 7), 16) / 255).toFixed(4),
    a: +a.toFixed(4)
  };
}
function setStatus(text, kind = 'sim') {
  $('statusText').textContent = text;
  const dot = $('statusDot');
  dot.className = 'status-dot' + (kind === 'ok' ? ' ok' : kind === 'err' ? ' err' : '');
}
function makeCanvas(w = state.width, h = state.height) {
  const c = document.createElement('canvas'); c.width = w; c.height = h; return c;
}
function cloneCanvas(src) {
  const c = makeCanvas(src.width, src.height);
  c.getContext('2d').drawImage(src, 0, 0);
  return c;
}
const BLEND_TO_CSS = {
  Normal: 'source-over', Multiply: 'multiply', Screen: 'screen', Overlay: 'overlay',
  'Soft Light': 'soft-light', 'Hard Light': 'hard-light', Darken: 'darken', Lighten: 'lighten',
  'Color Dodge': 'color-dodge', 'Color Burn': 'color-burn', Difference: 'difference',
  Exclusion: 'exclusion', Hue: 'hue', Saturation: 'saturation', Color: 'color', Luminosity: 'luminosity'
};

// ---------- Exact Photoshop 27.2.0 Modern Brightness/Contrast Math (Build 1056!) ----------
function evalModernBrightnessPos(u, bPos) {
  if (bPos <= 0) return u;
  if (bPos > 100) return evalModernBrightnessPos(evalModernBrightnessPos(u, 100), bPos - 100);
  const m = Math.pow(2, bPos / 110);
  const uk = 0.5 / m;
  if (u <= uk) return m * u;
  const s1 = Math.max(0.1, 1 / (1 + 12 * (m - 1)));
  const t = (u - uk) / (1 - uk);
  const t2 = t * t, t3 = t2 * t;
  return 0.5 * (2 * t3 - 3 * t2 + 1) + m * (1 - uk) * (t3 - 2 * t2 + t) + (-2 * t3 + 3 * t2) + s1 * (1 - uk) * (t3 - t2);
}
function evalModernBC(u, b, c) {
  let br = u;
  if (b > 0) br = Math.min(1, Math.max(0, evalModernBrightnessPos(u, b)));
  else if (b < 0) {
    let lo = 0, hi = 1;
    for (let i = 0; i < 24; i++) {
      const mid = 0.5 * (lo + hi);
      if (evalModernBrightnessPos(mid, -b) < u) lo = mid; else hi = mid;
    }
    br = 0.5 * (lo + hi);
  }
  if (c === 0) return br;
  const a = 0.095 * (c / 100);
  if (br <= 0.5) { const t = br * 2; return Math.min(1, Math.max(0, br - a * 4 * t * (1 - t))); }
  const t = (br - 0.5) * 2; return Math.min(1, Math.max(0, br + a * 4 * t * (1 - t)));
}

// ---------- Wire Inspector ----------
function logWire(method, path, reqBody, resObj, statusCode = 200) {
  const entry = {
    id: state.wire.length + 1,
    time: new Date().toLocaleTimeString(),
    method, path, statusCode,
    req: reqBody, res: resObj
  };
  state.wire.unshift(entry);
  if (state.wire.length > 60) state.wire.pop();
  state.selectedWire = 0;
  renderWire();
}
function renderWire() {
  $('wireCount').textContent = state.wire.length;
  const list = $('wireList');
  list.replaceChildren();
  state.wire.forEach((w, idx) => {
    const div = document.createElement('div');
    div.className = 'wire-item' + (idx === state.selectedWire ? ' active' : '');
    const cmdLabel = w.req && w.req.command ? w.req.command : w.path;
    div.innerHTML = `<span class="method-tag ${w.method}">${w.method}</span><span class="wire-label-trunc">${cmdLabel}</span><span class="dim-text">${w.statusCode}</span>`;
    div.onclick = () => { state.selectedWire = idx; renderWire(); };
    list.append(div);
  });
  const cur = state.wire[state.selectedWire];
  if (!cur) return;
  $('wireReq').innerHTML = `<div class="wire-pane-title">${cur.method} ${cur.path}</div>` +
    (cur.req ? JSON.stringify(cur.req, null, 2) : '(no request body)');
  $('wireRes').innerHTML = `<div class="wire-pane-title">HTTP ${cur.statusCode} · ${cur.time}</div>` +
    (typeof cur.res === 'string' ? cur.res : JSON.stringify(cur.res, null, 2));
}

// ---------- Sandbox Starter Document ----------
function initSandboxDocument() {
  state.width = 720; state.height = 480;
  stageCanvas.width = overlayCanvas.width = 720;
  stageCanvas.height = overlayCanvas.height = 480;
  state.docId = 'sandbox-doc-001';
  state.docName = 'Sunset_Poster.photato';
  state.revision = 1;
  state.selection = null;

  // Layer 0: Twilight Sky Background
  const bg = makeCanvas();
  const bctx = bg.getContext('2d');
  const sky = bctx.createLinearGradient(0, 0, 0, 480);
  sky.addColorStop(0, '#121833');
  sky.addColorStop(0.45, '#3b2459');
  sky.addColorStop(0.75, '#b8475a');
  sky.addColorStop(1, '#f3a452');
  bctx.fillStyle = sky; bctx.fillRect(0, 0, 720, 480);
  // Subtle stars
  bctx.fillStyle = 'rgba(255,255,255,0.75)';
  for (let i = 0; i < 45; i++) {
    const sx = (i * 97) % 700 + 10, sy = (i * 53) % 190 + 10;
    bctx.fillRect(sx, sy, i % 3 === 0 ? 2 : 1.2, i % 3 === 0 ? 2 : 1.2);
  }

  // Layer 1: Glowing Sun & Ridge
  const mid = makeCanvas();
  const mctx = mid.getContext('2d');
  const sunGrad = mctx.createRadialGradient(360, 260, 12, 360, 260, 130);
  sunGrad.addColorStop(0, '#fff7c2');
  sunGrad.addColorStop(0.45, '#ffbe55');
  sunGrad.addColorStop(0.7, 'rgba(255,112,67,0.45)');
  sunGrad.addColorStop(1, 'rgba(255,112,67,0)');
  mctx.fillStyle = sunGrad; mctx.beginPath(); mctx.arc(360, 260, 130, 0, Math.PI * 2); mctx.fill();
  mctx.fillStyle = '#251a3d';
  mctx.beginPath(); mctx.moveTo(0, 480); mctx.lineTo(0, 355); mctx.lineTo(135, 290); mctx.lineTo(270, 345);
  mctx.lineTo(430, 275); mctx.lineTo(590, 340); mctx.lineTo(720, 295); mctx.lineTo(720, 480); mctx.closePath(); mctx.fill();
  mctx.fillStyle = '#141026';
  mctx.beginPath(); mctx.moveTo(0, 480); mctx.lineTo(0, 395); mctx.lineTo(190, 345); mctx.lineTo(360, 390);
  mctx.lineTo(540, 330); mctx.lineTo(720, 380); mctx.lineTo(720, 480); mctx.closePath(); mctx.fill();

  // Layer 2: Paint Layer
  const paint = makeCanvas();

  // Layer 3: Editorial Title
  const txt = makeCanvas();
  const tctx = txt.getContext('2d');
  tctx.fillStyle = '#fff5e6';
  tctx.font = '700 50px -apple-system, BlinkMacSystemFont, sans-serif';
  tctx.textAlign = 'center';
  tctx.fillText('PHOTATO /v1', 360, 128);
  tctx.fillStyle = 'rgba(255, 240, 214, 0.78)';
  tctx.font = '500 16px -apple-system, BlinkMacSystemFont, sans-serif';
  tctx.fillText('STATEFUL NATIVE SWIFT ENGINE · INTERACTIVE WEB STUDIO', 360, 160);

  state.layers = [
    { id: uid(), name: 'Background Sky', visible: true, opacity: 1, blendMode: 'Normal', x: 0, y: 0, dropShadow: false, canvas: bg },
    { id: uid(), name: 'Sun & Mountains', visible: true, opacity: 1, blendMode: 'Normal', x: 0, y: 0, dropShadow: false, canvas: mid },
    { id: uid(), name: 'Brush Layer 1', visible: true, opacity: 1, blendMode: 'Normal', x: 0, y: 0, dropShadow: false, canvas: paint },
    { id: uid(), name: 'Headline Type', visible: true, opacity: 1, blendMode: 'Normal', x: 0, y: 0, dropShadow: true, canvas: txt }
  ];
  state.activeLayerId = state.layers[2].id;
  state.history = []; state.historyIdx = -1;
  pushHistory('Open Sunset_Poster.photato');
  compositeSandbox();
  renderUI();
}

function snapshotSandbox(label) {
  return {
    label,
    revision: state.revision,
    activeLayerId: state.activeLayerId,
    selection: state.selection ? { ...state.selection } : null,
    layers: state.layers.map(l => ({ ...l, canvas: l.canvas ? cloneCanvas(l.canvas) : null }))
  };
}
function pushHistory(label) {
  state.history = state.history.slice(0, state.historyIdx + 1);
  state.history.push(snapshotSandbox(label));
  if (state.history.length > 30) state.history.shift();
  state.historyIdx = state.history.length - 1;
}
function restoreHistory(idx) {
  const snap = state.history[idx];
  if (!snap) return;
  state.historyIdx = idx;
  state.revision = snap.revision;
  state.activeLayerId = snap.activeLayerId;
  state.selection = snap.selection ? { ...snap.selection } : null;
  state.layers = snap.layers.map(l => ({ ...l, canvas: l.canvas ? cloneCanvas(l.canvas) : null }));
  compositeSandbox();
  renderUI();
}

function activeLayer() {
  return state.layers.find(l => l.id === state.activeLayerId) || state.layers[state.layers.length - 1];
}

function compositeSandbox() {
  if (state.mode !== 'sandbox') return;
  stageCtx.clearRect(0, 0, state.width, state.height);
  for (const l of state.layers) {
    if (!l.visible || !l.canvas) continue;
    stageCtx.save();
    stageCtx.globalAlpha = l.opacity;
    stageCtx.globalCompositeOperation = BLEND_TO_CSS[l.blendMode] || 'source-over';
    if (l.dropShadow) {
      stageCtx.shadowColor = 'rgba(0,0,0,0.68)';
      stageCtx.shadowBlur = 12;
      stageCtx.shadowOffsetX = 4;
      stageCtx.shadowOffsetY = 6;
    }
    stageCtx.drawImage(l.canvas, l.x, l.y);
    stageCtx.restore();
  }
}

// ---------- Live Photato /v1 Transport (auto-uses /proxy/photato if served via serve.py!) ----------
function isProxied() {
  return location.protocol.startsWith('http') && location.hostname === '127.0.0.1';
}
async function liveFetch(path, body = null) {
  const useProxy = isProxied() && !state.baseUrl.startsWith(location.origin);
  const url = useProxy ? '/proxy/photato' + path : state.baseUrl.replace(/\/$/, '') + path;
  const headers = { 'Authorization': 'Bearer ' + state.token };
  const engineSel = $('engineMode');
  if (engineSel && engineSel.value) headers['X-Photato-Engine-Mode'] = engineSel.value;
  if (useProxy) headers['X-Proxy-Target'] = state.baseUrl.replace(/\/$/, '');
  if (body) headers['Content-Type'] = 'application/json';
  const resp = await fetch(url, {
    method: body ? 'POST' : 'GET',
    headers,
    body: body ? JSON.stringify(body) : undefined,
    cache: 'no-store'
  });
  if (!resp.ok) {
    let msg = `HTTP ${resp.status}`;
    try { const err = await resp.json(); msg = err.error || err.message || msg; } catch {}
    logWire(body ? 'POST' : 'GET', path, body, { error: msg }, resp.status);
    throw new Error(msg);
  }
  return resp;
}

async function refreshLivePreview(docObj) {
  state.docId = docObj.id;
  state.docName = docObj.name;
  state.width = docObj.width;
  state.height = docObj.height;
  state.revision = docObj.revision;
  state.layers = (docObj.layers || []).map(l => ({
    id: l.id, name: l.name, visible: l.visible, opacity: l.opacity,
    blendMode: l.blendMode || 'Normal', x: l.x || 0, y: l.y || 0,
    dropShadow: Boolean(l.style && l.style.effects && l.style.effects.length),
    canvas: null
  }));
  if (!state.layers.some(l => l.id === state.activeLayerId)) {
    state.activeLayerId = docObj.activeLayerID || (state.layers[state.layers.length - 1] && state.layers[state.layers.length - 1].id);
  }
  const resp = await liveFetch(`/v1/documents/${state.docId}/preview.png`);
  const blob = await resp.blob();
  const img = new Image();
  const url = URL.createObjectURL(blob);
  await new Promise((res, rej) => { img.onload = res; img.onerror = rej; img.src = url; });
  stageCanvas.width = overlayCanvas.width = img.naturalWidth || state.width;
  stageCanvas.height = overlayCanvas.height = img.naturalHeight || state.height;
  stageCtx.clearRect(0, 0, stageCanvas.width, stageCanvas.height);
  stageCtx.drawImage(img, 0, 0);
  if (state.liveImageURL) URL.revokeObjectURL(state.liveImageURL);
  state.liveImageURL = url;
  renderUI();
}

// ---------- Unified Command Dispatcher (Works identically in Live & Sandbox!) ----------
async function sendPhotatoCommand(command, parameters = {}, sandboxAction = null, label = command) {
  const path = `/v1/documents/${state.docId}/commands`;
  const payload = { command, revision: String(state.revision), parameters };

  if (state.mode === 'live') {
    try {
      setStatus(`Executing ${command} on Photato…`, 'ok');
      const resp = await liveFetch(path, payload);
      const updated = await resp.json();
      logWire('POST', path, payload, { id: updated.id, revision: updated.revision, layers: (updated.layers || []).length, canUndo: updated.canUndo, canRedo: updated.canRedo }, resp.status);
      await refreshLivePreview(updated);
      setStatus(`Live Photato · ${command} succeeded (rev ${state.revision})`, 'ok');
    } catch (e) {
      setStatus(`Photato error: ${e.message}`, 'err');
    }
    return;
  }

  // Sandbox Mode: apply local canvas operation AND emit the exact Photato /v1 JSON envelope!
  if (sandboxAction) sandboxAction();
  state.revision += 1;
  if (command !== 'history.undo' && command !== 'history.redo') pushHistory(label);
  compositeSandbox();
  renderUI();
  logWire('POST', path, payload, {
    id: state.docId,
    name: state.docName,
    revision: String(state.revision),
    width: state.width,
    height: state.height,
    activeLayerID: state.activeLayerId,
    layers: state.layers.map(l => ({ id: l.id, name: l.name, visible: l.visible, opacity: +l.opacity.toFixed(2), blendMode: l.blendMode, x: l.x, y: l.y })),
    canUndo: state.historyIdx > 0,
    canRedo: state.historyIdx < state.history.length - 1
  }, 200);
  setStatus(`Sandbox · ${command} (rev ${state.revision})`, 'sim');
}

// ---------- Selection Clipping Helper ----------
function clipSelection(ctx) {
  if (!state.selection) return;
  const s = state.selection;
  ctx.beginPath();
  if (s.inverted) {
    ctx.rect(0, 0, state.width, state.height);
  }
  if (s.type === 'ellipse') {
    ctx.ellipse(s.x + s.w / 2, s.y + s.h / 2, Math.abs(s.w / 2), Math.abs(s.h / 2), 0, 0, Math.PI * 2, s.inverted);
  } else {
    if (s.inverted) {
      ctx.moveTo(s.x, s.y); ctx.lineTo(s.x, s.y + s.h); ctx.lineTo(s.x + s.w, s.y + s.h); ctx.lineTo(s.x + s.w, s.y); ctx.closePath();
    } else {
      ctx.rect(s.x, s.y, s.w, s.h);
    }
  }
  ctx.clip(s.inverted ? 'evenodd' : 'nonzero');
}

// ---------- Pointer / Canvas Interaction ----------
let dragging = false, dragStart = null, strokePoints = [], moveOrig = null;

function canvasCoords(e) {
  const rect = stageCanvas.getBoundingClientRect();
  return {
    x: Math.round((e.clientX - rect.left) * (stageCanvas.width / rect.width)),
    y: Math.round((e.clientY - rect.top) * (stageCanvas.height / rect.height))
  };
}

function paintDab(ctx, x, y, size, hardness, colorHex, flow, erase) {
  ctx.save();
  clipSelection(ctx);
  ctx.globalCompositeOperation = erase ? 'destination-out' : 'source-over';
  const r = Math.max(1, size / 2);
  const g = ctx.createRadialGradient(x, y, r * (hardness / 100) * 0.85, x, y, r);
  const rgb = hexToRgba(colorHex, flow / 100);
  const cStr = erase ? `rgba(0,0,0,${rgb.a})` : `rgba(${Math.round(rgb.r*255)},${Math.round(rgb.g*255)},${Math.round(rgb.b*255)},${rgb.a})`;
  const cZero = erase ? 'rgba(0,0,0,0)' : `rgba(${Math.round(rgb.r*255)},${Math.round(rgb.g*255)},${Math.round(rgb.b*255)},0)`;
  g.addColorStop(0, cStr);
  g.addColorStop(1, cZero);
  ctx.fillStyle = g;
  ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fill();
  ctx.restore();
}

stageCanvas.addEventListener('pointerdown', e => {
  const pt = canvasCoords(e);
  const layer = activeLayer();
  if (!layer) return;

  if (state.tool === 'eyedropper') {
    const px = stageCtx.getImageData(Math.max(0, Math.min(stageCanvas.width - 1, pt.x)), Math.max(0, Math.min(stageCanvas.height - 1, pt.y)), 1, 1).data;
    const hex = '#' + [px[0], px[1], px[2]].map(v => v.toString(16).padStart(2, '0')).join('');
    $('fgColor').value = hex;
    logWire('POST', `/v1/documents/${state.docId}/commands`, { command: 'color.sample', revision: String(state.revision), parameters: { x: pt.x, y: pt.y } }, { hex, r: +(px[0]/255).toFixed(3), g: +(px[1]/255).toFixed(3), b: +(px[2]/255).toFixed(3) }, 200);
    setStatus(`Sampled color ${hex} at (${pt.x}, ${pt.y})`, state.mode === 'live' ? 'ok' : 'sim');
    return;
  }

  if (state.tool === 'fill') {
    const rgba = hexToRgba($('fgColor').value, Number($('brushFlow').value) / 100);
    sendPhotatoCommand('pixels.fill', { layerID: layer.id, color: rgba, opacity: rgba.a, mode: 'normal' }, () => {
      const ctx = layer.canvas.getContext('2d');
      ctx.save(); clipSelection(ctx);
      ctx.fillStyle = `rgba(${Math.round(rgba.r*255)},${Math.round(rgba.g*255)},${Math.round(rgba.b*255)},${rgba.a})`;
      ctx.fillRect(-layer.x, -layer.y, state.width, state.height);
      ctx.restore();
    }, `Fill ${$('fgColor').value}`);
    return;
  }

  if (state.tool === 'text') {
    const text = prompt('Enter text for new Type layer:', 'Photato Web');
    if (!text) return;
    const hex = $('fgColor').value;
    const size = Math.max(16, Number($('brushSize').value) * 1.4);
    sendPhotatoCommand('text.create', {
      name: text.slice(0, 32), x: pt.x, y: pt.y,
      text: { content: text, fontSize: Math.round(size), color: hexToRgba(hex, 1) }
    }, () => {
      const c = makeCanvas();
      const tctx = c.getContext('2d');
      tctx.fillStyle = hex;
      tctx.font = `700 ${Math.round(size)}px -apple-system, BlinkMacSystemFont, sans-serif`;
      tctx.fillText(text, pt.x, pt.y);
      const nl = { id: uid(), name: text.slice(0, 28), visible: true, opacity: 1, blendMode: 'Normal', x: 0, y: 0, dropShadow: true, canvas: c };
      state.layers.push(nl); state.activeLayerId = nl.id;
    }, `Type "${text.slice(0, 18)}"`);
    return;
  }

  dragging = true;
  dragStart = pt;
  stageCanvas.setPointerCapture(e.pointerId);

  if (state.tool === 'brush' || state.tool === 'eraser') {
    strokePoints = [{ x: pt.x, y: pt.y, pressure: 1, time: 0 }];
    if (state.mode === 'sandbox' && layer.canvas) {
      paintDab(layer.canvas.getContext('2d'), pt.x - layer.x, pt.y - layer.y, Number($('brushSize').value), Number($('brushHard').value), $('fgColor').value, Number($('brushFlow').value), state.tool === 'eraser');
      compositeSandbox();
    }
  } else if (state.tool === 'move') {
    moveOrig = { x: layer.x, y: layer.y };
  }
});

stageCanvas.addEventListener('pointermove', e => {
  const pt = canvasCoords(e);
  const selStr = state.selection ? `${state.selection.w}×${state.selection.h}` : 'None';
  $('cursorInfo').textContent = `X: ${pt.x}, Y: ${pt.y} · Selection: ${selStr}`;
  if (!dragging) return;
  const layer = activeLayer();

  if (state.tool === 'brush' || state.tool === 'eraser') {
    const prev = strokePoints[strokePoints.length - 1];
    const dist = Math.hypot(pt.x - prev.x, pt.y - prev.y);
    if (dist < 2) return;
    strokePoints.push({ x: pt.x, y: pt.y, pressure: 1, time: strokePoints.length * 14 });
    if (state.mode === 'sandbox' && layer && layer.canvas) {
      const ctx = layer.canvas.getContext('2d');
      const steps = Math.max(1, Math.ceil(dist / Math.max(2, Number($('brushSize').value) * 0.2)));
      for (let i = 1; i <= steps; i++) {
        const t = i / steps;
        paintDab(ctx, prev.x + (pt.x - prev.x) * t - layer.x, prev.y + (pt.y - prev.y) * t - layer.y,
          Number($('brushSize').value), Number($('brushHard').value), $('fgColor').value, Number($('brushFlow').value), state.tool === 'eraser');
      }
      compositeSandbox();
    } else if (state.mode === 'live') {
      // Preview stroke live on overlay before committing paint.stroke on pointerup
      overlayCtx.strokeStyle = state.tool === 'eraser' ? 'rgba(255,255,255,0.6)' : $('fgColor').value;
      overlayCtx.lineWidth = Number($('brushSize').value);
      overlayCtx.lineCap = 'round';
      overlayCtx.beginPath(); overlayCtx.moveTo(prev.x, prev.y); overlayCtx.lineTo(pt.x, pt.y); overlayCtx.stroke();
    }
  } else if (state.tool === 'move' && layer && state.mode === 'sandbox') {
    layer.x = moveOrig.x + (pt.x - dragStart.x);
    layer.y = moveOrig.y + (pt.y - dragStart.y);
    compositeSandbox();
  } else if (state.tool === 'rect' || state.tool === 'ellipse') {
    state.selection = {
      type: state.tool,
      x: Math.min(dragStart.x, pt.x), y: Math.min(dragStart.y, pt.y),
      w: Math.abs(pt.x - dragStart.x), h: Math.abs(pt.y - dragStart.y),
      inverted: false
    };
  }
});

stageCanvas.addEventListener('pointerup', e => {
  if (!dragging) return;
  dragging = false;
  const pt = canvasCoords(e);
  const layer = activeLayer();
  if (!layer) return;

  if (state.tool === 'brush' || state.tool === 'eraser') {
    overlayCtx.clearRect(0, 0, overlayCanvas.width, overlayCanvas.height);
    const rgba = hexToRgba($('fgColor').value, 1);
    const params = {
      layerID: layer.id,
      target: 'pixels',
      points: strokePoints.slice(0, 120),
      brush: {
        size: Number($('brushSize').value),
        hardness: Number($('brushHard').value) / 100,
        opacity: Number($('brushFlow').value) / 100,
        color: rgba,
        erase: state.tool === 'eraser'
      }
    };
    if (state.tool === 'eraser') params.eraserMode = 'Brush';
    sendPhotatoCommand('paint.stroke', params, null, state.tool === 'eraser' ? 'Eraser Stroke' : 'Brush Stroke');
  } else if (state.tool === 'move') {
    const nx = moveOrig.x + (pt.x - dragStart.x);
    const ny = moveOrig.y + (pt.y - dragStart.y);
    sendPhotatoCommand('layer.move', { layerID: layer.id, x: nx, y: ny }, () => { layer.x = nx; layer.y = ny; }, `Move ${layer.name}`);
  } else if (state.tool === 'rect' || state.tool === 'ellipse') {
    if (!state.selection || state.selection.w < 3 || state.selection.h < 3) {
      state.selection = null;
      sendPhotatoCommand('selection.clear', {}, null, 'Deselect');
    } else if (state.tool === 'rect') {
      const s = state.selection;
      sendPhotatoCommand('selection.rectangle', { x: s.x, y: s.y, width: s.w, height: s.h }, null, 'Rectangular Marquee');
    } else {
      const s = state.selection;
      sendPhotatoCommand('selection.shape', { shape: { ellipse: { x: s.x, y: s.y, width: s.w, height: s.h } }, mode: 'replace', antiAlias: true }, null, 'Elliptical Marquee');
    }
  }
});

// Animated Marching Ants
function drawOverlay() {
  if (!dragging || (state.tool !== 'brush' && state.tool !== 'eraser')) {
    overlayCtx.clearRect(0, 0, overlayCanvas.width, overlayCanvas.height);
  }
  if (state.selection && state.selection.w > 1 && state.selection.h > 1) {
    const s = state.selection;
    overlayCtx.save();
    overlayCtx.lineWidth = 1;
    overlayCtx.setLineDash([5, 5]);
    overlayCtx.lineDashOffset = -state.antsOffset;
    overlayCtx.strokeStyle = '#ffffff';
    overlayCtx.beginPath();
    if (s.type === 'ellipse') overlayCtx.ellipse(s.x + s.w / 2, s.y + s.h / 2, s.w / 2, s.h / 2, 0, 0, Math.PI * 2);
    else overlayCtx.rect(s.x + 0.5, s.y + 0.5, s.w, s.h);
    overlayCtx.stroke();
    overlayCtx.lineDashOffset = -(state.antsOffset + 5);
    overlayCtx.strokeStyle = '#000000';
    overlayCtx.stroke();
    overlayCtx.restore();
    state.antsOffset = (state.antsOffset + 0.35) % 10;
  }
  requestAnimationFrame(drawOverlay);
}
requestAnimationFrame(drawOverlay);

// ---------- Sandbox Pixel Adjustments & Filters ----------
function mutateActivePixels(fn) {
  const layer = activeLayer();
  if (!layer || !layer.canvas) return;
  const ctx = layer.canvas.getContext('2d');
  const img = ctx.getImageData(0, 0, layer.canvas.width, layer.canvas.height);
  const d = img.data;
  const sel = state.selection;
  const inSel = (px, py) => {
    if (!sel) return true;
    const gx = px + layer.x, gy = py + layer.y;
    let inside = false;
    if (sel.type === 'ellipse') {
      const dx = (gx - (sel.x + sel.w / 2)) / Math.max(1, sel.w / 2);
      const dy = (gy - (sel.y + sel.h / 2)) / Math.max(1, sel.h / 2);
      inside = dx * dx + dy * dy <= 1;
    } else {
      inside = gx >= sel.x && gx < sel.x + sel.w && gy >= sel.y && gy < sel.y + sel.h;
    }
    return sel.inverted ? !inside : inside;
  };
  fn(d, layer.canvas.width, layer.canvas.height, inSel);
  ctx.putImageData(img, 0, 0);
}

// ---------- Render Inspector UI ----------
function renderUI() {
  $('docInfo').textContent = `${state.docName} · ${state.width} × ${state.height} · RGB 8-bit · rev ${state.revision}`;
  $('btnClearSel').disabled = !state.selection;
  $('btnInvSel').disabled = !state.selection;
  $('btnUndo').disabled = state.mode === 'sandbox' && state.historyIdx <= 0;
  $('btnRedo').disabled = state.mode === 'sandbox' && state.historyIdx >= state.history.length - 1;

  const list = $('layerList');
  list.replaceChildren();
  [...state.layers].reverse().forEach(l => {
    const row = document.createElement('div');
    row.className = 'layer-row' + (l.id === state.activeLayerId ? ' active' : '');
    const eye = document.createElement('button');
    eye.className = 'layer-eye' + (l.visible ? '' : ' off');
    eye.textContent = '👁';
    eye.onclick = ev => {
      ev.stopPropagation();
      sendPhotatoCommand('layer.visibility', { layerID: l.id, visible: !l.visible }, () => { l.visible = !l.visible; }, `Toggle ${l.name}`);
    };
    const thumb = document.createElement('div');
    thumb.className = 'layer-thumb';
    if (l.canvas) {
      const tc = document.createElement('canvas'); tc.width = 28; tc.height = 22;
      tc.getContext('2d').drawImage(l.canvas, 0, 0, 28, 22);
      thumb.append(tc);
    }
    const meta = document.createElement('div');
    meta.className = 'layer-meta';
    meta.innerHTML = `<div class="layer-name">${l.name}</div><div class="layer-sub">${l.blendMode} · ${Math.round(l.opacity * 100)}%${l.dropShadow ? ' · fx' : ''}</div>`;
    row.append(eye, thumb, meta);
    row.onclick = () => { state.activeLayerId = l.id; renderUI(); };
    list.append(row);
  });

  const cur = activeLayer();
  if (cur) {
    $('layerNameInput').value = cur.name;
    $('layerOpacity').value = Math.round(cur.opacity * 100);
    $('layerOpacityVal').textContent = Math.round(cur.opacity * 100) + '%';
    $('blendMode').value = cur.blendMode || 'Normal';
  }

  // History panel
  const hList = $('historyList');
  hList.replaceChildren();
  state.history.forEach((h, i) => {
    const row = document.createElement('div');
    row.className = 'layer-row' + (i === state.historyIdx ? ' active' : '');
    row.innerHTML = `<span class="mono-xs-dim">#${i + 1}</span><span class="layer-name">${h.label}</span>`;
    row.onclick = () => restoreHistory(i);
    hList.append(row);
  });
}

// ---------- Event Wiring ----------
document.querySelectorAll('.tool-btn').forEach(btn => {
  btn.onclick = () => selectTool(btn.dataset.tool);
});
function selectTool(tool) {
  state.tool = tool;
  document.querySelectorAll('.tool-btn').forEach(b => b.classList.toggle('active', b.dataset.tool === tool));
  const names = { move: 'Move', rect: 'Rect Marquee', ellipse: 'Ellipse Marquee', brush: 'Brush', eraser: 'Eraser', fill: 'Fill / Bucket', text: 'Type', eyedropper: 'Eyedropper' };
  $('activeToolLabel').textContent = names[tool] || tool;
  stageCanvas.classList.remove('cursor-move', 'cursor-copy', 'cursor-crosshair');
  stageCanvas.classList.add(tool === 'move' ? 'cursor-move' : tool === 'eyedropper' ? 'cursor-copy' : 'cursor-crosshair');
}
window.addEventListener('keydown', e => {
  if (['INPUT', 'TEXTAREA', 'SELECT'].includes(document.activeElement.tagName)) return;
  if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'z') {
    e.preventDefault();
    if (e.shiftKey) $('btnRedo').click(); else $('btnUndo').click();
    return;
  }
  const map = { v: 'move', m: 'rect', e: 'ellipse', b: 'brush', x: 'eraser', g: 'fill', t: 'text', i: 'eyedropper' };
  if (map[e.key.toLowerCase()]) selectTool(map[e.key.toLowerCase()]);
});

document.querySelectorAll('.panel-tab').forEach(tab => {
  tab.onclick = () => {
    document.querySelectorAll('.panel-tab').forEach(t => t.classList.toggle('active', t === tab));
    ['layers', 'adjust', 'api'].forEach(id => $('tab-' + id).hidden = tab.dataset.tab !== id);
  };
});

$('brushSize').oninput = () => $('brushSizeVal').textContent = $('brushSize').value + 'px';
$('brushHard').oninput = () => $('brushHardVal').textContent = $('brushHard').value + '%';
$('brushFlow').oninput = () => $('brushFlowVal').textContent = $('brushFlow').value + '%';
$('adjBright').oninput = () => $('adjBrightVal').textContent = $('adjBright').value;
$('adjContrast').oninput = () => $('adjContrastVal').textContent = $('adjContrast').value;
$('adjExposure').oninput = () => $('adjExposureVal').textContent = Number($('adjExposure').value).toFixed(1);
$('adjSat').oninput = () => $('adjSatVal').textContent = $('adjSat').value;
$('fltBlur').oninput = () => $('fltBlurVal').textContent = $('fltBlur').value + 'px';

// Layer Controls
$('layerOpacity').onchange = () => {
  const l = activeLayer(); if (!l) return;
  const op = Number($('layerOpacity').value) / 100;
  sendPhotatoCommand('layer.opacity', { layerID: l.id, opacity: op }, () => { l.opacity = op; }, `Opacity ${Math.round(op*100)}%`);
};
$('layerOpacity').oninput = () => {
  $('layerOpacityVal').textContent = $('layerOpacity').value + '%';
  const l = activeLayer();
  if (state.mode === 'sandbox' && l) { l.opacity = Number($('layerOpacity').value) / 100; compositeSandbox(); }
};
$('blendMode').onchange = () => {
  const l = activeLayer(); if (!l) return;
  const bm = $('blendMode').value;
  sendPhotatoCommand('layer.blendMode', { layerID: l.id, blendMode: bm }, () => { l.blendMode = bm; }, `Blend ${bm}`);
};
$('btnRenameLayer').onclick = () => {
  const l = activeLayer(); if (!l) return;
  const nm = $('layerNameInput').value.trim() || l.name;
  sendPhotatoCommand('layer.rename', { layerID: l.id, name: nm }, () => { l.name = nm; }, `Rename "${nm}"`);
};
$('btnNewLayer').onclick = () => {
  const nm = `Layer ${state.layers.length + 1}`;
  sendPhotatoCommand('layer.new', { name: nm }, () => {
    const nl = { id: uid(), name: nm, visible: true, opacity: 1, blendMode: 'Normal', x: 0, y: 0, dropShadow: false, canvas: makeCanvas() };
    state.layers.push(nl); state.activeLayerId = nl.id;
  }, `New ${nm}`);
};
$('btnDupLayer').onclick = () => {
  const l = activeLayer(); if (!l) return;
  sendPhotatoCommand('layer.duplicate', { layerID: l.id, name: l.name + ' copy' }, () => {
    const nl = { ...l, id: uid(), name: l.name + ' copy', x: l.x + 12, y: l.y + 12, canvas: l.canvas ? cloneCanvas(l.canvas) : makeCanvas() };
    state.layers.push(nl); state.activeLayerId = nl.id;
  }, `Duplicate ${l.name}`);
};
$('btnDelLayer').onclick = () => {
  const l = activeLayer(); if (!l || state.layers.length <= 1) return;
  sendPhotatoCommand('layer.delete', { layerID: l.id }, () => {
    state.layers = state.layers.filter(x => x.id !== l.id);
    state.activeLayerId = state.layers[state.layers.length - 1].id;
  }, `Delete ${l.name}`);
};
$('btnLayerUp').onclick = () => {
  const i = state.layers.findIndex(l => l.id === state.activeLayerId);
  if (i < 0 || i >= state.layers.length - 1) return;
  sendPhotatoCommand('layers.arrange', { layerIDs: [state.activeLayerId], operation: 'bringForward' }, () => {
    [state.layers[i], state.layers[i + 1]] = [state.layers[i + 1], state.layers[i]];
  }, 'Bring Forward');
};
$('btnLayerDown').onclick = () => {
  const i = state.layers.findIndex(l => l.id === state.activeLayerId);
  if (i <= 0) return;
  sendPhotatoCommand('layers.arrange', { layerIDs: [state.activeLayerId], operation: 'sendBackward' }, () => {
    [state.layers[i], state.layers[i - 1]] = [state.layers[i - 1], state.layers[i]];
  }, 'Send Backward');
};
$('btnFlatten').onclick = () => {
  sendPhotatoCommand('layer.flatten', { discardHiddenLayers: true }, () => {
    compositeSandbox();
    const flat = cloneCanvas(stageCanvas);
    state.layers = [{ id: uid(), name: 'Background', visible: true, opacity: 1, blendMode: 'Normal', x: 0, y: 0, dropShadow: false, canvas: flat }];
    state.activeLayerId = state.layers[0].id;
  }, 'Flatten Image');
};
$('btnDropShadow').onclick = () => {
  const l = activeLayer(); if (!l) return;
  const on = !l.dropShadow;
  sendPhotatoCommand('layer.style', {
    layerIDs: [l.id],
    style: on ? { effects: [{ kind: 'dropShadow', enabled: true, opacity: 0.75, distance: 6, size: 12, angle: 120, blendMode: 'Multiply' }] } : null
  }, () => { l.dropShadow = on; }, on ? 'Add Drop Shadow' : 'Clear Drop Shadow');
};
$('btnRemoveBg').onclick = () => {
  const l = activeLayer(); if (!l) return;
  sendPhotatoCommand('layer.removeBackground', { layerID: l.id, sampleAllLayers: false }, () => {
    // Sandbox radial subject vignette cutout
    mutateActivePixels((d, w, h) => {
      for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
        const dx = (x - w / 2) / (w * 0.34), dy = (y - h / 2) / (h * 0.42);
        const dist = Math.hypot(dx, dy);
        if (dist > 0.85) {
          const k = (y * w + x) * 4;
          const fade = Math.max(0, 1 - (dist - 0.85) / 0.25);
          d[k + 3] = Math.round(d[k + 3] * fade);
        }
      }
    });
  }, 'Remove Background');
};

// Selection & History
$('btnClearSel').onclick = () => sendPhotatoCommand('selection.clear', {}, () => { state.selection = null; }, 'Deselect');
$('btnInvSel').onclick = () => sendPhotatoCommand('selection.inverse', {}, () => { if (state.selection) state.selection.inverted = !state.selection.inverted; }, 'Invert Selection');
$('btnUndo').onclick = () => sendPhotatoCommand('history.undo', {}, () => { if (state.historyIdx > 0) restoreHistory(state.historyIdx - 1); }, 'Undo');
$('btnRedo').onclick = () => sendPhotatoCommand('history.redo', {}, () => { if (state.historyIdx < state.history.length - 1) restoreHistory(state.historyIdx + 1); }, 'Redo');

// Adjustments & Filters
$('btnApplyBC').onclick = () => {
  const l = activeLayer(); if (!l) return;
  const b = Number($('adjBright').value), c = Number($('adjContrast').value);
  const lut = new Uint8Array(256);
  for (let i = 0; i < 256; i++) lut[i] = Math.round(evalModernBC(i / 255, b, c) * 255);
  sendPhotatoCommand('layer.brightnessContrast', { layerID: l.id, brightness: b / 150, contrast: 1 + c / 100 }, () => {
    mutateActivePixels((d, w, h, inSel) => {
      for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
        if (!inSel(x, y)) continue;
        const k = (y * w + x) * 4;
        if (d[k + 3] === 0) continue;
        d[k] = lut[d[k]]; d[k + 1] = lut[d[k + 1]]; d[k + 2] = lut[d[k + 2]];
      }
    });
  }, `Brightness ${b} / Contrast ${c}`);
  $('adjBright').value = 0; $('adjBrightVal').textContent = '0';
  $('adjContrast').value = 0; $('adjContrastVal').textContent = '0';
};

$('btnApplyTone').onclick = async () => {
  const l = activeLayer(); if (!l) return;
  const ev = Number($('adjExposure').value), sat = Number($('adjSat').value);
  const gain = Math.pow(2, ev);
  const sFac = 1 + sat / 100;
  const sandboxTone = () => {
    mutateActivePixels((d, w, h, inSel) => {
      for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
        if (!inSel(x, y)) continue;
        const k = (y * w + x) * 4;
        if (d[k + 3] === 0) continue;
        let r = Math.min(255, d[k] * gain), g = Math.min(255, d[k + 1] * gain), b = Math.min(255, d[k + 2] * gain);
        const lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
        d[k] = Math.max(0, Math.min(255, lum + (r - lum) * sFac));
        d[k + 1] = Math.max(0, Math.min(255, lum + (g - lum) * sFac));
        d[k + 2] = Math.max(0, Math.min(255, lum + (b - lum) * sFac));
      }
    });
  };
  if (state.mode === 'live') {
    if (ev !== 0 || sat === 0) {
      await sendPhotatoCommand('adjustment.apply', { layerID: l.id, adjustment: { kind: 'exposure', exposure: ev, offset: 0, gammaCorrection: 1 } }, null, `Exposure ${ev.toFixed(1)}`);
    }
    if (sat !== 0) {
      await sendPhotatoCommand('adjustment.apply', { layerID: l.id, adjustment: { kind: 'vibrance', vibrance: 0, saturation: Math.round(sat) } }, null, `Saturation ${sat}`);
    }
  } else {
    await sendPhotatoCommand('adjustment.apply', { layerID: l.id, adjustment: ev !== 0 ? { kind: 'exposure', exposure: ev, offset: 0, gammaCorrection: 1 } : { kind: 'vibrance', vibrance: 0, saturation: Math.round(sat) } }, sandboxTone, `Exposure ${ev.toFixed(1)} / Sat ${sat}`);
  }
  $('adjExposure').value = 0; $('adjExposureVal').textContent = '0.0';
  $('adjSat').value = 0; $('adjSatVal').textContent = '0';
};

$('btnGaussian').onclick = () => {
  const l = activeLayer(); if (!l) return;
  const r = Number($('fltBlur').value);
  sendPhotatoCommand('filter.apply', { layerID: l.id, filter: { kind: 'gaussianBlur', radius: r } }, () => {
    const tmp = cloneCanvas(l.canvas);
    const ctx = l.canvas.getContext('2d');
    ctx.save(); clipSelection(ctx);
    ctx.filter = `blur(${r}px)`;
    ctx.clearRect(0, 0, l.canvas.width, l.canvas.height);
    ctx.drawImage(tmp, 0, 0);
    ctx.restore();
  }, `Gaussian Blur ${r}px`);
};

$('btnSharpen').onclick = () => {
  const l = activeLayer(); if (!l) return;
  sendPhotatoCommand('filter.apply', { layerID: l.id, filter: { kind: 'unsharpMask', amount: 120, radius: 1.5, threshold: 0 } }, () => {
    const blur = makeCanvas();
    const bctx = blur.getContext('2d');
    bctx.filter = 'blur(1.5px)'; bctx.drawImage(l.canvas, 0, 0);
    const bd = bctx.getImageData(0, 0, blur.width, blur.height).data;
    mutateActivePixels((d, w, h, inSel) => {
      for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
        if (!inSel(x, y)) continue;
        const k = (y * w + x) * 4;
        for (let c = 0; c < 3; c++) d[k + c] = Math.max(0, Math.min(255, d[k + c] + (d[k + c] - bd[k + c]) * 1.2));
      }
    });
  }, 'Unsharp Mask 120%');
};

$('btnNoise').onclick = () => {
  const l = activeLayer(); if (!l) return;
  sendPhotatoCommand('filter.apply', { layerID: l.id, filter: { kind: 'addNoise', amount: 14, distribution: 'gaussian', monochromatic: true } }, () => {
    mutateActivePixels((d, w, h, inSel) => {
      for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
        if (!inSel(x, y)) continue;
        const k = (y * w + x) * 4;
        if (d[k + 3] === 0) continue;
        const n = (Math.random() - 0.5) * 48;
        d[k] = Math.max(0, Math.min(255, d[k] + n));
        d[k + 1] = Math.max(0, Math.min(255, d[k + 1] + n));
        d[k + 2] = Math.max(0, Math.min(255, d[k + 2] + n));
      }
    });
  }, 'Add Noise 14%');
};

$('btnMatteBlack').onclick = () => {
  const l = activeLayer(); if (!l) return;
  sendPhotatoCommand('layer.matting', { layerID: l.id, mode: 'removeBlackMatte' }, () => {
    mutateActivePixels((d, w, h) => {
      for (let i = 0; i < d.length; i += 4) {
        const a = d[i + 3];
        if (a > 0 && a < 255) {
          const half = a >> 1;
          d[i] = Math.min(255, Math.floor((d[i] * 255 + half) / a));
          d[i + 1] = Math.min(255, Math.floor((d[i + 1] * 255 + half) / a));
          d[i + 2] = Math.min(255, Math.floor((d[i + 2] * 255 + half) / a));
        }
      }
    });
  }, 'Remove Black Matte');
};

$('btnDefringe').onclick = () => {
  const l = activeLayer(); if (!l) return;
  sendPhotatoCommand('layer.matting', { layerID: l.id, mode: 'defringe', width: 2 }, null, 'Defringe 2px');
};

$('btnFade50').onclick = () => {
  if (state.historyIdx < 1) { setStatus('Make an edit first before applying Edit > Fade.', 'err'); return; }
  sendPhotatoCommand('edit.fade', { opacity: 0.5, blendMode: 'Normal' }, () => {
    const prevSnap = state.history[state.historyIdx - 1];
    const curL = activeLayer();
    const prevL = prevSnap && prevSnap.layers.find(x => x.id === curL.id);
    if (curL && prevL && curL.canvas && prevL.canvas) {
      const ctx = curL.canvas.getContext('2d');
      ctx.save(); ctx.globalAlpha = 0.5; ctx.drawImage(prevL.canvas, 0, 0); ctx.restore();
    }
  }, 'Fade 50% Normal');
};

// Raw JSON Command Runner
$('btnSendRaw').onclick = () => {
  try {
    const obj = JSON.parse($('rawCmd').value);
    const params = { ...(obj.parameters || {}) };
    if (!params.layerID && activeLayer()) params.layerID = activeLayer().id;
    sendPhotatoCommand(obj.command, params, null, `Raw: ${obj.command}`);
  } catch (e) { setStatus('Invalid JSON: ' + e.message, 'err'); }
};

// Import Local Image as Layer
$('btnImportImg').onclick = () => $('fileInput').click();
$('fileInput').onchange = e => {
  const file = e.target.files[0]; if (!file) return;
  const img = new Image();
  img.onload = () => {
    const c = makeCanvas();
    const scale = Math.min(state.width / img.width, state.height / img.height, 1);
    const dw = img.width * scale, dh = img.height * scale;
    c.getContext('2d').drawImage(img, (state.width - dw) / 2, (state.height - dh) / 2, dw, dh);
    sendPhotatoCommand('layer.new', { name: file.name }, () => {
      const nl = { id: uid(), name: file.name, visible: true, opacity: 1, blendMode: 'Normal', x: 0, y: 0, dropShadow: false, canvas: c };
      state.layers.push(nl); state.activeLayerId = nl.id;
    }, `Import ${file.name}`);
  };
  img.src = URL.createObjectURL(file);
};

$('btnExport').onclick = () => {
  const a = document.createElement('a');
  a.download = state.docName.replace(/\.[^.]+$/, '') + '.png';
  a.href = stageCanvas.toDataURL('image/png');
  a.click();
};

// Connect Live Photato /v1 Server
$('btnConnect').onclick = async () => {
  state.baseUrl = $('baseUrl').value.trim().replace(/\/$/, '');
  state.token = $('token').value.trim();
  if (!state.token) { setStatus('Paste the Session Token from Photato’s API window first.', 'err'); return; }
  try {
    setStatus('Connecting to live Photato /v1 server…');
    const capResp = await liveFetch('/v1/capabilities');
    const caps = await capResp.json();
    const epInfo = caps.enginePrecision || {};
    logWire('GET', '/v1/capabilities', null, { commands: (caps.commands || []).length, build: caps.desktopPresentation && caps.desktopPresentation.installedBuild, engineMode: epInfo.mode, calibratedSurfaces: epInfo.calibratedSurfaceCount, resourceJobsEnabled: caps.resourceJobsEnabled }, 200);
    $('capSummary').textContent = `Connected to Photato Build ${(caps.desktopPresentation && caps.desktopPresentation.installedBuild) || '?'} · ${(caps.commands || []).length} live /v1 commands · ${epInfo.calibratedSurfaceCount || 0} calibrated surfaces (${epInfo.mode || 'default'}).`;

    const docsResp = await liveFetch('/v1/documents');
    const docsData = await docsResp.json();
    logWire('GET', '/v1/documents', null, { count: (docsData.documents || []).length }, 200);

    state.mode = 'live';
    $('modePill').textContent = 'Live Photato /v1';
    $('modePill').className = 'pill live';
    const sel = $('docSelect'); sel.replaceChildren();
    (docsData.documents || []).forEach(d => {
      const o = document.createElement('option'); o.value = d.id; o.textContent = `${d.name} (${d.width}×${d.height})`; sel.append(o);
    });
    if (docsData.documents && docsData.documents.length) {
      await refreshLivePreview(docsData.documents[0]);
      setStatus(`Connected to live Photato · ${docsData.documents.length} shared document(s).`, 'ok');
    } else {
      setStatus('Connected to Photato, but no document is shared yet. Click Share Current Document in Photato.', 'err');
    }
  } catch (e) {
    setStatus(`Connection failed: ${e.message}. Start serve.py if running cross-origin.`, 'err');
  }
};

$('btnSandbox').onclick = () => {
  state.mode = 'sandbox';
  $('modePill').textContent = 'Sandbox Mode';
  $('modePill').className = 'pill sim';
  const sel = $('docSelect'); sel.replaceChildren();
  const o = document.createElement('option'); o.value = 'sandbox-doc-001'; o.textContent = 'Sunset_Poster.photato (720×480)'; sel.append(o);
  initSandboxDocument();
  setStatus('Switched to interactive Sandbox Mode (all /v1 JSON payloads logged live).', 'sim');
};

$('btnRefresh').onclick = async () => {
  if (state.mode !== 'live') { compositeSandbox(); return; }
  try {
    const resp = await liveFetch(`/v1/documents/${$('docSelect').value}`);
    await refreshLivePreview(await resp.json());
    setStatus('Refreshed live composite from Photato.', 'ok');
  } catch (e) { setStatus(e.message, 'err'); }
};

// Wire Drawer Controls
$('wireToggle').onclick = e => {
  if (e.target.tagName === 'BUTTON') return;
  $('wireDrawer').classList.toggle('collapsed');
  $('wireChevron').textContent = $('wireDrawer').classList.contains('collapsed') ? '▸' : '▾';
};
$('btnClearWire').onclick = () => { state.wire = []; state.selectedWire = -1; renderWire(); };
$('docSelect').onchange = () => { if (state.mode === 'live') $('btnRefresh').click(); };
$('engineMode').onchange = () => { if (state.mode === 'live') $('btnRefresh').click(); };

$('btnCopyCurl').onclick = () => {
  const w = state.wire[state.selectedWire]; if (!w) return;
  const base = $('baseUrl').value.trim().replace(/\/$/, '');
  const mode = $('engineMode') ? $('engineMode').value : 'photoshop2026Calibrated';
  const curl = `curl -X ${w.method} "${base}${w.path}" \\\n  -H "Authorization: Bearer $PHOTATO_TOKEN" \\\n  -H "X-Photato-Engine-Mode: ${mode}"${w.req ? ` \\\n  -H "Content-Type: application/json" \\\n  -d '${JSON.stringify(w.req)}'` : ''}`;
  navigator.clipboard?.writeText(curl);
  setStatus('Copied curl command to clipboard!', state.mode === 'live' ? 'ok' : 'sim');
};

// Boot!
if (location.protocol.startsWith('http') && location.hostname === '127.0.0.1' && location.port && location.port !== '8787') {
  $('baseUrl').value = location.origin;
  state.baseUrl = location.origin;
}
initSandboxDocument();

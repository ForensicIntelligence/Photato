'use strict';
const $ = id => document.getElementById(id);

// ---------- State ----------
const st = {
  endpoint: 'create-composite',
  backend: 'sim', // 'sim' | 'photato-v2' | 'adobe-cloud'
  inputUrl: 'https://assets.example.com/studio-portrait.png',
  wire: [],
  selectedWire: -1,
  jobs: [],
  split: 100,
  // Visual builder configs for all 6 endpoints:
  composite: {
    width: 720, height: 480, mode: 'rgb', depth: 8, fill: 'white',
    headline: 'ADOBE API v2', subline: 'HEADLESS BATCH COMPOSITE JOB',
    textColor: '#ffffff', accentColor: '#2680eb', exposure: 0.2, outputType: 'image/png'
  },
  actions: {
    gaussianBlur: false, blurRadius: 4,
    unsharpMask: true, usmAmount: 120, usmRadius: 1.5,
    vibrance: true, vibVal: 35, satVal: 15,
    blackAndWhite: false,
    addNoise: false, noiseAmount: 12,
    mosaic: false, mosaicCell: 10,
    invert: false,
    flattenImage: true
  },
  edit: {
    exposure: 0.35, contrast: 22, highlights: -15, shadows: 25, whites: 10, blacks: -8,
    saturation: 12, vibrance: 28,
    texture: 15, clarity: 20, dehaze: 10, vignette: -18,
    sharpness: 35
  },
  rembg: {
    mode: 'cutout', trim: false, decontamination: 0.85,
    useBgColor: false, bgHex: '#1b2845'
  },
  artboard: {
    preset: 'social-pack'
  }
};

// Input & Output offscreen canvases (720×480)
const beforeCanvas = document.createElement('canvas'); beforeCanvas.width = 720; beforeCanvas.height = 480;
const afterCanvas = document.createElement('canvas'); afterCanvas.width = 720; afterCanvas.height = 480;
const previewCanvas = $('previewCanvas');
const pCtx = previewCanvas.getContext('2d');

function uid() {
  return crypto.randomUUID ? crypto.randomUUID() : 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, c => {
    const r = Math.random() * 16 | 0; return (c === 'x' ? r : (r & 0x3 | 0x8)).toString(16);
  });
}
function setStatus(text, kind = 'sim') {
  $('statusText').textContent = text;
  $('statusDot').className = 'status-dot' + (kind === 'ok' ? ' ok' : kind === 'err' ? ' err' : '');
}

// ---------- Starter Demo Photograph (Procedural Studio Product/Portrait Scene) ----------
function drawStarterInput() {
  const ctx = beforeCanvas.getContext('2d');
  const w = 720, h = 480;
  // Studio backdrop gradient
  const bg = ctx.createLinearGradient(0, 0, w, h);
  bg.addColorStop(0, '#17233b');
  bg.addColorStop(0.5, '#27436e');
  bg.addColorStop(1, '#101828');
  ctx.fillStyle = bg; ctx.fillRect(0, 0, w, h);
  // Soft studio rim lights
  const g1 = ctx.createRadialGradient(210, 160, 10, 210, 160, 240);
  g1.addColorStop(0, 'rgba(72,175,255,0.45)'); g1.addColorStop(1, 'rgba(72,175,255,0)');
  ctx.fillStyle = g1; ctx.fillRect(0, 0, w, h);
  const g2 = ctx.createRadialGradient(540, 340, 10, 540, 340, 230);
  g2.addColorStop(0, 'rgba(255,142,88,0.38)'); g2.addColorStop(1, 'rgba(255,142,88,0)');
  ctx.fillStyle = g2; ctx.fillRect(0, 0, w, h);
  // Table plane
  ctx.fillStyle = '#0d1320'; ctx.fillRect(0, 355, w, 125);
  ctx.strokeStyle = 'rgba(255,255,255,0.12)'; ctx.beginPath(); ctx.moveTo(0, 355); ctx.lineTo(w, 355); ctx.stroke();

  // Foreground Subject: Stylized Camera / Lens Object centered in frame
  ctx.save();
  ctx.shadowColor = 'rgba(0,0,0,0.6)'; ctx.shadowBlur = 24; ctx.shadowOffsetY = 14;
  // Camera body
  ctx.fillStyle = '#2b303a';
  ctx.beginPath(); ctx.roundRect(215, 165, 290, 195, 22); ctx.fill();
  ctx.fillStyle = '#3c4352';
  ctx.beginPath(); ctx.roundRect(290, 130, 140, 42, 12); ctx.fill();
  ctx.fillStyle = '#e85d4a'; ctx.beginPath(); ctx.arc(260, 195, 9, 0, Math.PI * 2); ctx.fill();
  ctx.restore();
  // Lens barrel
  const lens = ctx.createRadialGradient(360, 262, 14, 360, 262, 74);
  lens.addColorStop(0, '#58c7ff');
  lens.addColorStop(0.28, '#1b4785');
  lens.addColorStop(0.55, '#0a101c');
  lens.addColorStop(0.8, '#363d4a');
  lens.addColorStop(1, '#1a1e26');
  ctx.fillStyle = lens; ctx.beginPath(); ctx.arc(360, 262, 74, 0, Math.PI * 2); ctx.fill();
  ctx.strokeStyle = '#dcac70'; ctx.lineWidth = 3; ctx.beginPath(); ctx.arc(360, 262, 62, 0, Math.PI * 2); ctx.stroke();
  // Specular highlight
  ctx.fillStyle = 'rgba(255,255,255,0.75)'; ctx.beginPath(); ctx.ellipse(340, 240, 13, 7, -0.6, 0, Math.PI * 2); ctx.fill();

  // Copy to afterCanvas initially
  afterCanvas.getContext('2d').clearRect(0, 0, w, h);
  afterCanvas.getContext('2d').drawImage(beforeCanvas, 0, 0);
  renderSplitPreview();
}

function renderSplitPreview() {
  const w = previewCanvas.width, h = previewCanvas.height;
  const splitX = Math.round(w * (st.split / 100));
  pCtx.clearRect(0, 0, w, h);
  // Draw Before on right, After on left (up to splitX)
  pCtx.drawImage(beforeCanvas, 0, 0, w, h);
  if (splitX > 0) {
    pCtx.save();
    pCtx.beginPath(); pCtx.rect(0, 0, splitX, h); pCtx.clip();
    pCtx.clearRect(0, 0, splitX, h);
    pCtx.drawImage(afterCanvas, 0, 0, w, h);
    pCtx.restore();
  }
  if (st.split > 0 && st.split < 100) {
    pCtx.strokeStyle = '#2680eb'; pCtx.lineWidth = 2;
    pCtx.beginPath(); pCtx.moveTo(splitX, 0); pCtx.lineTo(splitX, h); pCtx.stroke();
    pCtx.fillStyle = 'rgba(20,21,24,0.8)';
    pCtx.fillRect(10, 10, 86, 22); pCtx.fillRect(w - 86, 10, 76, 22);
    pCtx.fillStyle = '#fff'; pCtx.font = '600 11px -apple-system, sans-serif';
    pCtx.fillText('JOB OUTPUT', 18, 25); pCtx.fillText('INPUT', w - 68, 25);
  }
}

// ---------- Exact Adobe Photoshop API v2 Request Payload Builders ----------
function buildPayload(ep = st.endpoint) {
  if (ep === 'create-composite') {
    const c = st.composite;
    return {
      image: {
        width: Number(c.width),
        height: Number(c.height),
        mode: c.mode,
        depth: Number(c.depth),
        fill: c.fill,
        resolution: { unit: 'density_unit', value: 72 },
        name: 'Web_Composite.psd'
      },
      edits: {
        layers: [
          {
            type: 'text_layer',
            name: 'Hero Headline',
            operation: { type: 'add', placement: { type: 'top' } },
            text: {
              content: c.headline,
              textOrientation: 'horizontal',
              frame: { type: 'area', bounds: { left: 48, top: 64, right: Math.max(120, Number(c.width) - 48), bottom: 150 } },
              characterStyles: [{ characterStyle: { fontSize: 48 } }]
            }
          },
          {
            type: 'adjustment_layer',
            name: 'Exposure Polish',
            operation: { type: 'add', placement: { type: 'top' } },
            adjustments: {
              type: 'exposure',
              exposure: { exposureValue: Number(c.exposure), offset: 0, gammaCorrection: 1 }
            }
          }
        ]
      },
      outputs: [{
        mediaType: c.outputType,
        destination: { validityPeriod: 3600 }
      }]
    };
  }

  if (ep === 'execute-actions') {
    const a = st.actions;
    const list = [];
    if (a.gaussianBlur) list.push({ _obj: 'gaussianBlur', radius: { _unit: 'pixelsUnit', _value: Number(a.blurRadius) } });
    if (a.unsharpMask) list.push({ _obj: 'unsharpMask', amount: { _unit: 'percentUnit', _value: Number(a.usmAmount) }, radius: { _unit: 'pixelsUnit', _value: Number(a.usmRadius) }, threshold: 0 });
    if (a.vibrance) list.push({ _obj: 'vibrance', vibrance: Number(a.vibVal), saturation: Number(a.satVal) });
    if (a.blackAndWhite) list.push({ _obj: 'blackAndWhite', red: 40, yellow: 60, grain: 40, cyan: 60, blue: 20, magenta: 80, useTint: false });
    if (a.addNoise) list.push({ _obj: 'addNoise', amount: { _unit: 'percentUnit', _value: Number(a.noiseAmount) }, distribution: { _enum: 'distribution', _value: 'gaussianDistribution' }, monochromatic: true });
    if (a.mosaic) list.push({ _obj: 'mosaic', cellSize: { _unit: 'pixelsUnit', _value: Number(a.mosaicCell) } });
    if (a.invert) list.push({ _obj: 'invert' });
    if (a.flattenImage) list.push({ _obj: 'flattenImage' });
    if (!list.length) list.push({ _obj: 'vibrance', vibrance: 0, saturation: 0 });
    return {
      image: { source: { url: st.inputUrl } },
      options: {
        actions: [{
          source: {
            contentType: 'application/json',
            content: JSON.stringify(list)
          }
        }]
      },
      outputs: [{
        mediaType: 'image/png',
        destination: { validityPeriod: 3600 }
      }]
    };
  }

  if (ep === 'edit') {
    const e = st.edit;
    return {
      image: { source: { url: st.inputUrl } },
      edits: {
        light: {
          exposure: Number(e.exposure),
          contrast: Number(e.contrast),
          highlights: Number(e.highlights),
          shadows: Number(e.shadows),
          whites: Number(e.whites),
          blacks: Number(e.blacks)
        },
        color: {
          saturation: Number(e.saturation),
          vibrance: Number(e.vibrance)
        },
        effects: {
          texture: Number(e.texture),
          clarity: Number(e.clarity),
          dehaze: Number(e.dehaze),
          vignette: Number(e.vignette)
        },
        sharpness: Number(e.sharpness)
      },
      outputs: [{
        mediaType: 'image/png',
        destination: { validityPeriod: 3600 }
      }]
    };
  }

  if (ep === 'remove-background') {
    const rb = st.rembg;
    const body = {
      image: { source: { url: st.inputUrl } },
      mode: rb.mode,
      trim: Boolean(rb.trim),
      colorDecontamination: Number(rb.decontamination),
      output: { mediaType: rb.mode === 'psd' ? 'image/vnd.adobe.photoshop' : 'image/png' }
    };
    if (rb.useBgColor && rb.mode === 'cutout') {
      body.backgroundColor = {
        red: parseInt(rb.bgHex.slice(1,3), 16),
        green: parseInt(rb.bgHex.slice(3,5), 16),
        blue: parseInt(rb.bgHex.slice(5,7), 16),
        alpha: 1
      };
    }
    return body;
  }

  if (ep === 'generate-manifest') {
    return {
      image: { source: { url: st.inputUrl } },
      includeLayerThumbnails: false,
      includeXmp: false,
      outputs: [{
        mediaType: 'application/json',
        destination: { embedded: 'json' }
      }]
    };
  }

  // create-artboard (pinned Adobe Photoshop API v2 images[] + artboardSpacing contract)
  const boards = st.artboard.preset === 'social-pack'
    ? [
        { source: { url: st.inputUrl }, name: 'Instagram Square' },
        { source: { url: st.inputUrl }, name: 'Story 9:16' },
        { source: { url: st.inputUrl }, name: 'Web Hero Banner' }
      ]
    : [
        { source: { url: st.inputUrl }, name: 'Desktop 1440' },
        { source: { url: st.inputUrl }, name: 'Mobile 390' }
      ];
  return {
    images: boards,
    artboardSpacing: 50,
    outputs: [
      { mediaType: 'image/png', destination: { validityPeriod: 3600 } },
      { mediaType: 'application/json', destination: { validityPeriod: 3600 } }
    ]
  };
}

function syncJsonBox() {
  $('jsonBox').value = JSON.stringify(buildPayload(), null, 2);
}

// ---------- Visual Builder Panel Renderer ----------
function renderBuilder() {
  const m = $('builderMount');
  m.replaceChildren();
  const ep = st.endpoint;

  const addInputUrlField = () => {
    const lbl = document.createElement('label');
    lbl.className = 'field-label-col';
    lbl.innerHTML = `Input Image Source URL (<code>image.source.url</code>)`;
    const inp = document.createElement('input');
    inp.value = st.inputUrl;
    inp.oninput = () => { st.inputUrl = inp.value; syncJsonBox(); };
    lbl.append(inp); m.append(lbl);
  };

  const addSlider = (label, obj, key, min, max, step = 1) => {
    const row = document.createElement('div');
    row.className = 'slider-row';
    row.innerHTML = `<span>${label}</span><input type="range" min="${min}" max="${max}" step="${step}" value="${obj[key]}"><output>${obj[key]}</output>`;
    const rng = row.querySelector('input'), out = row.querySelector('output');
    rng.oninput = () => { obj[key] = Number(rng.value); out.textContent = rng.value; syncJsonBox(); };
    m.append(row);
  };

  const addCheck = (label, obj, key) => {
    const lbl = document.createElement('label');
    lbl.className = 'check-row';
    lbl.innerHTML = `<input type="checkbox" ${obj[key] ? 'checked' : ''}><span>${label}</span>`;
    lbl.querySelector('input').onchange = e => { obj[key] = e.target.checked; syncJsonBox(); };
    m.append(lbl);
  };

  if (ep === 'create-composite') {
    const c = st.composite;
    m.innerHTML = `
      <div class="section-label">Document Specification (<code>image</code>)</div>
      <div class="field-row">
        <label class="field-label-sm">Width <input id="ccW" type="number" value="${c.width}"></label>
        <label class="field-label-sm">Height <input id="ccH" type="number" value="${c.height}"></label>
      </div>
      <div class="field-row">
        <select id="ccMode"><option value="rgb">RGB</option><option value="cmyk">CMYK</option><option value="lab">Lab</option><option value="grayscale">Grayscale</option></select>
        <select id="ccDepth"><option value="8">8-bit</option><option value="16">16-bit</option><option value="32">32-bit HDR</option></select>
        <select id="ccOut"><option value="image/png">PNG</option><option value="image/jpeg">JPEG</option><option value="image/vnd.adobe.photoshop">PSD</option></select>
      </div>
      <div class="section-label">Declarative Layer Edits (<code>edits.layers</code>)</div>
      <input id="ccHead" value="${c.headline}" placeholder="Headline text layer">
      <input id="ccSub" value="${c.subline}" placeholder="Subtitle text">
      <div class="field-row">
        <label class="field-label-color">Text <input id="ccTextCol" type="color" value="${c.textColor}"></label>
        <label class="field-label-color">Backdrop <input id="ccAccCol" type="color" value="${c.accentColor}"></label>
      </div>
    `;
    $('ccMode').value = c.mode; $('ccDepth').value = String(c.depth); $('ccOut').value = c.outputType;
    $('ccW').oninput = () => { c.width = Number($('ccW').value); syncJsonBox(); };
    $('ccH').oninput = () => { c.height = Number($('ccH').value); syncJsonBox(); };
    $('ccMode').onchange = () => { c.mode = $('ccMode').value; syncJsonBox(); };
    $('ccDepth').onchange = () => { c.depth = Number($('ccDepth').value); syncJsonBox(); };
    $('ccOut').onchange = () => { c.outputType = $('ccOut').value; syncJsonBox(); };
    $('ccHead').oninput = () => { c.headline = $('ccHead').value; syncJsonBox(); };
    $('ccSub').oninput = () => { c.subline = $('ccSub').value; syncJsonBox(); };
    $('ccTextCol').oninput = () => { c.textColor = $('ccTextCol').value; syncJsonBox(); };
    $('ccAccCol').oninput = () => { c.accentColor = $('ccAccCol').value; syncJsonBox(); };
    addSlider('Exposure EV', c, 'exposure', -2, 2, 0.1);
  } else if (ep === 'execute-actions') {
    addInputUrlField();
    const s = document.createElement('div'); s.className = 'section-label'; s.textContent = 'ActionJSON Descriptor Chain'; m.append(s);
    addCheck('Gaussian Blur (_obj: "gaussianBlur")', st.actions, 'gaussianBlur');
    addSlider('Blur Radius', st.actions, 'blurRadius', 1, 20, 1);
    addCheck('Unsharp Mask (_obj: "unsharpMask")', st.actions, 'unsharpMask');
    addSlider('USM Amount %', st.actions, 'usmAmount', 20, 300, 10);
    addCheck('Vibrance & Saturation (_obj: "vibrance")', st.actions, 'vibrance');
    addSlider('Vibrance', st.actions, 'vibVal', -100, 100, 5);
    addSlider('Saturation', st.actions, 'satVal', -100, 100, 5);
    addCheck('Black & White (_obj: "blackAndWhite")', st.actions, 'blackAndWhite');
    addCheck('Add Noise (_obj: "addNoise")', st.actions, 'addNoise');
    addCheck('Mosaic Pixelate (_obj: "mosaic")', st.actions, 'mosaic');
    addCheck('Invert (_obj: "invert")', st.actions, 'invert');
    addCheck('Flatten Image (_obj: "flattenImage")', st.actions, 'flattenImage');
  } else if (ep === 'edit') {
    addInputUrlField();
    const l1 = document.createElement('div'); l1.className = 'section-label'; l1.textContent = 'edits.light'; m.append(l1);
    addSlider('Exposure', st.edit, 'exposure', -3, 3, 0.05);
    addSlider('Contrast', st.edit, 'contrast', -100, 100, 1);
    addSlider('Highlights', st.edit, 'highlights', -100, 100, 1);
    addSlider('Shadows', st.edit, 'shadows', -100, 100, 1);
    const l2 = document.createElement('div'); l2.className = 'section-label'; l2.textContent = 'edits.color & edits.effects'; m.append(l2);
    addSlider('Vibrance', st.edit, 'vibrance', -100, 100, 1);
    addSlider('Saturation', st.edit, 'saturation', -100, 100, 1);
    addSlider('Clarity', st.edit, 'clarity', -100, 100, 1);
    addSlider('Vignette', st.edit, 'vignette', -100, 100, 1);
    addSlider('Sharpness', st.edit, 'sharpness', 0, 150, 5);
  } else if (ep === 'remove-background') {
    addInputUrlField();
    const sel = document.createElement('select');
    sel.innerHTML = `<option value="cutout">mode: cutout (Transparent Subject)</option><option value="mask">mode: mask (Grayscale Alpha Mask)</option><option value="psd">mode: psd (Layered Mask PSD)</option>`;
    sel.value = st.rembg.mode;
    sel.onchange = () => { st.rembg.mode = sel.value; syncJsonBox(); };
    m.append(sel);
    addCheck('Trim transparent bounds (trim: true)', st.rembg, 'trim');
    addSlider('Decontam.', st.rembg, 'decontamination', 0, 1, 0.05);
    addCheck('Composite over custom backgroundColor', st.rembg, 'useBgColor');
    const col = document.createElement('input'); col.type = 'color'; col.value = st.rembg.bgHex;
    col.oninput = () => { st.rembg.bgHex = col.value; syncJsonBox(); };
    m.append(col);
  } else if (ep === 'generate-manifest') {
    addInputUrlField();
    const box = document.createElement('div'); box.className = 'notice-box';
    box.innerHTML = 'Returns a structured JSON manifest describing document dimensions, color mode, bit depth, and every layer’s <code>id</code>, <code>name</code>, <code>type</code>, <code>bounds</code>, <code>opacity</code>, and <code>blendMode</code>.';
    m.append(box);
  } else if (ep === 'create-artboard') {
    addInputUrlField();
    const sel = document.createElement('select');
    sel.innerHTML = `<option value="social-pack">Social Campaign Pack (Square + Story + Hero)</option><option value="responsive-ui">Responsive UI Kit (Desktop 1440 + Mobile 390)</option>`;
    sel.value = st.artboard.preset;
    sel.onchange = () => { st.artboard.preset = sel.value; syncJsonBox(); };
    m.append(sel);
  }
  syncJsonBox();
}

// ---------- Wire & Job Queue Renderers ----------
function logWire(method, path, reqBody, resObj, statusCode) {
  st.wire.unshift({ time: new Date().toLocaleTimeString(), method, path, statusCode, req: reqBody, res: resObj });
  if (st.wire.length > 60) st.wire.pop();
  st.selectedWire = 0;
  renderWire();
}
function renderWire() {
  $('wireCount').textContent = st.wire.length;
  const list = $('wireList'); list.replaceChildren();
  st.wire.forEach((w, idx) => {
    const d = document.createElement('div');
    d.className = 'wire-item' + (idx === st.selectedWire ? ' active' : '');
    d.innerHTML = `<span class="method-tag ${w.method}">${w.method}</span><span class="wire-label-trunc">${w.path}</span><span class="dim-text">${w.statusCode}</span>`;
    d.onclick = () => { st.selectedWire = idx; renderWire(); };
    list.append(d);
  });
  const cur = st.wire[st.selectedWire]; if (!cur) return;
  $('wireReq').innerHTML = `<div class="wire-pane-title">${cur.method} ${cur.path}</div>` + (cur.req ? JSON.stringify(cur.req, null, 2) : '(GET status poll)');
  $('wireRes').innerHTML = `<div class="wire-pane-title">HTTP ${cur.statusCode} · ${cur.time}</div>` + JSON.stringify(cur.res, null, 2);
}
function renderJobs() {
  $('jobCount').textContent = st.jobs.length;
  const list = $('jobList'); list.replaceChildren();
  st.jobs.forEach(j => {
    const card = document.createElement('div');
    card.className = 'job-card';
    card.innerHTML = `
      <div class="job-card-head">
        <strong>/v2/${j.endpoint}</strong>
        <span class="job-state ${j.status}">${j.status}</span>
      </div>
      <div class="mono-xs-muted">jobId: ${j.jobId}</div>
      <div class="text-xs-dim">Polls: ${j.polls} · ${j.elapsedMs}ms · ${j.backend}</div>
    `;
    list.append(card);
  });
}

// ---------- Simulator Canvas Execution (Visualizes each Adobe v2 Job!) ----------
function runSimulatedRender(ep, payload) {
  const w = 720, h = 480;
  const ctx = afterCanvas.getContext('2d');
  ctx.clearRect(0, 0, w, h);

  if (ep === 'create-composite') {
    const c = st.composite;
    const g = ctx.createLinearGradient(0, 0, w, h);
    g.addColorStop(0, '#0d1526'); g.addColorStop(0.6, c.accentColor); g.addColorStop(1, '#101828');
    ctx.fillStyle = g; ctx.fillRect(0, 0, w, h);
    ctx.fillStyle = 'rgba(255,255,255,0.08)';
    ctx.beginPath(); ctx.arc(560, 120, 160, 0, Math.PI * 2); ctx.fill();
    ctx.fillStyle = 'rgba(0,0,0,0.35)';
    ctx.beginPath(); ctx.roundRect(44, 150, 632, 180, 18); ctx.fill();
    ctx.fillStyle = c.textColor;
    ctx.font = '800 50px -apple-system, sans-serif'; ctx.fillText(c.headline, 76, 232);
    ctx.fillStyle = 'rgba(255,255,255,0.78)';
    ctx.font = '600 16px -apple-system, sans-serif'; ctx.fillText(c.subline, 78, 268);
    ctx.font = '500 12px ui-monospace, monospace'; ctx.fillStyle = '#9fd0ff';
    ctx.fillText(`${c.width}×${c.height} · ${c.mode.toUpperCase()} ${c.depth}-bit · ${c.outputType} · Exposure ${c.exposure} EV`, 78, 304);
    return { manifest: null };
  }

  if (ep === 'create-artboard') {
    ctx.fillStyle = '#191b20'; ctx.fillRect(0, 0, w, h);
    const boards = (payload.options && payload.options.artboards) || [];
    const pad = 24;
    const bw = Math.floor((w - pad * (boards.length + 1)) / Math.max(1, boards.length));
    boards.forEach((b, i) => {
      const x = pad + i * (bw + pad), bh = Math.min(340, Math.round(bw * (b.bounds.height / b.bounds.width)));
      const y = Math.round((h - bh) / 2);
      ctx.fillStyle = '#ffffff'; ctx.fillRect(x, y, bw, bh);
      const ag = ctx.createLinearGradient(x, y, x + bw, y + bh);
      ag.addColorStop(0, i % 2 === 0 ? '#1b4785' : '#2e225c'); ag.addColorStop(1, '#2680eb');
      ctx.fillStyle = ag; ctx.fillRect(x + 8, y + 8, bw - 16, bh - 16);
      ctx.fillStyle = '#fff'; ctx.font = '700 14px -apple-system, sans-serif'; ctx.fillText(b.name, x + 16, y + 36);
      ctx.font = '500 11px ui-monospace, monospace'; ctx.fillStyle = 'rgba(255,255,255,0.75)';
      ctx.fillText(`${b.bounds.width}×${b.bounds.height}`, x + 16, y + 56);
      ctx.fillStyle = '#9aa0ad'; ctx.fillText(b.name, x, y - 8);
    });
    return { manifest: null };
  }

  // Start from input photograph for edit / execute-actions / remove-background / generate-manifest
  ctx.drawImage(beforeCanvas, 0, 0, w, h);

  if (ep === 'generate-manifest') {
    // Draw bounding-box layer annotations over canvas
    const boxes = [
      { name: 'Background Studio', x: 10, y: 10, bw: 700, bh: 460, color: '#67c4ff' },
      { name: 'Camera Body (Smart Object)', x: 215, y: 130, bw: 290, bh: 230, color: '#46c880' },
      { name: 'Optical Lens Group', x: 286, y: 188, bw: 148, bh: 148, color: '#f0b24a' }
    ];
    boxes.forEach(bx => {
      ctx.strokeStyle = bx.color; ctx.lineWidth = 2; ctx.setLineDash([6, 4]);
      ctx.strokeRect(bx.x, bx.y, bx.bw, bx.bh); ctx.setLineDash([]);
      ctx.fillStyle = bx.color; ctx.fillRect(bx.x, bx.y, Math.min(200, bx.name.length * 7.5 + 14), 20);
      ctx.fillStyle = '#111'; ctx.font = '700 11px ui-monospace, monospace'; ctx.fillText(bx.name, bx.x + 6, bx.y + 14);
    });
    return {
      manifest: {
        document: { name: 'studio-portrait.psd', width: 720, height: 480, bitDepth: 8, colorMode: 'rgb' },
        layers: boxes.map((bx, i) => ({ id: i + 1, name: bx.name, type: i === 2 ? 'layerSection' : 'layer', visible: true, opacity: 100, blendMode: 'normal', bounds: { left: bx.x, top: bx.y, width: bx.bw, height: bx.bh } }))
      }
    };
  }

  if (ep === 'remove-background') {
    const rb = st.rembg;
    const img = ctx.getImageData(0, 0, w, h), d = img.data;
    const bgR = parseInt(rb.bgHex.slice(1,3), 16), bgG = parseInt(rb.bgHex.slice(3,5), 16), bgB = parseInt(rb.bgHex.slice(5,7), 16);
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
      // Mask foreground camera subject region cleanly
      const inBody = x >= 215 && x <= 505 && y >= 165 && y <= 360;
      const inTop = x >= 290 && x <= 430 && y >= 130 && y <= 172;
      const distLens = Math.hypot(x - 360, y - 262);
      const isFg = inBody || inTop || distLens <= 75;
      const k = (y * w + x) * 4;
      if (rb.mode === 'mask') {
        const v = isFg ? 255 : 0;
        d[k] = d[k + 1] = d[k + 2] = v; d[k + 3] = 255;
      } else if (!isFg) {
        if (rb.useBgColor) { d[k] = bgR; d[k + 1] = bgG; d[k + 2] = bgB; d[k + 3] = 255; }
        else { d[k + 3] = 0; }
      }
    }
    ctx.putImageData(img, 0, 0);
    return { manifest: null };
  }

  if (ep === 'edit') {
    const e = st.edit;
    const gain = Math.pow(2, e.exposure);
    const cSlope = 1 + e.contrast / 130;
    const satFac = 1 + (e.saturation + e.vibrance * 0.65) / 100;
    const img = ctx.getImageData(0, 0, w, h), d = img.data;
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
      const k = (y * w + x) * 4;
      let r = d[k] * gain, g = d[k + 1] * gain, b = d[k + 2] * gain;
      r = (r - 128) * cSlope + 128; g = (g - 128) * cSlope + 128; b = (b - 128) * cSlope + 128;
      const lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
      // Highlights/shadows lift
      const sh = lum < 128 ? e.shadows * 0.45 * (1 - lum / 128) : e.highlights * 0.45 * ((lum - 128) / 127);
      r += sh; g += sh; b += sh;
      const l2 = 0.2126 * r + 0.7152 * g + 0.0722 * b;
      r = l2 + (r - l2) * satFac; g = l2 + (g - l2) * satFac; b = l2 + (b - l2) * satFac;
      if (e.vignette !== 0) {
        const dist = Math.hypot((x - w / 2) / (w * 0.55), (y - h / 2) / (h * 0.55));
        const vf = 1 + (e.vignette / 100) * Math.max(0, dist - 0.35) * 0.85;
        r *= vf; g *= vf; b *= vf;
      }
      d[k] = Math.max(0, Math.min(255, r));
      d[k + 1] = Math.max(0, Math.min(255, g));
      d[k + 2] = Math.max(0, Math.min(255, b));
    }
    ctx.putImageData(img, 0, 0);
    return { manifest: null };
  }

  if (ep === 'execute-actions') {
    const a = st.actions;
    if (a.gaussianBlur) {
      const tmp = document.createElement('canvas'); tmp.width = w; tmp.height = h;
      const tctx = tmp.getContext('2d'); tctx.filter = `blur(${a.blurRadius}px)`; tctx.drawImage(afterCanvas, 0, 0);
      ctx.clearRect(0, 0, w, h); ctx.drawImage(tmp, 0, 0);
    }
    if (a.mosaic) {
      const cell = Math.max(4, Number(a.mosaicCell));
      const sm = document.createElement('canvas'); sm.width = Math.max(1, Math.floor(w / cell)); sm.height = Math.max(1, Math.floor(h / cell));
      sm.getContext('2d').drawImage(afterCanvas, 0, 0, sm.width, sm.height);
      ctx.imageSmoothingEnabled = false; ctx.drawImage(sm, 0, 0, w, h); ctx.imageSmoothingEnabled = true;
    }
    const img = ctx.getImageData(0, 0, w, h), d = img.data;
    const satFac = a.vibrance ? 1 + (a.satVal + a.vibVal * 0.7) / 100 : 1;
    for (let i = 0; i < d.length; i += 4) {
      let r = d[i], g = d[i + 1], b = d[i + 2];
      if (a.vibrance) {
        const lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
        r = lum + (r - lum) * satFac; g = lum + (g - lum) * satFac; b = lum + (b - lum) * satFac;
      }
      if (a.blackAndWhite) {
        const bw = 0.4 * r + 0.4 * g + 0.2 * b;
        r = g = b = bw;
      }
      if (a.addNoise) {
        const n = (Math.random() - 0.5) * a.noiseAmount * 3.5;
        r += n; g += n; b += n;
      }
      if (a.invert) { r = 255 - r; g = 255 - g; b = 255 - b; }
      d[i] = Math.max(0, Math.min(255, r));
      d[i + 1] = Math.max(0, Math.min(255, g));
      d[i + 2] = Math.max(0, Math.min(255, b));
    }
    ctx.putImageData(img, 0, 0);
    return { manifest: null };
  }
  return { manifest: null };
}

// ---------- Submit Job (Simulator OR Live Photato Local v2 OR Live Adobe Cloud!) ----------
async function submitJob(customJson = null) {
  const ep = st.endpoint;
  const route = `/v2/${ep}`;
  let payload;
  try {
    payload = customJson ? JSON.parse(customJson) : buildPayload(ep);
  } catch (e) {
    setStatus('Invalid JSON: ' + e.message, 'err'); return;
  }

  const t0 = performance.now();

  if (st.backend === 'sim') {
    const jobId = uid();
    const statusUrl = `http://127.0.0.1:49152/v2/status/${jobId}`;
    const job = { jobId, endpoint: ep, status: 'running', polls: 0, elapsedMs: 0, backend: 'Simulator' };
    st.jobs.unshift(job); renderJobs();

    // Step 1: HTTP 202 Accepted
    logWire('POST', route, payload, { jobId, statusUrl }, 202);
    setStatus(`HTTP 202 Accepted · jobId=${jobId.slice(0,8)}… polling /v2/status…`, 'sim');

    // Step 2: Poll #1 -> running
    await new Promise(r => setTimeout(r, 260));
    job.polls = 1;
    logWire('GET', `/v2/status/${jobId}`, null, { jobId, status: 'running' }, 200);

    // Step 3: Poll #2 -> succeeded + render visual output!
    await new Promise(r => setTimeout(r, 340));
    const simRes = runSimulatedRender(ep, payload);
    renderSplitPreview();
    job.polls = 2;
    job.status = 'succeeded';
    job.elapsedMs = Math.round(performance.now() - t0);
    renderJobs();

    const assetId = uid();
    const resultEnvelope = {
      jobId,
      status: 'succeeded',
      result: {
        outputs: [{
          mediaType: (payload.outputs && payload.outputs[0] && payload.outputs[0].mediaType) || 'image/png',
          destination: { url: `http://127.0.0.1:49152/v2/assets/${assetId}` },
          ...(simRes.manifest ? { manifest: simRes.manifest } : {})
        }]
      }
    };
    logWire('GET', `/v2/status/${jobId}`, null, resultEnvelope, 200);
    setStatus(`Job succeeded in ${job.elapsedMs}ms (2 polls) — drag Split slider to compare Before/After!`, 'ok');
    return;
  }

  // Live Backend (Photato Local v2 Adapter OR Adobe Firefly Services Cloud!)
  const base = $('apiBase').value.trim().replace(/\/$/, '');
  const token = $('bearerToken').value.trim();
  const apiKey = $('apiKey').value.trim();
  if (!token) { setStatus('Enter a Bearer Token first.', 'err'); return; }

  const useProxy = location.protocol.startsWith('http') && location.hostname === '127.0.0.1' && !base.startsWith(location.origin);
  const proxyPrefix = st.backend === 'adobe-cloud' ? '/proxy/adobe' : '/proxy/photato';
  const mkUrl = p => useProxy ? proxyPrefix + p : base + p;
  const mkHeaders = (hasJson) => {
    const h = { 'Authorization': 'Bearer ' + token };
    if (hasJson) h['Content-Type'] = 'application/json';
    if (st.backend === 'photato-v2' && $('engineMode') && $('engineMode').value) {
      h['X-Photato-Engine-Mode'] = $('engineMode').value;
    }
    if (st.backend === 'adobe-cloud' && apiKey) h['x-api-key'] = apiKey;
    if (useProxy) h['X-Proxy-Target'] = base;
    return h;
  };

  try {
    setStatus(`Submitting POST ${route}…`);
    const subResp = await fetch(mkUrl(route), { method: 'POST', headers: mkHeaders(true), body: JSON.stringify(payload) });
    const subJson = await subResp.json();
    logWire('POST', route, payload, subJson, subResp.status);
    if (!subResp.ok) throw new Error(subJson.message || subJson.error || `HTTP ${subResp.status}`);

    const jobId = subJson.jobId;
    const statusPath = `/v2/status/${jobId}`;
    const job = { jobId, endpoint: ep, status: 'running', polls: 0, elapsedMs: 0, backend: st.backend };
    st.jobs.unshift(job); renderJobs();

    // Poll GET /v2/status/{jobId} until succeeded or failed
    for (let attempt = 1; attempt <= 40; attempt++) {
      await new Promise(r => setTimeout(r, 450));
      const stResp = await fetch(mkUrl(statusPath), { headers: mkHeaders(false), cache: 'no-store' });
      const stJson = await stResp.json();
      job.polls = attempt;
      job.elapsedMs = Math.round(performance.now() - t0);
      job.status = stJson.status || 'running';
      renderJobs();
      logWire('GET', statusPath, null, stJson, stResp.status);

      if (stJson.status === 'succeeded') {
        const firstOut = stJson.result && stJson.result.outputs && stJson.result.outputs[0];
        const outUrl = firstOut && ((firstOut.destination && firstOut.destination.url) || firstOut.url);
        const mediaType = firstOut && firstOut.mediaType;
        if (outUrl && mediaType !== 'application/json' && !outUrl.endsWith('.json')) {
          const rel = outUrl.startsWith(base) ? outUrl.slice(base.length) : null;
          const imgResp = await fetch(rel ? mkUrl(rel) : outUrl, { headers: rel ? mkHeaders(false) : {} });
          if (imgResp.ok) {
            const blob = await imgResp.blob();
            const img = new Image();
            const objUrl = URL.createObjectURL(blob);
            await new Promise((res, rej) => { img.onload = res; img.onerror = rej; img.src = objUrl; });
            afterCanvas.getContext('2d').clearRect(0, 0, 720, 480);
            afterCanvas.getContext('2d').drawImage(img, 0, 0, 720, 480);
            renderSplitPreview();
            URL.revokeObjectURL(objUrl);
          }
        }
        setStatus(`Live ${st.backend} job succeeded in ${job.elapsedMs}ms!`, 'ok');
        return;
      }
      if (stJson.status === 'failed') {
        const details = stJson.errorDetails;
        const msg = Array.isArray(details) ? (details[0] && details[0].message) : (details && details.message);
        throw new Error(msg || 'Job failed');
      }
    }
    throw new Error('Polling timed out.');
  } catch (e) {
    setStatus(`Job error: ${e.message}`, 'err');
  }
}

// ---------- Event Wiring ----------
document.querySelectorAll('.endpoint-card').forEach(btn => {
  btn.onclick = () => {
    st.endpoint = btn.dataset.ep;
    document.querySelectorAll('.endpoint-card').forEach(b => b.classList.toggle('active', b === btn));
    renderBuilder();
  };
});

document.querySelectorAll('.panel-tab').forEach(tab => {
  tab.onclick = () => {
    document.querySelectorAll('.panel-tab').forEach(t => t.classList.toggle('active', t === tab));
    ['builder', 'json', 'jobs'].forEach(id => $('tab-' + id).hidden = tab.dataset.tab !== id);
  };
});

$('backendTarget').onchange = () => {
  st.backend = $('backendTarget').value;
  const pill = $('targetPill');
  if (st.backend === 'sim') {
    pill.textContent = 'Job Simulator'; pill.className = 'pill sim';
    $('apiKeyWrap').classList.add('hidden-field');
  } else if (st.backend === 'photato-v2') {
    pill.textContent = 'Photato Local v2'; pill.className = 'pill live';
    $('apiBase').value = (location.protocol.startsWith('http') && location.hostname === '127.0.0.1' && location.port && location.port !== '8787') ? location.origin : 'http://127.0.0.1:49152';
    $('apiKeyWrap').classList.add('hidden-field');
  } else {
    pill.textContent = 'Adobe Cloud v2'; pill.className = 'pill live';
    $('apiBase').value = 'https://image.adobe.io/pie/psdService';
    $('apiKeyWrap').classList.remove('hidden-field');
  }
};

$('splitSlider').oninput = () => {
  st.split = Number($('splitSlider').value);
  $('splitVal').textContent = st.split === 100 ? 'After 100%' : st.split === 0 ? 'Before 100%' : `Split ${st.split}%`;
  renderSplitPreview();
};

$('btnSubmitJob').onclick = () => submitJob();
$('btnSubmitJson').onclick = () => submitJob($('jsonBox').value);
$('btnFormatJson').onclick = () => {
  try { $('jsonBox').value = JSON.stringify(JSON.parse($('jsonBox').value), null, 2); }
  catch (e) { setStatus('Invalid JSON: ' + e.message, 'err'); }
};
$('btnResetPreview').onclick = () => {
  afterCanvas.getContext('2d').clearRect(0, 0, 720, 480);
  afterCanvas.getContext('2d').drawImage(beforeCanvas, 0, 0);
  renderSplitPreview();
};

$('btnLoadInput').onclick = () => $('inputFile').click();
$('inputFile').onchange = e => {
  const file = e.target.files[0]; if (!file) return;
  const img = new Image();
  img.onload = () => {
    const ctx = beforeCanvas.getContext('2d');
    ctx.clearRect(0, 0, 720, 480);
    const sc = Math.min(720 / img.width, 480 / img.height);
    const dw = img.width * sc, dh = img.height * sc;
    ctx.drawImage(img, (720 - dw) / 2, (480 - dh) / 2, dw, dh);
    afterCanvas.getContext('2d').clearRect(0, 0, 720, 480);
    afterCanvas.getContext('2d').drawImage(beforeCanvas, 0, 0);
    renderSplitPreview();
    setStatus(`Loaded input image "${file.name}" for Adobe v2 jobs.`, 'ok');
  };
  img.src = URL.createObjectURL(file);
};

$('btnDownloadOut').onclick = () => {
  const a = document.createElement('a');
  a.download = `adobe-v2-${st.endpoint}.png`;
  a.href = afterCanvas.toDataURL('image/png');
  a.click();
};

$('wireToggle').onclick = e => {
  if (e.target.tagName === 'BUTTON') return;
  $('wireDrawer').classList.toggle('collapsed');
  $('wireChevron').textContent = $('wireDrawer').classList.contains('collapsed') ? '▸' : '▾';
};
$('btnClearWire').onclick = () => { st.wire = []; st.selectedWire = -1; renderWire(); };
$('btnCopyCurl').onclick = () => {
  const w = st.wire[st.selectedWire]; if (!w) return;
  const base = $('apiBase').value.trim().replace(/\/$/, '');
  const keyLine = st.backend === 'adobe-cloud' ? ` \\\n  -H "x-api-key: $ADOBE_CLIENT_ID"` : ` \\\n  -H "X-Photato-Engine-Mode: ${($('engineMode') && $('engineMode').value) || 'photoshop2026Calibrated'}"`;
  const curl = `curl -X ${w.method} "${base}${w.path}" \\\n  -H "Authorization: Bearer $API_TOKEN"${keyLine}${w.req ? ` \\\n  -H "Content-Type: application/json" \\\n  -d '${JSON.stringify(w.req)}'` : ''}`;
  navigator.clipboard?.writeText(curl);
  setStatus('Copied curl command to clipboard!', 'ok');
};

// Boot!
if (location.protocol.startsWith('http') && location.hostname === '127.0.0.1' && location.port && location.port !== '8787') {
  $('apiBase').value = location.origin;
}
drawStarterInput();
renderBuilder();

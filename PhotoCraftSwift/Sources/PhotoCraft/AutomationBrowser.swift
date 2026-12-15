import Foundation

/// Same-origin web studio clients served directly by Photato's local HTTP server.
/// All live image operations execute in the native Swift application.
/// Strict CSP compliant: external same-origin scripts and stylesheets only (no inline script/style).
enum AutomationBrowser {
  static func asset(_ path: String) -> AutomationResponse? {
    let asset: (String, String)
    switch path {
    case "/", "/index.html":
      asset = ("text/html; charset=utf-8", indexHTML)
    case "/photato-api-studio.html", "/photato":
      asset = ("text/html; charset=utf-8", photatoStudioHTML)
    case "/photato-studio.js":
      asset = ("text/javascript; charset=utf-8", photatoStudioJS)
    case "/adobe-api-studio.html", "/adobe":
      asset = ("text/html; charset=utf-8", adobeStudioHTML)
    case "/adobe-studio.js":
      asset = ("text/javascript; charset=utf-8", adobeStudioJS)
    case "/studio.css":
      asset = ("text/css; charset=utf-8", studioCSS)
    case "/legacy":
      asset = ("text/html; charset=utf-8", legacyHTML)
    case "/client.js":
      asset = ("text/javascript; charset=utf-8", legacyJS)
    case "/style.css":
      asset = ("text/css; charset=utf-8", legacyCSS)
    default:
      return nil
    }
    return .init(status: 200, contentType: asset.0, body: Data(asset.1.utf8))
  }

  static let indexHTML = ####"""
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <title>Photato vs Adobe Photoshop API v2 · Web Studio Demo</title>
  <link rel="stylesheet" href="studio.css">
</head>
<body>
  <header class="topbar">
    <div class="brand">
      <div class="badge-icon">P</div>
      <div class="brand-title">
        Photoshop-on-the-Web API Showcase
        <span class="pill">Build 1085</span>
      </div>
    </div>
    <nav class="nav-switch">
      <a class="nav-link active" href="index.html">Compare APIs</a>
      <a class="nav-link" href="photato-api-studio.html">Photato /v1 Studio</a>
      <a class="nav-link" href="adobe-api-studio.html">Adobe v2 Studio</a>
    </nav>
  </header>

  <main class="hub-wrap">
    <section class="hero">
      <h1>Can you re-create Photoshop on the web using either API?</h1>
      <p>
        <strong>Short answer:</strong> With <strong>Photato’s native <code>/v1</code> API</strong>, <em>yes</em> — it is a
        <strong>stateful, live, revision-tracked document editor API</strong> with 353 commands (interactive brush strokes,
        selections, layers, styles, adjustments, filters, matting, undo/redo, and real-time PNG compositing synced with the desktop app).
        With <strong>Adobe’s published Photoshop API v2</strong>, <em>not for live interactive brushing</em> — it is a
        <strong>stateless, asynchronous batch-job REST API</strong> (<code>202 Accepted</code> &rarr; poll <code>/v2/status/{jobId}</code> &rarr; download output asset)
        designed for headless compositing, Lightroom/Camera Raw edits, ActionJSON pipelines, and background removal.
        Photato implements <strong>both</strong> over one native Swift engine — try both web studios below right now!
      </p>
    </section>

    <section class="card-grid">
      <article class="studio-card photato">
        <h2>
          <span class="badge-icon">P</span>
          Photato Native <code>/v1</code> Web Studio
        </h2>
        <p>
          A genuine interactive Photoshop-style web editor powered by Photato’s stateful <code>/v1/documents/{id}/commands</code>
          endpoint. Paint directly on the canvas, draw marching-ants selections, edit layers &amp; blend modes, apply calibrated
          adjustments &amp; filters, and undo/redo — with live HTTP wire inspection and instant sandbox fallback.
        </p>
        <ul>
          <li><strong>Interactive Canvas Tools:</strong> Brush (<code>paint.stroke</code>), Eraser, Rect/Ellipse Marquee (<code>selection.rectangle</code> / <code>selection.shape</code>), Fill (<code>pixels.fill</code>), Move (<code>layer.move</code>), Type (<code>text.create</code>), Eyedropper</li>
          <li><strong>Live Layer Stack:</strong> Visibility, opacity, blend modes (<code>layer.blendMode</code>), new/duplicate/delete/rename/flatten, Remove Background (<code>layer.removeBackground</code>), Drop Shadow (<code>layer.style</code>)</li>
          <li><strong>Calibrated Tone &amp; Filters:</strong> 78 Photoshop 27.2.0 calibrated surfaces (410/415 = 98.8% deterministic oracle parity), <code>X-Photato-Engine-Mode</code> switching, Brightness/Contrast, Exposure, Vibrance, Gaussian Blur, Unsharp Mask, Add Noise, Matting (<code>layer.matting</code>), Edit &gt; Fade (<code>edit.fade</code>)</li>
          <li><strong>Shared Desktop Sync:</strong> Every edit shares one native Undo/Redo history with Photato on macOS</li>
        </ul>
        <div class="card-cta">
          <a class="cta-btn photato" href="photato-api-studio.html">Open Photato /v1 Studio &rarr;</a>
        </div>
      </article>

      <article class="studio-card adobe">
        <h2>
          <span class="badge-icon badge-icon-adobe">Ps</span>
          Adobe Photoshop API v2 Web Studio
        </h2>
        <p>
          An interactive Photoshop-on-the-Web job workbench implementing the published <strong>Adobe Firefly Services Photoshop API v2</strong>
          contract. Target <strong>Photato’s local v2 adapter</strong> (free, on your Mac), <strong>Adobe Firefly Services Cloud</strong>
          (<code>image.adobe.io</code>), or the <strong>built-in async job simulator</strong>.
        </p>
        <ul>
          <li><strong>All 6 Published v2 Job Routes:</strong> <code>/v2/create-composite</code>, <code>/v2/execute-actions</code>, <code>/v2/edit</code>, <code>/v2/remove-background</code>, <code>/v2/generate-manifest</code>, <code>/v2/create-artboard</code></li>
          <li><strong>Real Async Job Lifecycle:</strong> Visualizes <code>HTTP 202 {jobId, statusUrl}</code> &rarr; polling <code>GET /v2/status/{jobId}</code> (<code>not_started</code> &rarr; <code>running</code> &rarr; <code>succeeded</code>) &rarr; rendered output preview</li>
          <li><strong>Visual Builders + Editable JSON:</strong> Build multi-layer composites, Photoshop <code>actionJSON</code> filter chains, and Lightroom tone sliders without hand-writing JSON (or edit raw JSON directly!)</li>
          <li><strong>Side-by-Side Wire Inspector:</strong> Inspect exact headers (<code>Authorization</code> + <code>x-api-key</code>), request JSON, status polls, and <code>curl</code> commands</li>
        </ul>
        <div class="card-cta">
          <a class="cta-btn adobe" href="adobe-api-studio.html">Open Adobe v2 Studio &rarr;</a>
        </div>
      </article>
    </section>

    <h2 class="matrix-heading">Architectural Parity Matrix: Re-creating Photoshop in a Browser</h2>
    <table class="matrix-table">
      <thead>
        <tr>
          <th class="col-w-22">Capability</th>
          <th class="col-w-39">Photato Native <code>/v1</code> API</th>
          <th class="col-w-39">Adobe Photoshop API v2 (<code>/v2/*</code>)</th>
        </tr>
      </thead>
      <tbody>
        <tr>
          <td><strong>Architecture</strong></td>
          <td><span class="tag-yes">Stateful live session</span> — revision-tracked shared documents + instant <code>preview.png</code></td>
          <td><span class="tag-partial">Stateless async batch jobs</span> — upload URL &rarr; <code>202</code> &rarr; poll <code>/v2/status/{jobId}</code> &rarr; download URL</td>
        </tr>
        <tr>
          <td><strong>Freehand Painting &amp; Pointer Tools</strong></td>
          <td><span class="tag-yes">Full native support</span> — <code>paint.stroke</code> (up to 4,096 pressure/tilt samples), Eraser, Magnetic Lasso, Gradient, Clone/Healing</td>
          <td><span class="tag-no">Not supported</span> — no interactive pointer/brush endpoints in published v2 contract</td>
        </tr>
        <tr>
          <td><strong>Selections &amp; Marching Ants</strong></td>
          <td><span class="tag-yes">Full support</span> — Rect, Ellipse, Polygon, Magic Wand, Color Range, Focus Area, Select Subject, Select Sky, Feather, Inverse</td>
          <td><span class="tag-no">Not interactive</span> — only headless subject cutout via <code>/v2/remove-background</code></td>
        </tr>
        <tr>
          <td><strong>Multi-Layer Compositing &amp; Styles</strong></td>
          <td><span class="tag-yes">Live layer CRUD</span> — instant rename, reorder, opacity, 27 blend modes, masks, Drop Shadow, Knockout, Blend If, Warp</td>
          <td><span class="tag-yes">Declarative batch</span> — <code>POST /v2/create-composite</code> edits/adds layers, text, Smart Objects, exposure &amp; renders PSD/PNG/JPEG</td>
        </tr>
        <tr>
          <td><strong>Adjustments &amp; Filters</strong></td>
          <td><span class="tag-yes">353 live commands</span> — Tone, Curves, Levels, B/C, Camera Raw, Liquify, Blur Gallery, Matting, Edit &gt; Fade, <code>X-Photato-Engine-Mode</code></td>
          <td><span class="tag-partial">Two job paths</span> — <code>/v2/edit</code> (Lightroom tone/color/detail) + <code>/v2/execute-actions</code> (<code>actionJSON</code> filters &amp; adjustments)</td>
        </tr>
        <tr>
          <td><strong>Undo / Redo &amp; Desktop Sync</strong></td>
          <td><span class="tag-yes">Shared Undo stack</span> — <code>history.undo</code> / <code>history.redo</code> synced live with macOS Photato windows</td>
          <td><span class="tag-no">No history stack</span> — client must track prior output asset URLs manually</td>
        </tr>
        <tr>
          <td><strong>Color Modes &amp; Bit Depth</strong></td>
          <td><span class="tag-yes">All 8 modes (8/16/32-bit HDR)</span> — RGB, CMYK, Lab, Grayscale, Duotone, Multichannel, Indexed, Bitmap</td>
          <td><span class="tag-yes">4 component modes</span> — RGB/Grayscale (8/16/32-bit), CMYK/Lab (8/16-bit) via <code>ImageParameters</code></td>
        </tr>
      </tbody>
    </table>

    <div class="code-strip">
      <strong>Tip — Connecting to a live Photato app (zero CORS issues):</strong><br>
      Run <code>python3 web-studio/serve.py</code> and open <code>http://127.0.0.1:8787/</code> — or open either HTML file directly in Sandbox Mode with zero setup!
    </div>
  </main>
</body>
</html>
"""####

  static let photatoStudioHTML = ####"""
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <title>Photato /v1 API · Interactive Web Studio</title>
  <link rel="stylesheet" href="studio.css">
</head>
<body>
  <header class="topbar">
    <div class="brand">
      <div class="badge-icon">P</div>
      <div class="brand-title">
        Photato Web Studio
        <span class="pill">Native /v1 Stateful API</span>
        <span id="modePill" class="pill sim">Sandbox Mode</span>
      </div>
    </div>
    <nav class="nav-switch">
      <a class="nav-link" href="index.html">Compare APIs</a>
      <a class="nav-link active" href="photato-api-studio.html">Photato /v1 Studio</a>
      <a class="nav-link" href="adobe-api-studio.html">Adobe v2 Studio</a>
    </nav>
  </header>

  <section class="connbar">
    <label>Photato URL <input id="baseUrl" value="http://127.0.0.1:49152" size="22"></label>
    <label>Bearer Token <input id="token" type="password" placeholder="From Photato API window" size="22" autocomplete="off"></label>
    <button id="btnConnect" class="primary">Connect Live</button>
    <button id="btnSandbox">Sandbox Mode</button>
    <label>Engine
      <select id="engineMode" title="X-Photato-Engine-Mode header">
        <option value="photoshop2026Calibrated">PS 27.2.0 Calibrated</option>
        <option value="legacyCompatible">Legacy Compatible</option>
      </select>
    </label>
    <label>Doc
      <select id="docSelect" class="doc-select">
        <option value="sandbox-doc">Sunset_Poster.photato (720×480)</option>
      </select>
    </label>
    <button id="btnRefresh" title="Refresh composite from server">↻ Refresh</button>
    <button id="btnImportImg" title="Load a local image as a new layer">Import Image…</button>
    <input id="fileInput" type="file" accept="image/*" hidden>
    <button id="btnExport">Export PNG</button>
    <span class="status-dot" id="statusDot"></span>
    <span class="status-text" id="statusText">Sandbox active — paint, select, edit layers &amp; watch real Photato /v1 JSON commands below.</span>
  </section>

  <section class="optionsbar">
    <div class="opt-group">
      <strong id="activeToolLabel" class="tool-accent">Brush</strong>
    </div>
    <div class="opt-sep"></div>
    <div class="opt-group">Color <input id="fgColor" type="color" value="#ff7a3d"></div>
    <div class="opt-group">Size <input id="brushSize" type="range" min="2" max="110" value="24"><span id="brushSizeVal">24px</span></div>
    <div class="opt-group">Hardness <input id="brushHard" type="range" min="0" max="100" value="70"><span id="brushHardVal">70%</span></div>
    <div class="opt-group">Flow <input id="brushFlow" type="range" min="5" max="100" value="90"><span id="brushFlowVal">90%</span></div>
    <div class="opt-sep"></div>
    <button id="btnClearSel" disabled>Deselect</button>
    <button id="btnInvSel" disabled>Invert Sel</button>
    <div class="opt-sep"></div>
    <button id="btnUndo" disabled>↶ Undo</button>
    <button id="btnRedo" disabled>↷ Redo</button>
  </section>

  <main class="studio-shell">
    <!-- Left Vertical Photoshop-style Toolbar -->
    <aside class="toolbar" id="toolbar">
      <button class="tool-btn" data-tool="move" title="Move Layer (V) → layer.move">✥<span class="kbd">V</span></button>
      <button class="tool-btn" data-tool="rect" title="Rectangular Marquee (M) → selection.rectangle">▭<span class="kbd">M</span></button>
      <button class="tool-btn" data-tool="ellipse" title="Elliptical Marquee (E) → selection.shape">◯<span class="kbd">E</span></button>
      <div class="toolbar-sep"></div>
      <button class="tool-btn active" data-tool="brush" title="Brush Tool (B) → paint.stroke">✎<span class="kbd">B</span></button>
      <button class="tool-btn" data-tool="eraser" title="Eraser Tool (X) → paint.stroke (eraserMode)">⌫<span class="kbd">X</span></button>
      <button class="tool-btn" data-tool="fill" title="Fill / Paint Bucket (G) → pixels.fill">▧<span class="kbd">G</span></button>
      <div class="toolbar-sep"></div>
      <button class="tool-btn" data-tool="text" title="Type Tool (T) → text.create">T<span class="kbd">T</span></button>
      <button class="tool-btn" data-tool="eyedropper" title="Eyedropper (I) → color.sample">◉<span class="kbd">I</span></button>
    </aside>

    <!-- Center Canvas & Collapsible Live API Wire Inspector -->
    <section class="stage-col">
      <div class="stage-header">
        <span id="docInfo">Sunset_Poster.photato · 720 × 480 · RGB 8-bit · rev 1</span>
        <span id="cursorInfo">X: 0, Y: 0 · Selection: None</span>
      </div>

      <div class="canvas-viewport">
        <div class="canvas-frame" id="canvasFrame">
          <canvas id="stageCanvas" width="720" height="480"></canvas>
          <canvas id="overlayCanvas" class="overlay-canvas" width="720" height="480"></canvas>
        </div>
      </div>

      <section class="wire-drawer" id="wireDrawer">
        <div class="wire-head" id="wireToggle">
          <span>Photato <code>/v1</code> Live API Wire Inspector (<span id="wireCount">0</span> calls)</span>
          <div class="wire-actions">
            <button id="btnCopyCurl" class="wire-mini-btn">Copy curl</button>
            <button id="btnClearWire" class="wire-mini-btn">Clear</button>
            <span id="wireChevron">▾</span>
          </div>
        </div>
        <div class="wire-body" id="wireBody">
          <div class="wire-list" id="wireList"></div>
          <pre class="wire-pane" id="wireReq"><div class="wire-pane-title">Request Payload</div>Perform any edit on the canvas or panels to inspect the exact Photato /v1 JSON command.</pre>
          <pre class="wire-pane" id="wireRes"><div class="wire-pane-title">Response / Revision State</div>Waiting for command…</pre>
        </div>
      </section>
    </section>

    <!-- Right Inspector Panels -->
    <aside class="inspector">
      <div class="panel-tabs">
        <button class="panel-tab active" data-tab="layers">Layers</button>
        <button class="panel-tab" data-tab="adjust">Adjust &amp; Filter</button>
        <button class="panel-tab" data-tab="api">History &amp; Raw</button>
      </div>

      <!-- Layers Tab -->
      <div class="panel-body" id="tab-layers">
        <div class="field-row">
          <select id="blendMode" title="Layer Blend Mode">
            <option value="Normal">Normal</option>
            <option value="Multiply">Multiply</option>
            <option value="Screen">Screen</option>
            <option value="Overlay">Overlay</option>
            <option value="Soft Light">Soft Light</option>
            <option value="Hard Light">Hard Light</option>
            <option value="Darken">Darken</option>
            <option value="Lighten">Lighten</option>
            <option value="Color Dodge">Color Dodge</option>
            <option value="Color Burn">Color Burn</option>
            <option value="Difference">Difference</option>
            <option value="Exclusion">Exclusion</option>
            <option value="Hue">Hue</option>
            <option value="Saturation">Saturation</option>
            <option value="Color">Color</option>
            <option value="Luminosity">Luminosity</option>
          </select>
          <div class="opt-group opacity-group">
            Op <input id="layerOpacity" type="range" min="0" max="100" value="100" class="opacity-slider">
            <span id="layerOpacityVal" class="opacity-val">100%</span>
          </div>
        </div>

        <div class="layer-list" id="layerList"></div>

        <div class="field-row">
          <button id="btnNewLayer" class="primary">+ New Layer</button>
          <button id="btnDupLayer">Duplicate</button>
          <button id="btnDelLayer" class="danger">Delete</button>
        </div>

        <div class="field-row">
          <input id="layerNameInput" placeholder="Layer name" class="layer-name-input">
          <button id="btnRenameLayer">Rename</button>
        </div>

        <div class="section-label">Layer Operations &amp; Styles</div>
        <div class="field-row">
          <button id="btnDropShadow">Toggle Drop Shadow</button>
          <button id="btnRemoveBg">Remove BG</button>
        </div>
        <div class="field-row">
          <button id="btnLayerUp">▲ Raise</button>
          <button id="btnLayerDown">▼ Lower</button>
          <button id="btnFlatten">Flatten</button>
        </div>

        <div class="notice-box">
          <strong>Why Photato <code>/v1</code> works like Photoshop on the Web:</strong>
          Every pointer stroke, marquee, layer change, and adjustment executes over a single revision-tracked
          document with native Swift Undo/Redo and instant <code>preview.png</code> updates.
        </div>
      </div>

      <!-- Adjust & Filter Tab -->
      <div class="panel-body" id="tab-adjust" hidden>
        <div class="section-label">Modern Brightness / Contrast (PS 27.2.0 Calibrated)</div>
        <div class="slider-row">
          <span>Brightness</span>
          <input id="adjBright" type="range" min="-150" max="150" value="0">
          <output id="adjBrightVal">0</output>
        </div>
        <div class="slider-row">
          <span>Contrast</span>
          <input id="adjContrast" type="range" min="-100" max="100" value="0">
          <output id="adjContrastVal">0</output>
        </div>
        <div class="field-row">
          <button id="btnApplyBC" class="primary">Apply Brightness/Contrast</button>
        </div>

        <div class="section-label">Exposure &amp; Vibrance</div>
        <div class="slider-row">
          <span>Exposure</span>
          <input id="adjExposure" type="range" min="-2.5" max="2.5" step="0.1" value="0">
          <output id="adjExposureVal">0.0</output>
        </div>
        <div class="slider-row">
          <span>Saturation</span>
          <input id="adjSat" type="range" min="-100" max="100" value="0">
          <output id="adjSatVal">0</output>
        </div>
        <div class="field-row">
          <button id="btnApplyTone">Apply Exposure / Sat</button>
        </div>

        <div class="section-label">Filters (<code>filter.apply</code>)</div>
        <div class="slider-row">
          <span>Blur Radius</span>
          <input id="fltBlur" type="range" min="1" max="20" value="4">
          <output id="fltBlurVal">4px</output>
        </div>
        <div class="field-row">
          <button id="btnGaussian">Gaussian Blur</button>
          <button id="btnSharpen">Unsharp Mask</button>
          <button id="btnNoise">Add Noise</button>
        </div>

        <div class="section-label">Matting &amp; Edit &gt; Fade</div>
        <div class="field-row">
          <button id="btnMatteBlack">Remove Black Matte</button>
          <button id="btnDefringe">Defringe 2px</button>
        </div>
        <div class="field-row">
          <button id="btnFade50">Edit &gt; Fade 50% Normal</button>
        </div>
      </div>

      <!-- History & Raw Command Tab -->
      <div class="panel-body" id="tab-api" hidden>
        <div class="section-label">Shared History Stack</div>
        <div id="historyList" class="layer-list history-list"></div>
        <div class="section-label">Raw <code>/v1/documents/{id}/commands</code></div>
        <textarea id="rawCmd" class="json-editor raw-cmd-editor">{
  "command": "layer.fill",
  "parameters": {
    "r": 0.92,
    "g": 0.66,
    "b": 0.29,
    "a": 0.35
  }
}</textarea>
        <button id="btnSendRaw" class="primary">Execute Raw /v1 Command</button>
        <div class="section-label">Discovered Capabilities</div>
        <div id="capSummary" class="cap-summary">
          Connect to a live Photato app to inspect all 353 live <code>/v1/capabilities</code> schemas and 78 calibrated PS 27.2.0 surfaces.
        </div>
      </div>
    </aside>
  </main>

  <script src="photato-studio.js" defer></script>
</body>
</html>
"""####

  static let photatoStudioJS = ####"""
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
"""####

  static let adobeStudioHTML = ####"""
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <title>Adobe Photoshop API v2 · Web Studio Workbench</title>
  <link rel="stylesheet" href="studio.css">
</head>
<body class="adobe-theme">
  <header class="topbar">
    <div class="brand">
      <div class="badge-icon">Ps</div>
      <div class="brand-title">
        Adobe Photoshop API v2 Studio
        <span class="pill">Async Batch Jobs (/v2/*)</span>
        <span id="targetPill" class="pill sim">Job Simulator</span>
      </div>
    </div>
    <nav class="nav-switch">
      <a class="nav-link" href="index.html">Compare APIs</a>
      <a class="nav-link" href="photato-api-studio.html">Photato /v1 Studio</a>
      <a class="nav-link active" href="adobe-api-studio.html">Adobe v2 Studio</a>
    </nav>
  </header>

  <section class="connbar">
    <label>Target Backend
      <select id="backendTarget">
        <option value="sim">Job Simulator (Instant Visual Demo)</option>
        <option value="photato-v2">Photato Local v2 Adapter (http://127.0.0.1:49152)</option>
        <option value="adobe-cloud">Adobe Firefly Services (https://image.adobe.io)</option>
      </select>
    </label>
    <label>Base URL <input id="apiBase" value="http://127.0.0.1:49152" size="22"></label>
    <label>Bearer Token <input id="bearerToken" type="password" placeholder="Photato token or Adobe IMS token" size="22" autocomplete="off"></label>
    <label id="apiKeyWrap" class="hidden-field">x-api-key <input id="apiKey" placeholder="Adobe Client ID" size="18"></label>
    <label id="engineWrap">Engine
      <select id="engineMode" title="X-Photato-Engine-Mode header (Photato Local v2)">
        <option value="photoshop2026Calibrated">PS 27.2.0 Calibrated</option>
        <option value="legacyCompatible">Legacy Compatible</option>
      </select>
    </label>
    <button id="btnLoadInput">Load Input Image…</button>
    <input id="inputFile" type="file" accept="image/*" hidden>
    <button id="btnDownloadOut">Download Result PNG</button>
    <span class="status-dot" id="statusDot"></span>
    <span class="status-text" id="statusText">Ready — choose any Adobe v2 endpoint on the left and submit a job (POST → 202 → /v2/status/{jobId}).</span>
  </section>

  <main class="studio-shell adobe-layout">
    <!-- Left Sidebar: All 6 Published Adobe Photoshop API v2 Endpoints -->
    <aside class="job-sidebar" id="endpointList">
      <div class="section-label sidebar-section-pad">Adobe Photoshop API v2 Routes</div>

      <button class="endpoint-card active" data-ep="create-composite">
        <span class="ep-route">POST /v2/create-composite</span>
        <span class="ep-title">Create / Edit Composite</span>
        <span class="ep-desc">Build multi-layer PSD/PNG/JPEG documents, add text, Smart Objects, Exposure adjustments &amp; blend options.</span>
      </button>

      <button class="endpoint-card" data-ep="execute-actions">
        <span class="ep-route">POST /v2/execute-actions</span>
        <span class="ep-title">Execute ActionJSON Pipeline</span>
        <span class="ep-desc">Chain Photoshop ActionJSON descriptors (Gaussian Blur, Unsharp Mask, Add Noise, Vibrance, B&amp;W, Mosaic, Flatten).</span>
      </button>

      <button class="endpoint-card" data-ep="edit">
        <span class="ep-route">POST /v2/edit</span>
        <span class="ep-title">Lightroom / Camera Raw Edit</span>
        <span class="ep-desc">Apply declarative light, color, effects (Texture, Clarity, Dehaze, Vignette), sharpness &amp; noise reduction.</span>
      </button>

      <button class="endpoint-card" data-ep="remove-background">
        <span class="ep-route">POST /v2/remove-background</span>
        <span class="ep-title">Remove Background</span>
        <span class="ep-desc">Subject cutout, alpha mask, or layered PSD with edge color decontamination, trim &amp; custom backdrop.</span>
      </button>

      <button class="endpoint-card" data-ep="generate-manifest">
        <span class="ep-route">POST /v2/generate-manifest</span>
        <span class="ep-title">Generate PSD Manifest</span>
        <span class="ep-desc">Inspect a PSD’s layer hierarchy, bounds, blend modes, visibility &amp; metadata JSON without modifying pixels.</span>
      </button>

      <button class="endpoint-card" data-ep="create-artboard">
        <span class="ep-route">POST /v2/create-artboard</span>
        <span class="ep-title">Create Multi-Artboard</span>
        <span class="ep-desc">Generate multi-artboard campaign layouts (Social Square, Story 9:16, Web Hero) in one batch job.</span>
      </button>

      <div class="notice-box notice-mt-auto">
        <strong>Async Job Contract:</strong><br>
        1. <code>POST /v2/{operation}</code> &rarr; <code>202 Accepted</code><br>
        2. Poll <code>GET /v2/status/{jobId}</code><br>
        3. Fetch output URL from <code>result.outputs[0]</code><br>
        <span class="muted-text">No interactive brush or Undo stack — switch to <a href="photato-api-studio.html">Photato /v1</a> for live editing!</span>
      </div>
    </aside>

    <!-- Center Stage: Before / After Split Preview + Async Wire Inspector -->
    <section class="stage-col">
      <div class="stage-header">
        <span id="stageTitle">Input Asset vs Latest Job Output (Before / After Split)</span>
        <div class="opt-group">
          <span>Split</span>
          <input id="splitSlider" type="range" min="0" max="100" value="100" class="split-slider">
          <span id="splitVal">After 100%</span>
        </div>
      </div>

      <div class="canvas-viewport">
        <div class="canvas-frame">
          <canvas id="previewCanvas" width="720" height="480"></canvas>
        </div>
      </div>

      <section class="wire-drawer" id="wireDrawer">
        <div class="wire-head" id="wireToggle">
          <span>Adobe Photoshop API v2 Wire &amp; Polling Trace (<span id="wireCount">0</span> HTTP events)</span>
          <div class="wire-actions">
            <button id="btnCopyCurl" class="wire-mini-btn">Copy curl</button>
            <button id="btnClearWire" class="wire-mini-btn">Clear</button>
            <span id="wireChevron">▾</span>
          </div>
        </div>
        <div class="wire-body">
          <div class="wire-list" id="wireList"></div>
          <pre class="wire-pane" id="wireReq"><div class="wire-pane-title">Request Envelope</div>Submit a /v2/* job to inspect the exact HTTP 202 submission and /v2/status/{jobId} poll responses.</pre>
          <pre class="wire-pane" id="wireRes"><div class="wire-pane-title">Response Envelope</div>Waiting for job…</pre>
        </div>
      </section>
    </section>

    <!-- Right Inspector: Visual Builder / Editable Request JSON / Job Queue -->
    <aside class="inspector">
      <div class="panel-tabs">
        <button class="panel-tab active" data-tab="builder">Visual Builder</button>
        <button class="panel-tab" data-tab="json">Request JSON</button>
        <button class="panel-tab" data-tab="jobs">Job Queue (<span id="jobCount">0</span>)</button>
      </div>

      <!-- Visual Builder Tab -->
      <div class="panel-body" id="tab-builder">
        <div id="builderMount" class="builder-stack"></div>
        <div class="submit-bar">
          <button id="btnSubmitJob" class="primary submit-primary">▶ Submit v2 Job (POST &rarr; 202)</button>
          <button id="btnResetPreview">Reset</button>
        </div>
      </div>

      <!-- Editable JSON Tab -->
      <div class="panel-body" id="tab-json" hidden>
        <div class="section-label">Live Adobe v2 JSON Payload (Directly Editable)</div>
        <textarea id="jsonBox" class="json-editor json-box-tall"></textarea>
        <div class="field-row">
          <button id="btnSubmitJson" class="primary">Submit Edited JSON</button>
          <button id="btnFormatJson">Format</button>
        </div>
      </div>

      <!-- Job Queue Tab -->
      <div class="panel-body" id="tab-jobs" hidden>
        <div class="section-label">Async Job History (<code>/v2/status/{jobId}</code>)</div>
        <div id="jobList" class="job-list-stack"></div>
      </div>
    </aside>
  </main>

  <script src="adobe-studio.js" defer></script>
</body>
</html>
"""####

  static let adobeStudioJS = ####"""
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
"""####

  static let studioCSS = ####"""
/* Shared Photoshop-inspired dark studio theme for Photato /v1 and Adobe Photoshop API v2 web studios */
:root {
  color-scheme: dark;
  --bg-deep: #141518;
  --bg-chrome: #1e2024;
  --bg-panel: #25282e;
  --bg-elevated: #2e323a;
  --bg-input: #1a1c20;
  --border: #363a44;
  --border-subtle: #2a2d35;
  --text: #eceef2;
  --text-muted: #9aa0ad;
  --text-dim: #6f7685;
  --accent: #dcac70;
  --accent-hover: #ebb97a;
  --accent-ink: #1e160d;
  --accent-soft: rgba(220, 172, 112, 0.14);
  --ok: #46c880;
  --warn: #f0b24a;
  --err: #ef6461;
  --mono: ui-monospace, "SF Mono", Menlo, Consolas, monospace;
  --sans: -apple-system, BlinkMacSystemFont, "SF Pro Text", "Segoe UI", system-ui, sans-serif;
}

body.adobe-theme {
  --accent: #2680eb;
  --accent-hover: #3c92f8;
  --accent-ink: #ffffff;
  --accent-soft: rgba(38, 128, 235, 0.16);
}

* { box-sizing: border-box; }
html, body { height: 100%; margin: 0; background: var(--bg-deep); color: var(--text); font: 12.5px/1.45 var(--sans); -webkit-font-smoothing: antialiased; }

a { color: var(--accent); text-decoration: none; }
a:hover { text-decoration: underline; }

button, input, select, textarea {
  font: inherit;
  color: var(--text);
  background: var(--bg-input);
  border: 1px solid var(--border);
  border-radius: 5px;
  outline: none;
}
input:focus, select:focus, textarea:focus { border-color: var(--accent); }

button {
  background: var(--bg-elevated);
  padding: 5px 10px;
  cursor: pointer;
  transition: background 0.12s, border-color 0.12s, transform 0.05s;
  white-space: nowrap;
}
button:hover:not(:disabled) { background: #393e49; border-color: #4b5160; }
button:active:not(:disabled) { transform: translateY(0.5px); }
button:disabled { opacity: 0.42; cursor: default; }

button.primary {
  background: var(--accent);
  border-color: var(--accent);
  color: var(--accent-ink);
  font-weight: 600;
}
button.primary:hover:not(:disabled) { background: var(--accent-hover); border-color: var(--accent-hover); }

button.ghost { background: transparent; border-color: transparent; color: var(--text-muted); }
button.ghost:hover:not(:disabled) { background: rgba(255,255,255,0.06); color: var(--text); }
button.danger { color: #ff8e8b; border-color: rgba(239,100,97,0.35); }
button.danger:hover:not(:disabled) { background: rgba(239,100,97,0.16); }

/* Top App Header */
.topbar {
  height: 46px;
  background: var(--bg-chrome);
  border-bottom: 1px solid var(--border);
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 0 14px;
  gap: 12px;
  user-select: none;
}
.brand { display: flex; align-items: center; gap: 10px; min-width: 0; }
.badge-icon {
  width: 28px; height: 28px; border-radius: 7px;
  display: grid; place-items: center;
  background: var(--accent); color: var(--accent-ink);
  font-weight: 800; font-size: 14px; letter-spacing: -0.5px;
  flex-shrink: 0;
}
.brand-title { font-weight: 650; font-size: 13.5px; display: flex; align-items: center; gap: 8px; }
.pill {
  font-size: 10.5px; font-weight: 600; padding: 2px 7px; border-radius: 999px;
  background: var(--accent-soft); color: var(--accent); border: 1px solid rgba(255,255,255,0.08);
  text-transform: uppercase; letter-spacing: 0.4px;
}
.pill.live { background: rgba(70,200,128,0.16); color: var(--ok); }
.pill.sim { background: rgba(240,178,74,0.16); color: var(--warn); }

.nav-switch { display: flex; align-items: center; gap: 6px; }
.nav-link {
  padding: 5px 10px; border-radius: 5px; font-size: 12px; color: var(--text-muted);
  border: 1px solid transparent; transition: background 0.12s, color 0.12s;
}
.nav-link:hover { background: rgba(255,255,255,0.06); color: var(--text); text-decoration: none; }
.nav-link.active { background: var(--accent-soft); color: var(--accent); border-color: rgba(255,255,255,0.1); font-weight: 600; }

/* Connection & Options Strip */
.connbar {
  background: #22242a;
  border-bottom: 1px solid var(--border);
  padding: 7px 14px;
  display: flex;
  align-items: center;
  gap: 10px;
  flex-wrap: wrap;
}
.connbar label { display: flex; align-items: center; gap: 6px; color: var(--text-muted); font-size: 11.5px; }
.connbar input, .connbar select { padding: 4px 8px; font-size: 12px; }
.status-dot { width: 8px; height: 8px; border-radius: 50%; background: var(--warn); display: inline-block; flex-shrink: 0; }
.status-dot.ok { background: var(--ok); box-shadow: 0 0 8px rgba(70,200,128,0.6); }
.status-dot.err { background: var(--err); }
.status-text { color: var(--text-muted); font-size: 11.5px; margin-left: auto; }

/* Options Strip (Photoshop tool options bar) */
.optionsbar {
  min-height: 36px;
  background: var(--bg-panel);
  border-bottom: 1px solid var(--border);
  padding: 4px 14px;
  display: flex;
  align-items: center;
  gap: 14px;
  flex-wrap: wrap;
  font-size: 11.5px;
}
.opt-group { display: flex; align-items: center; gap: 6px; color: var(--text-muted); }
.opt-group input[type="range"] { width: 84px; accent-color: var(--accent); border: 0; background: transparent; padding: 0; }
.opt-group input[type="color"] { width: 26px; height: 22px; padding: 1px; cursor: pointer; }
.opt-sep { width: 1px; height: 18px; background: var(--border); }

/* Main Studio Workspace */
.studio-shell {
  display: grid;
  grid-template-columns: 46px 1fr 310px;
  height: calc(100vh - 126px);
  min-height: 520px;
}
.studio-shell.adobe-layout {
  grid-template-columns: 270px 1fr 360px;
  height: calc(100vh - 92px);
}

/* Left Vertical Photoshop Toolbar */
.toolbar {
  background: var(--bg-chrome);
  border-right: 1px solid var(--border);
  display: flex;
  flex-direction: column;
  align-items: center;
  padding: 8px 0;
  gap: 4px;
  user-select: none;
}
.tool-btn {
  width: 34px; height: 34px; padding: 0;
  display: grid; place-items: center;
  background: transparent; border: 1px solid transparent; border-radius: 6px;
  color: var(--text-muted); font-size: 15px; position: relative;
}
.tool-btn:hover { background: rgba(255,255,255,0.07); color: var(--text); }
.tool-btn.active { background: var(--accent-soft); border-color: var(--accent); color: var(--accent); }
.tool-btn .kbd {
  position: absolute; right: 2px; bottom: 1px; font-size: 8.5px; color: var(--text-dim); font-family: var(--mono);
}
.toolbar-sep { width: 24px; height: 1px; background: var(--border); margin: 4px 0; }

/* Center Stage */
.stage-col {
  display: flex;
  flex-direction: column;
  min-width: 0;
  background: var(--bg-deep);
}
.stage-header {
  height: 30px;
  background: #1a1c20;
  border-bottom: 1px solid var(--border-subtle);
  padding: 0 12px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  font-size: 11.5px;
  color: var(--text-muted);
}
.canvas-viewport {
  flex: 1;
  position: relative;
  overflow: auto;
  display: grid;
  place-items: center;
  padding: 24px;
  background:
    radial-gradient(circle at 50% 45%, #20232a 0%, #141518 75%);
}
.canvas-frame {
  position: relative;
  box-shadow: 0 18px 50px rgba(0, 0, 0, 0.65), 0 0 0 1px rgba(255,255,255,0.09);
  background: repeating-conic-gradient(#343740 0% 25%, #262930 0% 50%) 50% / 16px 16px;
  line-height: 0;
}
.canvas-frame canvas, .canvas-frame img {
  display: block;
  max-width: 100%;
  image-rendering: auto;
}
.overlay-canvas {
  position: absolute;
  inset: 0;
  pointer-events: none;
}

/* Wire Inspector (Bottom Collapsible / Split Drawer inside Stage) */
.wire-drawer {
  height: 175px;
  background: #17191d;
  border-top: 1px solid var(--border);
  display: flex;
  flex-direction: column;
}
.wire-drawer.collapsed { height: 30px; }
.wire-head {
  height: 30px;
  padding: 0 12px;
  background: var(--bg-chrome);
  border-bottom: 1px solid var(--border-subtle);
  display: flex;
  align-items: center;
  justify-content: space-between;
  font-size: 11px;
  font-weight: 600;
  color: var(--text-muted);
  cursor: pointer;
  user-select: none;
}
.wire-body {
  flex: 1;
  display: grid;
  grid-template-columns: 230px 1fr 1fr;
  overflow: hidden;
  font-family: var(--mono);
  font-size: 11px;
}
.wire-list {
  border-right: 1px solid var(--border-subtle);
  overflow-y: auto;
  padding: 4px;
}
.wire-item {
  padding: 5px 7px;
  border-radius: 4px;
  cursor: pointer;
  display: flex;
  align-items: center;
  gap: 6px;
  color: var(--text-muted);
}
.wire-item:hover { background: rgba(255,255,255,0.05); }
.wire-item.active { background: var(--accent-soft); color: var(--text); }
.method-tag {
  font-size: 9.5px; font-weight: 700; padding: 1px 4px; border-radius: 3px;
  background: rgba(255,255,255,0.08); color: var(--accent);
}
.method-tag.GET { color: #67c4ff; }
.method-tag.POST { color: var(--accent); }
.wire-pane {
  padding: 8px 10px;
  overflow: auto;
  border-right: 1px solid var(--border-subtle);
  margin: 0;
  white-space: pre-wrap;
  word-break: break-word;
  color: #cdd3df;
}
.wire-pane:last-child { border-right: 0; }
.wire-pane-title { color: var(--text-dim); font-size: 10px; text-transform: uppercase; margin-bottom: 4px; letter-spacing: 0.6px; }

/* Right Inspector Panels */
.inspector {
  background: var(--bg-chrome);
  border-left: 1px solid var(--border);
  display: flex;
  flex-direction: column;
  overflow-y: auto;
}
.panel-tabs {
  display: flex;
  background: #1a1c20;
  border-bottom: 1px solid var(--border);
  padding: 0 6px;
}
.panel-tab {
  flex: 1;
  padding: 8px 6px;
  text-align: center;
  font-size: 11.5px;
  font-weight: 600;
  color: var(--text-muted);
  background: transparent;
  border: 0;
  border-bottom: 2px solid transparent;
  border-radius: 0;
}
.panel-tab.active { color: var(--accent); border-bottom-color: var(--accent); }
.panel-body { padding: 11px 12px; display: flex; flex-direction: column; gap: 10px; }
.section-label {
  font-size: 10.5px; font-weight: 700; text-transform: uppercase; letter-spacing: 0.7px;
  color: var(--text-dim); margin-top: 2px;
}
.field-row { display: flex; align-items: center; gap: 8px; }
.field-row > * { flex: 1; min-width: 0; }
.slider-row { display: grid; grid-template-columns: 92px 1fr 42px; align-items: center; gap: 8px; font-size: 11.5px; color: var(--text-muted); }
.slider-row input[type="range"] { width: 100%; accent-color: var(--accent); border: 0; background: transparent; padding: 0; }
.slider-row output { text-align: right; font-family: var(--mono); font-size: 11px; color: var(--text); }

/* Layers List */
.layer-list {
  display: flex;
  flex-direction: column;
  gap: 3px;
  max-height: 230px;
  overflow-y: auto;
  background: var(--bg-input);
  border: 1px solid var(--border-subtle);
  border-radius: 6px;
  padding: 4px;
}
.layer-row {
  display: flex;
  align-items: center;
  gap: 8px;
  padding: 5px 7px;
  border-radius: 4px;
  cursor: pointer;
  border: 1px solid transparent;
}
.layer-row:hover { background: rgba(255,255,255,0.04); }
.layer-row.active { background: var(--accent-soft); border-color: rgba(255,255,255,0.12); }
.layer-eye {
  width: 22px; height: 22px; padding: 0; font-size: 12px;
  display: grid; place-items: center; background: transparent; border: 0; color: var(--text-muted);
}
.layer-eye.off { opacity: 0.3; }
.layer-thumb {
  width: 28px; height: 22px; border-radius: 3px; border: 1px solid var(--border);
  background: repeating-conic-gradient(#444 0% 25%, #2b2e35 0% 50%) 50% / 8px 8px;
  flex-shrink: 0; overflow: hidden;
}
.layer-thumb canvas { width: 100%; height: 100%; display: block; }
.layer-meta { flex: 1; min-width: 0; }
.layer-name { font-size: 12px; font-weight: 500; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.layer-sub { font-size: 10px; color: var(--text-dim); }

/* Left Job Sidebar for Adobe v2 */
.job-sidebar {
  background: var(--bg-chrome);
  border-right: 1px solid var(--border);
  display: flex;
  flex-direction: column;
  overflow-y: auto;
  padding: 10px;
  gap: 6px;
}
.endpoint-card {
  text-align: left;
  padding: 9px 10px;
  border-radius: 7px;
  background: var(--bg-panel);
  border: 1px solid var(--border-subtle);
  display: flex;
  flex-direction: column;
  gap: 3px;
}
.endpoint-card:hover { background: var(--bg-elevated); }
.endpoint-card.active {
  background: var(--accent-soft);
  border-color: var(--accent);
}
.ep-route { font-family: var(--mono); font-size: 11px; color: var(--accent); font-weight: 650; }
.ep-title { font-size: 12.5px; font-weight: 600; color: var(--text); }
.ep-desc { font-size: 11px; color: var(--text-muted); white-space: normal; line-height: 1.35; }

/* Job Queue Timeline */
.job-card {
  background: var(--bg-input);
  border: 1px solid var(--border-subtle);
  border-radius: 6px;
  padding: 8px 10px;
  display: flex;
  flex-direction: column;
  gap: 4px;
  font-size: 11.5px;
}
.job-card-head { display: flex; justify-content: space-between; align-items: center; gap: 6px; }
.job-state { font-family: var(--mono); font-size: 10.5px; font-weight: 700; padding: 1px 6px; border-radius: 4px; }
.job-state.succeeded { background: rgba(70,200,128,0.16); color: var(--ok); }
.job-state.running { background: rgba(38,128,235,0.2); color: #67b0ff; }
.job-state.failed { background: rgba(239,100,97,0.16); color: var(--err); }

.json-editor {
  width: 100%;
  min-height: 200px;
  font-family: var(--mono);
  font-size: 11px;
  line-height: 1.45;
  padding: 10px;
  resize: vertical;
  color: #d6deeb;
}

.notice-box {
  background: var(--accent-soft);
  border: 1px solid rgba(255,255,255,0.1);
  border-radius: 6px;
  padding: 8px 10px;
  font-size: 11.5px;
  color: var(--text);
  line-height: 1.45;
}

/* Landing / Comparison Page */
.hub-wrap { max-width: 1120px; margin: 0 auto; padding: 36px 24px 60px; }
.hero {
  background: linear-gradient(135deg, rgba(220,172,112,0.12), rgba(38,128,235,0.12));
  border: 1px solid var(--border);
  border-radius: 14px;
  padding: 30px 32px;
  margin-bottom: 26px;
}
.hero h1 { margin: 0 0 10px; font-size: 28px; letter-spacing: -0.5px; }
.hero p { margin: 0; font-size: 14.5px; color: var(--text-muted); max-width: 780px; line-height: 1.6; }

.card-grid { display: grid; grid-template-columns: 1fr 1fr; gap: 20px; margin-bottom: 28px; }
.studio-card {
  background: var(--bg-chrome);
  border: 1px solid var(--border);
  border-radius: 12px;
  padding: 24px;
  display: flex;
  flex-direction: column;
  gap: 14px;
}
.studio-card.photato { border-top: 3px solid #dcac70; }
.studio-card.adobe { border-top: 3px solid #2680eb; }
.studio-card h2 { margin: 0; font-size: 19px; display: flex; align-items: center; gap: 10px; }
.studio-card p { margin: 0; color: var(--text-muted); font-size: 13.5px; line-height: 1.55; }
.studio-card ul { margin: 0; padding-left: 18px; color: var(--text); display: flex; flex-direction: column; gap: 6px; font-size: 13px; }
.card-cta { display: flex; gap: 10px; margin-top: auto; padding-top: 6px; }
.cta-btn {
  display: inline-flex; align-items: center; justify-content: center; gap: 8px;
  padding: 10px 18px; border-radius: 7px; font-weight: 650; font-size: 13.5px;
  text-decoration: none;
}
.cta-btn:hover { text-decoration: none; filter: brightness(1.08); }
.cta-btn.photato { background: #dcac70; color: #1e160d; }
.cta-btn.adobe { background: #2680eb; color: #ffffff; }

.matrix-table {
  width: 100%; border-collapse: collapse;
  background: var(--bg-chrome); border: 1px solid var(--border); border-radius: 10px; overflow: hidden;
  font-size: 13px;
}
.matrix-table th, .matrix-table td {
  text-align: left; padding: 11px 14px; border-bottom: 1px solid var(--border-subtle); vertical-align: top;
}
.matrix-table th { background: var(--bg-panel); color: var(--text-muted); font-size: 11.5px; text-transform: uppercase; letter-spacing: 0.6px; }
.tag-yes { color: var(--ok); font-weight: 650; }
.tag-partial { color: var(--warn); font-weight: 650; }
.tag-no { color: var(--err); font-weight: 650; }

.code-strip {
  background: var(--bg-input); border: 1px solid var(--border); border-radius: 8px;
  padding: 12px 16px; font-family: var(--mono); font-size: 12px; color: #cfd7e6;
  margin-top: 20px; overflow-x: auto;
}

@media (max-width: 980px) {
  .studio-shell, .studio-shell.adobe-layout { grid-template-columns: 1fr; height: auto; }
  .toolbar { flex-direction: row; justify-content: center; border-right: 0; border-bottom: 1px solid var(--border); }
  .card-grid { grid-template-columns: 1fr; }
  .wire-body { grid-template-columns: 1fr; }
}

/* Strict-CSP utility classes (zero inline style attributes needed) */
.badge-icon-adobe { background: #2680eb; color: #fff; }
.matrix-heading { margin: 0 0 12px; font-size: 16px; }
.col-w-22 { width: 22%; }
.col-w-39 { width: 39%; }
.doc-select { max-width: 170px; }
.tool-accent { color: var(--accent); }
.wire-actions { display: flex; gap: 8px; align-items: center; }
.wire-mini-btn { padding: 2px 7px; font-size: 10.5px; }
.opacity-group { flex: 1.1; }
.opacity-slider { width: 70px; }
.opacity-val { width: 32px; text-align: right; font-family: var(--mono); }
.layer-name-input { flex: 2; }
.history-list { max-height: 150px; }
.raw-cmd-editor { min-height: 140px; }
.cap-summary { font-size: 11.5px; color: var(--text-muted); }
.hidden-field { display: none; }
.sidebar-section-pad { padding: 2px 4px; }
.notice-mt-auto { margin-top: auto; }
.muted-text { color: var(--text-muted); }
.dim-text { color: var(--text-dim); }
.split-slider { width: 110px; }
.builder-stack { display: flex; flex-direction: column; gap: 9px; }
.submit-bar { padding-top: 6px; border-top: 1px solid var(--border); display: flex; gap: 8px; }
.submit-primary { flex: 1; padding: 8px 12px; }
.json-box-tall { min-height: 360px; }
.job-list-stack { display: flex; flex-direction: column; gap: 8px; }
.wire-label-trunc { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; flex: 1; }
.mono-xs-muted { font-family: var(--mono); font-size: 10px; color: var(--text-muted); }
.mono-xs-dim { font-family: var(--mono); font-size: 10px; color: var(--text-dim); }
.text-xs-dim { font-size: 11px; color: var(--text-dim); }
.field-label-col { display: flex; flex-direction: column; gap: 4px; font-size: 11px; color: var(--text-muted); }
.field-label-sm { font-size: 11px; color: var(--text-muted); }
.field-label-color { font-size: 11px; color: var(--text-muted); display: flex; align-items: center; gap: 6px; }
.check-row { display: flex; align-items: center; gap: 8px; font-size: 12px; cursor: pointer; }
.cursor-move { cursor: move; }
.cursor-copy { cursor: copy; }
.cursor-crosshair { cursor: crosshair; }
"""####

  static let legacyHTML = #"""
    <!doctype html><html lang="en"><head><meta charset="utf-8"><title>Photato · Legacy Client</title><link rel="stylesheet" href="/style.css"><script src="/client.js" defer></script></head><body><p>Use <a href="/photato-api-studio.html">Photato /v1 Studio</a> or <a href="/adobe-api-studio.html">Adobe v2 Studio</a>.</p></body></html>
    """#
  static let legacyCSS = "body{background:#202124;color:#ececef;font:13px -apple-system,sans-serif;padding:24px}a{color:#dcac70}"
  static let legacyJS = "'use strict';"
}

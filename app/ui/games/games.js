// The Games tab: runs the arcade's own Lua files (the MilkSuite_Arcade addon) in a
// Lua 5.1 engine, on a small imitation of WoW's interface (wow.lua), and draws what
// they show with WebGL. Sounds are the game's own files; the few WoW sounds the
// arcade asks for get short stand-ins made here.
//
//   Games.start({ canvas, base, app, files, name, realm, onSave, onWrite, onStatus })
//     base     where the MilkSuite_Arcade folder is served (ends with "/")
//     app      the app's saved arcade data ("MilkSuite_ArcadeDB = {...}"), or ""
//     files    WoW's saved files with arcade data: [{ key, text }]
//     onSave(text)      the app's arcade data changed: keep this text
//     onWrite(files)    these WoW files should be written (only sent while WoW is closed)
//   Games.setWow(files, running)   new copies of WoW's files, and whether WoW is running
//   Games.pause() / Games.resume() leaving and coming back to the tab
"use strict";
(function () {
  const Games = {};
  window.Games = Games;
  let lua, L = {}, opt, canvas, gl, prog, loopOn = false, last = 0, frameNo = 0;
  let wowRunning = true, wowFiles = [];
  const UI_H = 768;

  // ------------------------------------------------------------ Lua
  function run(code, chunk) {
    lua.global.set("__src", code);
    return lua.doStringSync(`return assert(loadstring(__src, ${JSON.stringify("@" + (chunk || "page"))}))()`);
  }
  async function text(url) {
    let r;
    try { r = await fetch(url); } catch (e) { throw new Error("couldn't read " + url + " (" + (e && e.message || e) + ")"); }
    if (!r.ok) throw new Error("couldn't load " + url + " (" + r.status + ")");
    return r.text();
  }

  const GLUE = `
    local appEnv = SYNC.Read(__app or "") or {}
    MilkSuite_ArcadeDB = type(appEnv.MilkSuite_ArcadeDB) == "table" and appEnv.MilkSuite_ArcadeDB or nil
    WOW.name, WOW.realm = __name or "You", __realm or ""
    local lastSaved = __app or ""
    function HOST_Save()
        if type(MilkSuite_ArcadeDB) ~= "table" then return nil end
        local t = SYNC.Text("MilkSuite_ArcadeDB", MilkSuite_ArcadeDB)
        if t == lastSaved then return nil end
        lastSaved = t
        return t
    end
    -- WoW's files in, merged into the arcade's data; the WoW files that need the merged list out
    function HOST_Sync()
        local files = {}
        for i = 1, __nfiles or 0 do files[i] = { key = _G["__key" .. i], text = _G["__text" .. i] } end
        local db = MilkSuite_ArcadeDB
        if type(db) ~= "table" then db = {}; MilkSuite_ArcadeDB = db end
        local _, writes, problems = SYNC.All(db, files)
        HOST_writes, HOST_problems = writes, problems
        if MilkSuite_Arcade and MilkSuite_Arcade.SetUpDB then MilkSuite_Arcade.SetUpDB() end
        return #writes
    end
    -- the app has no window dragging: the arcade fills the tab, centred, as big as fits
    function WOW.After()
        local w = MilkSuite_ArcadeWindow
        if not (w and w:IsShown()) then return end
        local l, b, r, t = w:_Rect()
        if not l then return end
        local W, H = UIParent:GetWidth(), UIParent:GetHeight()
        local key = math.floor(r - l) .. "x" .. math.floor(t - b) .. "@" .. math.floor(W) .. "x" .. math.floor(H) .. "/" .. w:GetScale()
        if w._fitted == key then return end
        local scale = math.min(H * 0.99 / (t - b), W * 0.99 / (r - l))
        w:SetScale(scale)
        w:ClearAllPoints(); w:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        w._fitted = math.floor(r - l) .. "x" .. math.floor(t - b) .. "@" .. math.floor(W) .. "x" .. math.floor(H) .. "/" .. w:GetScale()
    end
    function HOST_Mode()
        if not HOST_Shown() then return "closed" end
        local s = MilkSuite_Arcade.State and MilkSuite_Arcade.State()
        return (s == nil or s == "menu") and "menu" or "game"
    end
    function HOST_Shown() return MilkSuite_ArcadeWindow and MilkSuite_ArcadeWindow:IsShown() and true or false end
    function HOST_Errors()
        local e = table.concat(WOW.errors, "\\n")
        WOW.errors = {}
        return e
    end
  `;

  async function boot() {
    lua = await window.LuaEngine.create({ customWasmUri: "games/vendor/liblua5.1.wasm" });
    run(await text("games/wow.lua"), "wow.lua");
    run(await text("games/sync.lua"), "sync.lua");
    lua.global.set("__app", opt.app || "");
    lua.global.set("__name", opt.name || "You");
    lua.global.set("__realm", opt.realm || "");
    run(GLUE, "glue");
    const mctx = document.createElement("canvas").getContext("2d");
    lua.global.set("__measure", (str, size) => { mctx.font = `600 ${size}px ${FONT}`; return mctx.measureText(String(str)).width; });
    run("WOW.Measure = __measure", "measure");
    // the stand-in sounds the page can play for WoW's sound numbers
    run("WOW.sounds = { " + Object.keys(STANDIN).map(k => `[${k}] = true`).join(", ") + " }", "sounds");
    // the arcade's files, in the order its .toc lists them (its MilkSuite hook-up is left out)
    const toc = await text(opt.base + "MilkSuite_Arcade.toc");
    const list = toc.split(/\r?\n/).map(s => s.trim()).filter(s => /\.lua$/i.test(s) && !/^#/.test(s) && !/^Suite\.lua$/i.test(s));
    run("__A = {}", "a");
    // Murloc Massacre's mouse: the page locks the pointer and hands over sideways movement only
    lua.global.set("__look", () => { lookFrame = frameNo; if (document.pointerLockElement !== canvas) return null; const d = lookDX; lookDX = 0; return d; });
    lua.global.set("__lockMouse", () => { lookDX = 0; lockAt = lastPos; try { const r = canvas.requestPointerLock(); if (r && r.catch) r.catch(() => {}); } catch (e) {} });
    lua.global.set("__mouseLocked", () => document.pointerLockElement === canvas);
    run("__A.Look = function() return __look() end; __A.LockMouse = function() __lockMouse() end; __A.MouseLocked = function() return __mouseLocked() and true or false end", "look");
    for (const f of list) {
      lua.global.set("__src", await text(opt.base + f.replace(/\\/g, "/")));
      lua.doStringSync(`assert(loadstring(__src, "@${f}"))("MilkSuite_Arcade", __A)`);
    }
    // a list of game ids in opt.only limits which games the app offers (all of them by default)
    if (opt.only) run("local keep = {} for _, id in ipairs(__A.order) do if ({ " + opt.only.map(id => `[${JSON.stringify(id)}] = true`).join(", ") + " })[id] then keep[#keep + 1] = id end end __A.order = keep", "only");
    L.frame = lua.doStringSync("return WOW.Frame");
    L.key = lua.doStringSync("return WOW.Key");
    L.mouse = lua.doStringSync("return WOW.Mouse");
    L.resize = lua.doStringSync("return WOW.Resize");
    L.save = lua.doStringSync("return HOST_Save");
    L.shown = lua.doStringSync("return HOST_Shown");
    L.errors = lua.doStringSync("return HOST_Errors");
    L.mode = lua.doStringSync("return HOST_Mode");
    resize();
    lua.doStringSync('WOW.Event("ADDON_LOADED", "MilkSuite_Arcade")');
    sync();
    lua.doStringSync("MilkSuite_Arcade.Toggle()");
  }

  // WoW's files: merge their scores in; when WoW is closed, hand back the files to write
  function sync() {
    if (!lua) return;
    lua.global.set("__nfiles", wowFiles.length);
    wowFiles.forEach((f, i) => { lua.global.set("__key" + (i + 1), String(f.key)); lua.global.set("__text" + (i + 1), f.text); });
    const n = lua.doStringSync("return HOST_Sync()");
    const problems = lua.doStringSync("return table.concat(HOST_problems, '\\n')");
    if (problems) status("Couldn't share scores with one of WoW's files: " + problems);
    const writes = [];
    for (let i = 1; i <= n; i++) writes.push({ key: lua.doStringSync(`return HOST_writes[${i}].key`), text: lua.doStringSync(`return HOST_writes[${i}].text`) });
    for (let i = 1; i <= wowFiles.length; i++) { lua.global.set("__text" + i, ""); }
    save();
    if (writes.length && !wowRunning && opt.onWrite) {
      opt.onWrite(writes);
      // what we hand over is what those files will hold
      for (const w of writes) { const f = wowFiles.find(x => String(x.key) === String(w.key)); if (f) f.text = w.text; }
    }
  }
  // the arcade's data changed (a new score): keep it, and pass it to WoW's files if WoW is closed
  function save() {
    const t = L.save && L.save();
    if (!t) return;
    if (opt.onSave) opt.onSave(t);
    if (!wowRunning && wowFiles.length) sync();
  }
  function status(msg) { if (opt.onStatus) opt.onStatus(msg); }

  // ------------------------------------------------------------ pictures
  const files = [];             // index -> { tex, w, h } or null (not ours to draw)
  const pending = new Map();
  function urlFor(path) {
    const p = String(path).replace(/\//g, "\\");
    const m = /^interface\\addons\\milksuite_arcade\\(.+)$/i.exec(p);
    if (!m) return null;
    let rel = m[1].replace(/\\/g, "/");
    if (!/\.[a-z0-9]{3,4}$/i.test(rel)) rel += ".tga";     // WoW finds the picture without its ending
    return opt.base + rel;
  }
  function decodeTGA(buf) {
    const d = new Uint8Array(buf), idLen = d[0], cmapType = d[1], type = d[2];
    const w = d[12] | (d[13] << 8), h = d[14] | (d[15] << 8), bpp = d[16], desc = d[17];
    if (cmapType !== 0 || (type !== 2 && type !== 10) || (bpp !== 32 && bpp !== 24)) throw new Error("unsupported TGA");
    const px = bpp / 8, out = new Uint8Array(w * h * 4), top = (desc & 0x20) !== 0;
    let i = 18 + idLen, n = 0;
    const put = (b, g, r, a) => {
      const x = n % w, y = Math.floor(n / w), row = top ? y : h - 1 - y, o = (row * w + x) * 4;
      out[o] = r; out[o + 1] = g; out[o + 2] = b; out[o + 3] = a; n++;
    };
    if (type === 2) {
      while (n < w * h) { put(d[i], d[i + 1], d[i + 2], px === 4 ? d[i + 3] : 255); i += px; }
    } else {
      while (n < w * h) {
        const c = d[i++], count = (c & 0x7f) + 1;
        if (c & 0x80) { const b = d[i], g = d[i + 1], r = d[i + 2], a = px === 4 ? d[i + 3] : 255; i += px; for (let k = 0; k < count; k++) put(b, g, r, a); }
        else for (let k = 0; k < count; k++) { put(d[i], d[i + 1], d[i + 2], px === 4 ? d[i + 3] : 255); i += px; }
      }
    }
    return { w, h, data: out };
  }
  function makeTexture(w, h, data, isImage) {
    const t = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, t);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true);
    if (isImage) gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, data);
    else gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, w, h, 0, gl.RGBA, gl.UNSIGNED_BYTE, data);
    gl.generateMipmap(gl.TEXTURE_2D);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    return t;
  }
  // WoW's icons come from Wowhead's public icon server (the app's web view keeps a copy). Until one
  // arrives, or with no internet, a tile in the spell's colour with a letter stands in.
  const ICONS = "https://wow.zamimg.com/images/wow/icons/large/";
  const SCHOOL = { frost: "#3a7bd5", fire: "#d5571c", arcane: "#9b4fd8", holy: "#d8b33a", shadow: "#5b2a86", nature: "#3f9a3a",
    warrior: "#8a5a2b", rogue: "#4a4a4a", hunter: "#5f7f2a", priest: "#b9b9c9", ability: "#6b5a46", spell: "#3d5a8a", inv: "#6b6b4a" };
  function iconTexture(name) {
    const parts = name.split("_"), low = name.toLowerCase();
    const col = SCHOOL[(parts[1] || "").toLowerCase()] || SCHOOL[(parts[0] || "").toLowerCase()] || "#555";
    const word = (parts[parts.length - 1] || "?").replace(/^\d+$/, "") || parts[parts.length - 2] || "?";
    const c = document.createElement("canvas"); c.width = c.height = 64;
    const x = c.getContext("2d");
    const g = x.createLinearGradient(0, 0, 64, 64); g.addColorStop(0, col); g.addColorStop(1, "#111");
    x.fillStyle = g; x.fillRect(0, 0, 64, 64);
    x.strokeStyle = "rgba(255,255,255,0.35)"; x.lineWidth = 3; x.strokeRect(2, 2, 60, 60);
    x.fillStyle = "#fff"; x.font = `700 34px ${FONT}`; x.textAlign = "center"; x.textBaseline = "middle";
    x.shadowColor = "#000"; x.shadowBlur = 4; x.fillText(word[0].toUpperCase(), 32, 34);
    if (low.includes("frost") || low.includes("ice")) { x.fillStyle = "rgba(200,230,255,0.25)"; x.fillRect(0, 44, 64, 20); }
    return makeTexture(64, 64, c, true);
  }
  function loadFile(index, path) {
    files[index] = null;
    const icon = /^interface[\\/]icons[\\/](.+)$/i.exec(String(path));
    if (icon) {
      const entry = files[index] = { tex: iconTexture(icon[1]) };
      const img = new Image(); img.crossOrigin = "anonymous";
      img.onload = () => { if (files[index] === entry) { gl.deleteTexture(entry.tex); entry.tex = makeTexture(img.width, img.height, img, true); } };
      img.src = ICONS + icon[1].toLowerCase().replace(/[^a-z0-9_]/g, "") + ".jpg";
      return;
    }
    const url = urlFor(path);
    if (!url || /^\d+$/.test(path)) return;
    const p = (async () => {
      try {
        if (/\.tga$/i.test(url)) {
          const img = decodeTGA(await (await fetch(url)).arrayBuffer());
          files[index] = { tex: makeTexture(img.w, img.h, img.data, false) };
        } else {
          const img = new Image(); img.crossOrigin = "anonymous"; img.src = url; await img.decode();
          files[index] = { tex: makeTexture(img.width, img.height, img, true) };
        }
      } catch (e) { files[index] = null; }
    })();
    pending.set(index, p);
  }

  // ------------------------------------------------------------ text, drawn once and kept
  const texts = new Map();
  const tcan = document.createElement("canvas"), tctx = tcan.getContext("2d");
  const FONT = '"Friz Quadrata TT", "Trebuchet MS", "Segoe UI", Arial, sans-serif';
  function parseColours(s, r, g, b) {
    const parts = [], re = /\|c([0-9a-fA-F]{8})|\|r|\|T.*?\|t/g;
    let at = 0, col = [r, g, b], m;
    while ((m = re.exec(s))) {
      if (m.index > at) parts.push({ t: s.slice(at, m.index), c: col });
      if (m[1]) { const h = m[1]; col = [parseInt(h.slice(2, 4), 16) / 255, parseInt(h.slice(4, 6), 16) / 255, parseInt(h.slice(6, 8), 16) / 255]; }
      else if (m[0] === "|r") col = [r, g, b];
      at = re.lastIndex;
    }
    if (at < s.length) parts.push({ t: s.slice(at), c: col });
    return parts;
  }
  function textTexture(str, size, r, g, b, outline, width, nowrap, jh) {
    const key = [str, size, r, g, b, outline, nowrap ? 0 : Math.round(width), jh].join("|");
    let e = texts.get(key);
    if (e) { e.used = frameNo; return e; }
    const font = `600 ${size}px ${FONT}`;
    tctx.font = font;
    // split into lines (and wrap words to the width)
    const lines = [];
    for (const raw of str.replace(/\|n/g, "\r").split("\r")) {
      const parts = parseColours(raw, r, g, b);
      if (nowrap || width <= 0) { lines.push(parts); continue; }
      let line = [], lw = 0;
      const words = [];
      for (const p of parts) for (const wd of p.t.split(/(\s+)/)) if (wd) words.push({ t: wd, c: p.c });
      for (const wd of words) {
        const ww = tctx.measureText(wd.t).width;
        if (lw + ww > width && line.length && !/^\s+$/.test(wd.t)) { lines.push(line); line = []; lw = 0; }
        if (!line.length && /^\s+$/.test(wd.t)) continue;
        line.push(wd); lw += ww;
      }
      lines.push(line);
    }
    const lineH = Math.ceil(size * 1.2), pad = outline ? 3 : 2;
    const widths = lines.map(l => l.reduce((a, p) => a + tctx.measureText(p.t).width, 0));
    const tw = Math.ceil(Math.max(1, nowrap || width <= 0 ? 0 : width, ...widths)) + pad * 2, th = lineH * lines.length + pad * 2;
    tcan.width = tw; tcan.height = th;
    tctx.font = font; tctx.textBaseline = "middle"; tctx.lineJoin = "round";
    lines.forEach((l, i) => {
      const room = tw - pad * 2 - widths[i];
      let x = pad + (jh === "LEFT" ? 0 : jh === "RIGHT" ? room : room / 2);
      const y = pad + lineH * i + lineH / 2;
      e = e || {};
      for (const p of l) {
        if (outline) { tctx.strokeStyle = "rgba(0,0,0,0.9)"; tctx.lineWidth = Math.max(2, size / 6); tctx.strokeText(p.t, x, y); }
        else { tctx.fillStyle = "rgba(0,0,0,0.75)"; tctx.fillText(p.t, x + 1, y + 1); }
        tctx.fillStyle = `rgb(${p.c[0] * 255 | 0},${p.c[1] * 255 | 0},${p.c[2] * 255 | 0})`;
        tctx.fillText(p.t, x, y);
        x += tctx.measureText(p.t).width;
      }
    });
    e = { tex: makeTexture(tw, th, tcan, true), w: tw, h: th, used: frameNo, widths, pad };
    texts.set(key, e);
    return e;
  }
  function forgetOldText() {
    for (const [k, e] of texts) if (frameNo - e.used > 120) { gl.deleteTexture(e.tex); texts.delete(k); }
  }

  // ------------------------------------------------------------ WebGL
  const VS = `#version 300 es
    in vec2 aPos; in vec2 aUV; in vec4 aCol; uniform vec2 uSize; out vec2 vUV; out vec4 vCol;
    void main() { vUV = aUV; vCol = aCol; gl_Position = vec4(aPos.x / uSize.x * 2.0 - 1.0, 1.0 - aPos.y / uSize.y * 2.0, 0.0, 1.0); }`;
  const FS = `#version 300 es
    precision mediump float; in vec2 vUV; in vec4 vCol; uniform sampler2D uTex; out vec4 o;
    void main() { o = texture(uTex, vUV) * vCol; }`;
  const MAXQ = 4096, data = new Float32Array(MAXQ * 6 * 8);
  let nq = 0, curTex = null, curAdd = false, curClip = 0, white, buffer, uSize;
  const clips = [null];
  function initGL() {
    gl = canvas.getContext("webgl2", { premultipliedAlpha: true, alpha: false, antialias: false });
    if (!gl) throw new Error("this computer's graphics can't run the games (no WebGL 2)");
    const sh = (type, src) => { const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s); if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s)); return s; };
    prog = gl.createProgram();
    gl.attachShader(prog, sh(gl.VERTEX_SHADER, VS)); gl.attachShader(prog, sh(gl.FRAGMENT_SHADER, FS));
    gl.linkProgram(prog); gl.useProgram(prog);
    buffer = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
    gl.bufferData(gl.ARRAY_BUFFER, data.byteLength, gl.DYNAMIC_DRAW);
    const at = (name, n, off) => { const l = gl.getAttribLocation(prog, name); gl.enableVertexAttribArray(l); gl.vertexAttribPointer(l, n, gl.FLOAT, false, 32, off); };
    at("aPos", 2, 0); at("aUV", 2, 8); at("aCol", 4, 16);
    uSize = gl.getUniformLocation(prog, "uSize");
    white = makeTexture(1, 1, new Uint8Array([255, 255, 255, 255]), false);
    gl.enable(gl.BLEND);
  }
  function flush() {
    if (!nq) return;
    gl.bindTexture(gl.TEXTURE_2D, curTex);
    gl.blendFunc(gl.ONE, curAdd ? gl.ONE : gl.ONE_MINUS_SRC_ALPHA);
    const c = clips[curClip];
    if (c) { gl.enable(gl.SCISSOR_TEST); gl.scissor(Math.floor(c[0]), Math.floor(canvas.height - c[1] - c[3]), Math.ceil(c[2]), Math.ceil(c[3])); }
    else gl.disable(gl.SCISSOR_TEST);
    gl.bufferSubData(gl.ARRAY_BUFFER, 0, data, 0, nq * 48);
    gl.drawArrays(gl.TRIANGLES, 0, nq * 6);
    nq = 0;
  }
  // one rectangle: x, y, w, h in pixels (y down); u0..v1 the part of the picture; colour premultiplied here
  // one rectangle whose corners each have their own spot on the picture (top left, bottom left, top right, bottom right)
  function quad8(tex, add, clip, x, y, w, h, c, r, g, b, a) {
    if (tex !== curTex || add !== curAdd || clip !== curClip || nq >= MAXQ) { flush(); curTex = tex; curAdd = add; curClip = clip; }
    const pr = r * a, pg = g * a, pb = b * a, pa = add ? 0 : a;
    const uv = [[c[0], c[1]], [c[4], c[5]], [c[2], c[3]], [c[6], c[7]]];     // in the order the points below go
    const P = [[x, y], [x + w, y], [x, y + h], [x + w, y + h]];
    let o = nq * 48;
    for (const k of [0, 1, 2, 1, 3, 2]) {
      data[o++] = P[k][0]; data[o++] = P[k][1]; data[o++] = uv[k][0]; data[o++] = uv[k][1];
      data[o++] = pr; data[o++] = pg; data[o++] = pb; data[o++] = pa;
    }
    nq++;
  }
  function quad(tex, add, clip, x, y, w, h, u0, u1, v0, v1, r, g, b, a, rot) {
    if (tex !== curTex || add !== curAdd || clip !== curClip || nq >= MAXQ) { flush(); curTex = tex; curAdd = add; curClip = clip; }
    const pr = r * a, pg = g * a, pb = b * a, pa = add ? 0 : a;
    let uv;
    if (rot) {
      // WoW turns the picture inside its box, anticlockwise
      const cu = (u0 + u1) / 2, cv = (v0 + v1) / 2, du = u1 - u0, dv = v1 - v0, cs = Math.cos(-rot), sn = Math.sin(-rot);
      uv = [[-0.5, 0.5], [0.5, 0.5], [-0.5, -0.5], [0.5, -0.5]].map(([dx, dy]) => [cu + (dx * cs - dy * sn) * du, cv - (dx * sn + dy * cs) * dv]);
    } else uv = [[u0, v0], [u1, v0], [u0, v1], [u1, v1]];
    const P = [[x, y], [x + w, y], [x, y + h], [x + w, y + h]];
    let o = nq * 48;
    for (const k of [0, 1, 2, 1, 3, 2]) {
      data[o++] = P[k][0]; data[o++] = P[k][1]; data[o++] = uv[k][0]; data[o++] = uv[k][1];
      data[o++] = pr; data[o++] = pg; data[o++] = pb; data[o++] = pa;
    }
    nq++;
  }

  function draw(list) {
    gl.viewport(0, 0, canvas.width, canvas.height);
    gl.uniform2f(uSize, canvas.width, canvas.height);
    gl.clearColor(0.03, 0.03, 0.05, 1); gl.clear(gl.COLOR_BUFFER_BIT);
    curTex = null; curClip = 0; clips.length = 1;
    const f = list.split("\t");
    let i = 0;
    const N = () => +f[i++];
    while (i < f.length) {
      const k = f[i++];
      if (k === "T") {
        const x = N(), y = N(), w = N(), h = N(), id = N(), u0 = N(), u1 = N(), v0 = N(), v1 = N(), r = N(), g = N(), b = N(), a = N(), add = N(), rot = N(), clip = N();
        const fl = files[id];
        if (fl && a > 0) quad(fl.tex, add === 1, clip, x, y, w, h, u0, u1, v0, v1, r, g, b, a, rot);
      } else if (k === "Q") {
        const x = N(), y = N(), w = N(), h = N(), id = N(), c = [N(), N(), N(), N(), N(), N(), N(), N()];
        const r = N(), g = N(), b = N(), a = N(), add = N(), wrap = N(), clip = N();
        const fl = files[id];
        if (fl && a > 0) {
          if (wrap === 1 && fl.wrapped !== fl.tex) {       // the picture repeats (the floor's stones)
            flush(); gl.bindTexture(gl.TEXTURE_2D, fl.tex);
            gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.REPEAT); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.REPEAT);
            fl.wrapped = fl.tex; curTex = null;
          }
          quad8(fl.tex, add === 1, clip, x, y, w, h, c, r, g, b, a);
        }
      } else if (k === "C") {
        const x = N(), y = N(), w = N(), h = N(), r = N(), g = N(), b = N(), a = N(), add = N(), rot = N(), clip = N();
        if (a > 0) quad(white, add === 1, clip, x, y, w, h, 0, 1, 0, 1, r, g, b, a, 0);
      } else if (k === "S") {
        const x = N(), y = N(), w = N(), h = N(), size = N(), r = N(), g = N(), b = N(), a = N(), outline = N(), jh = f[i++], jv = f[i++], nowrap = N(), clip = N(), str = f[i++];
        if (a > 0 && size > 0) {
          const t = textTexture(str, Math.max(6, Math.round(size)), r, g, b, outline === 1, w, nowrap === 1, jh);
          let tx = jh === "LEFT" ? x - t.pad : jh === "RIGHT" ? x + w - t.w + t.pad : x + w / 2 - t.w / 2;
          let ty = jv === "TOP" ? y - t.pad : jv === "BOTTOM" ? y + h - t.h + t.pad : y + h / 2 - t.h / 2;
          quad(t.tex, false, clip, Math.round(tx), Math.round(ty), t.w, t.h, 0, 1, 0, 1, 1, 1, 1, a, 0);
        }
      } else if (k === "K") {
        const id = N(); clips[id] = [N(), N(), N(), N()];
      } else if (k === "P") {
        const id = N(); loadFile(id, f[i++]);
      } else if (k === "A") {
        const kind = f[i++], file = f[i++], vol = N();
        if (kind === "sound") playSound(file, vol); else playMusic(file, vol);
      } else break;
    }
    flush();
  }

  // ------------------------------------------------------------ sound
  let ac, master;
  const buffers = new Map();
  function audio() {
    if (!ac) { ac = new AudioContext(); master = ac.createGain(); master.connect(ac.destination); }
    if (ac.state === "suspended") ac.resume();
    return ac;
  }
  // WoW's own sounds and music, by file number, from wago.tools (a public copy of WoW's files);
  // the app's web view keeps what it fetched for a while
  const WOWFILE = id => "https://wago.tools/api/casc/" + id + "?download";
  // WoW's sound numbers the arcade uses, and the file each one plays
  const KIT = { 856: 567407, 1210: 567551, 3175: 567416, 3337: 569009, 847: 567459, 857: 567407, 888: 569593,
    1183: 567543, 1203: 567570, 120: 567428, 878: 567439, 416: 556000 };
  async function playSound(file, vol) {
    if (!vol) return;
    let url, standin, fid = /^fid:(\d+)$/.exec(file);
    if (fid) url = WOWFILE(fid[1]);
    else if (/^\d+$/.test(file)) { standin = STANDIN[file]; if (!KIT[file]) { if (standin) standin(audio(), vol); return; } url = WOWFILE(KIT[file]); }
    else url = urlFor(file);
    if (!url) return;
    const a = audio();
    let b = buffers.get(url);
    if (!b) {
      b = fetch(url).then(r => { if (!r.ok) throw new Error(r.status); return r.arrayBuffer(); }).then(x => a.decodeAudioData(x)).catch(() => null);
      buffers.set(url, b);
    }
    const buf = await b;
    if (!buf) {
      if (standin) standin(a, vol);
      else if (fid && lua) lua.doStringSync("WOW.offline = true");      // no internet: the game falls back to its own sounds
      return;
    }
    const src = a.createBufferSource(), g = a.createGain();
    g.gain.value = vol; src.buffer = buf; src.connect(g); g.connect(master); src.start();
  }
  let music;
  const songs = new Map();
  function playMusic(file, vol) {
    if (music) { music.pause(); music = null; }
    const fid = file && /^fid:(\d+)$/.exec(file);
    const url = fid ? WOWFILE(fid[1]) : file && urlFor(file);
    if (!url || !vol) return;
    const el = music = new Audio(); el.loop = true; el.volume = Math.min(1, vol);
    if (!fid) { el.src = url; el.play().catch(() => {}); return; }
    // the copy site calls it a download: fetch it and say it's music
    let got = songs.get(url);
    if (!got) { got = fetch(url).then(r => { if (!r.ok) throw new Error(r.status); return r.blob(); }).then(b => URL.createObjectURL(new Blob([b], { type: "audio/mpeg" }))).catch(() => null); songs.set(url, got); }
    got.then(u => { if (u && music === el) { el.src = u; el.play().catch(() => {}); } });
  }
  // short stand-ins for the WoW sounds the arcade's menus ask for (by WoW's sound number)
  function tone(a, vol, freqs, len, type, slide) {
    const t = a.currentTime, g = a.createGain();
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.25 * vol, t + 0.01); g.gain.exponentialRampToValueAtTime(0.0001, t + len);
    g.connect(master);
    freqs.forEach((fq, k) => {
      const o = a.createOscillator(); o.type = type || "square";
      o.frequency.setValueAtTime(fq, t + k * len / freqs.length);
      if (slide) o.frequency.exponentialRampToValueAtTime(slide, t + len);
      o.connect(g); o.start(t + k * len / freqs.length); o.stop(t + len);
    });
  }
  function noise(a, vol, len, low) {
    const n = a.sampleRate * len, b = a.createBuffer(1, n, a.sampleRate), d = b.getChannelData(0);
    for (let k = 0; k < n; k++) d[k] = (Math.random() * 2 - 1) * (1 - k / n);
    const s = a.createBufferSource(), f = a.createBiquadFilter(), g = a.createGain();
    f.type = "lowpass"; f.frequency.value = low || 1200; g.gain.value = 0.5 * vol;
    s.buffer = b; s.connect(f); f.connect(g); g.connect(master); s.start();
  }
  const STANDIN = {
    856: (a, v) => tone(a, v, [660, 880], 0.12),               // pick
    857: (a, v) => tone(a, v, [440, 554, 660, 880], 0.35),     // start
    847: (a, v) => tone(a, v, [392, 330, 262], 0.6, "triangle"),   // game over
    1210: (a, v) => tone(a, v, [880], 0.08, "square", 1320),   // eat
    3175: (a, v) => noise(a, v, 0.5, 700),                     // boom
    3337: (a, v) => tone(a, v, [1200], 0.1, "sawtooth", 300),  // shoot
    888: (a, v) => tone(a, v, [523, 659, 784, 1047], 0.4, "triangle"),  // extra life
    1183: (a, v) => tone(a, v, [520], 0.06),                   // block
    1203: (a, v) => noise(a, v, 0.15, 2500),                   // crack
    120: (a, v) => tone(a, v, [988, 1319], 0.18, "triangle"),  // coin
    878: (a, v) => tone(a, v, [523, 784, 1047], 0.45, "triangle"),  // quest
    416: (a, v) => playSound("Interface\\AddOns\\MilkSuite_Arcade\\Media\\Murloc\\mrgl.mp3", v),   // murloc
  };

  // ------------------------------------------------------------ size, keys, mouse
  function resize() {
    if (!canvas || !L.resize) return;
    const dpr = window.devicePixelRatio || 1;
    const w = Math.max(1, Math.round(canvas.clientWidth * dpr)), h = Math.max(1, Math.round(canvas.clientHeight * dpr));
    if (canvas.width !== w || canvas.height !== h) { canvas.width = w; canvas.height = h; }
    const px = h / UI_H;
    L.resize(w / px, UI_H, px);
  }
  const KEYS = { ArrowUp: "UP", ArrowDown: "DOWN", ArrowLeft: "LEFT", ArrowRight: "RIGHT", " ": "SPACE", Escape: "ESCAPE", Enter: "ENTER", Tab: "TAB", Backspace: "BACKSPACE" };
  function keyName(e) {
    if (e.code === "ShiftLeft") return "LSHIFT";
    if (e.code === "ShiftRight") return "RSHIFT";
    if (e.code === "ControlLeft" || e.code === "ControlRight") return "LCTRL";
    if (KEYS[e.key]) return KEYS[e.key];
    if (/^Digit\d$/.test(e.code)) return e.code.slice(5);
    if (/^Key[A-Z]$/.test(e.code)) return e.code.slice(3);
    if (e.key.length === 1) return e.key.toUpperCase();
    return null;
  }
  function pos(e) { const r = canvas.getBoundingClientRect(), d = canvas.width / r.width; return [(e.clientX - r.left) * d, (e.clientY - r.top) * d]; }
  function hookInput() {
    canvas.tabIndex = 0;
    // Esc: the browser spends it on letting go of a locked pointer, so that pauses the game (the
    // settings show); Esc while paused plays on, rather than closing the arcade as it would in WoW
    document.addEventListener("pointerlockchange", () => {
      if (document.pointerLockElement === canvas || releasing) { releasing = false; return; }
      escAt = performance.now();
      if (loopOn) lua.doStringSync('if MilkSuite_Arcade.State() == "play" then MilkSuite_Arcade.Pause() end');
    });
    const key = down => e => {
      if (!loopOn) return;
      const k = keyName(e);
      if (!k) return;
      if (k === "ESCAPE") {
        e.preventDefault();
        if (!down || performance.now() - escAt < 400) return;     // the same press that let go of the pointer
        if (lua.doStringSync('return MilkSuite_Arcade.State()') === "pause") { lua.doStringSync("MilkSuite_Arcade.Resume()"); return; }
      }
      if (e.repeat) { e.preventDefault(); return; }
      L.key(down, k);
      if (/^(UP|DOWN|LEFT|RIGHT|SPACE|TAB|BACKSPACE)$/.test(k)) e.preventDefault();
    };
    canvas.addEventListener("keydown", key(true));
    canvas.addEventListener("keyup", key(false));
    // while the pointer is locked, clicks land where it was locked and moves only turn
    const locked = () => document.pointerLockElement === canvas;
    canvas.addEventListener("mousemove", e => {
      if (!loopOn) return;
      if (locked()) { lookDX += e.movementX; return; }
      const [x, y] = lastPos = pos(e); L.mouse("move", x, y, e.button);
    });
    canvas.addEventListener("mousedown", e => {
      canvas.focus(); audio();
      if (loopOn) { const [x, y] = locked() ? lockAt : (lastPos = pos(e)); L.mouse("down", x, y, e.button); }
      e.preventDefault();
    });
    window.addEventListener("mouseup", e => {
      if (!loopOn) return;
      const [x, y] = locked() ? lockAt : pos(e); L.mouse("up", x, y, e.button);
    });
    canvas.addEventListener("contextmenu", e => e.preventDefault());
    canvas.addEventListener("blur", () => { if (loopOn) for (const k of ["UP", "DOWN", "LEFT", "RIGHT", "Q", "E", "SPACE", "LSHIFT"]) L.key(false, k); });
    new ResizeObserver(resize).observe(canvas);
  }

  // ------------------------------------------------------------ the loop
  let releasing = false, escAt = -1e9;
  let saveAt = 0, onClosed, lookDX = 0, lookFrame = -99, lastPos = [0, 0], lockAt = [0, 0], mode = "";
  function tick(t) {
    if (!loopOn) return;
    requestAnimationFrame(tick);
    const dt = Math.min(0.05, Math.max(0, (t - last) / 1000 || 0));
    last = t; frameNo++;
    draw(L.frame(dt));
    if (frameNo % 60 === 0) {
      const err = L.errors();
      if (err) status("The game hit a problem: " + err.split("\n")[0]);
      forgetOldText();
    }
    if (t > saveAt) { saveAt = t + 2000; save(); }
    if (frameNo % 15 === 0 && !L.shown() && onClosed) onClosed();
    // the game stopped asking for the mouse (paused, over, M pressed): give the pointer back
    if (frameNo - lookFrame > 3 && document.pointerLockElement === canvas) { releasing = true; document.exitPointerLock(); }
    const m = L.mode();
    if (m !== mode) { mode = m; if (opt.onMode) opt.onMode(m); }
  }

  Games.start = async function (o) {
    opt = o; canvas = o.canvas; onClosed = o.onClosed;
    wowFiles = (o.files || []).map(f => ({ key: f.key, text: f.text }));
    wowRunning = !!o.wowRunning;
    initGL();
    await boot();
    hookInput();
    Games.resume();
  };
  Games.setWow = function (list, running) {
    wowRunning = !!running;
    if (list) wowFiles = list.map(f => ({ key: f.key, text: f.text }));
    if (lua) sync();
  };
  Games.pause = function () {
    if (!loopOn) return;
    if (Games.inCoop()) return;          // friends are playing: the game goes on
    loopOn = false;
    try { lua.doStringSync("if MilkSuite_Arcade.Pause then MilkSuite_Arcade.Pause() end"); } catch (e) { }
    save();
    if (music) music.pause();
  };
  Games.resume = function () {
    if (loopOn || !lua) return;
    loopOn = true; last = performance.now();
    requestAnimationFrame(tick);
    canvas.focus();
  };
  Games.open = function () { if (lua) { lua.doStringSync("if not HOST_Shown() then MilkSuite_Arcade.Toggle() end"); Games.resume(); } };
  Games.save = save;
  Games.setName = function (name, realm) {
    if (!lua) return;
    lua.global.set("__name", name || "You"); lua.global.set("__realm", realm || "");
    lua.doStringSync("WOW.name, WOW.realm = __name, __realm");
  };
  // ------------------------------------------------------------ playing together
  // The app carries the lines between computers; here they go in and out of the game.
  let netSend = null;
  Games.coop = function (host, myId, roster, send) {
    if (!lua) return false;
    netSend = send;
    lua.global.set("__netSend", (to, text) => { if (netSend) netSend(String(to), String(text)); });
    lua.global.set("__coopHost", !!host); lua.global.set("__coopMe", String(myId)); lua.global.set("__coopRoster", String(roster));
    const ok = lua.doStringSync(`
      local g = __A.games.murloc
      if not g or not g.Coop then return false end
      if not HOST_Shown() then __A.Toggle() end
      if not g.Coop(__coopHost, __coopMe, __coopRoster, function(to, text) __netSend(to, text) end) then return false end
      __A.Play("murloc")
      return true`);
    Games.resume();
    return !!ok;
  };
  Games.netIn = function (from, text) {
    if (!lua) return;
    lua.global.set("__netFrom", String(from)); lua.global.set("__netText", String(text));
    try { lua.doStringSync("local g = __A.games.murloc if g and g.NetIn then g.NetIn(__netFrom, __netText) end"); } catch (e) { status("Co-op: " + (e && e.message || e)); }
  };
  Games.netGone = function (id) {
    if (!lua) return;
    lua.global.set("__netFrom", String(id));
    try { lua.doStringSync("local g = __A.games.murloc if g and g.NetGone then g.NetGone(__netFrom) end"); } catch (e) { }
  };
  Games.inCoop = () => !!lua && !!lua.doStringSync("local g = __A.games.murloc return g and g.InCoop and g.InCoop() or false");
  Games.running = () => !!lua;
  // for checks: the Lua engine
  Games._lua = () => lua;
  Games._files = () => files.map((f, i) => i + ":" + (f ? "ok" : "none"));
})();

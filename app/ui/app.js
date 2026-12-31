// MilkSuite app page. Talks to the app through WebView2 messages:
//   page -> app: { cmd: "...", ... }        app -> page: { type: "...", ... }
"use strict";
const host = window.chrome && window.chrome.webview;
const $ = (s, el = document) => el.querySelector(s);
const $$ = (s, el = document) => [...el.querySelectorAll(s)];
function send(cmd, extra) { const m = Object.assign({ cmd }, extra || {}); if (host) host.postMessage(m); else demoHandle(m); }

// ------------------------------------------------------------ pages and banners
const SCENES = {
  icecrown: { bg: "banner_icecrown.gif", cast: [] },
  molten:   { bg: "banner_molten.gif", cast: [["char_ragnaros.webp", 306, -96]], front: "banner_molten_front.webp" },
  coast:    { bg: "banner_coast.gif", cast: [["char_murloc.webp", 190, 6], ["char_goblin.webp", 600, 4]] },
};
const PAGES = {
  log:     { title: "Log", sub: "Everything MilkSuite noticed in game, collected from WoW's saved files.", scene: "icecrown" },
  parts:   { title: "Parts", sub: "Choose which MilkSuite addons you want in the game.", scene: "molten" },
  games:   { title: "Games", sub: "The MilkSuite arcade, outside WoW.", scene: "coast" },
  mini:    { title: "Mini screen", sub: "Your bags, gold or minimap on a small second monitor.", scene: "coast" },
  dock:    { title: "Stream Dock", sub: "Your gold, XP and game keys on a Stream Dock (N4).", scene: "coast" },
  meme:    { title: "MemeBoard", sub: "Turn any sound, video or picture into one MemeBoard can play.", scene: "coast" },
  backups: { title: "Backups", sub: "Copies of your saved data and of every addon version you had.", scene: "icecrown" },
  updates: { title: "Updates", sub: "Install or update MilkSuite and other addons.", scene: "molten" },
};
let page = "log", sceneName = null;

function showScene(name) {
  if (name === sceneName) return;
  sceneName = name;
  const sc = SCENES[name];
  $("#scene").style.backgroundImage = `url(img/${sc.bg})`;
  const cast = $("#cast");
  cast.innerHTML = "";
  for (const [file, x, bottom] of sc.cast) {
    const img = new Image();
    img.src = "img/" + file;
    img.dataset.x = x; img.dataset.b = bottom;
    cast.appendChild(img);
  }
  if (sc.front) {
    const f = new Image(); f.src = "img/" + sc.front; f.dataset.x = 0; f.dataset.b = 0; f.dataset.full = 1;
    cast.appendChild(f);
  }
  cast.querySelectorAll("img").forEach(i => i.addEventListener("load", layoutBanner));
  layoutBanner();
}

// The scene stretches to the banner's width; characters keep their shape and
// are scaled by the banner's height.
function layoutBanner() {
  const b = $("#banner"), w = b.clientWidth;
  const h = Math.max(170, Math.min(250, Math.round(w / 4)));
  b.style.setProperty("--bh", h + "px");
  b.classList.toggle("narrow", w < 820);
  const st = $("#stage");
  st.style.width = w + "px"; st.style.height = h + "px"; st.style.transform = "none";
  const k = h / 240;
  const cast = [];
  for (const img of $$("#cast img")) {
    if (!img.naturalWidth) continue;
    if (img.dataset.full) { img.style.left = "0"; img.style.width = w + "px"; img.style.height = Math.round(img.naturalHeight * k) + "px"; img.style.bottom = "0"; continue; }
    const cw = Math.round(img.naturalWidth * k);
    img.style.width = cw + "px";
    img.style.height = Math.round(img.naturalHeight * k) + "px";
    img.style.bottom = Math.round(img.dataset.b * k) + "px";
    cast.push({ img, cw, x: img.dataset.x / 960 * w });
  }
  if (!cast.length) return;
  // In a narrow window, keep the characters out from under the title:
  // slide them right, and bunch them up if they still don't fit.
  const t = $("#banner .title");
  const first = Math.min(...cast.map(c => c.x));
  const last = cast.reduce((a, c) => (c.x > a.x ? c : a));
  const span = last.x - first;
  // never so far right that a character falls off the edge
  const from = Math.min(t.offsetLeft + t.offsetWidth - Math.min(...cast.map(c => c.cw)) * 0.2, w - span * 0.35 - last.cw * 0.9);
  if (first < from) {
    const room = w - last.cw * 0.9 - from;
    const f = span > 0 ? Math.max(0.35, Math.min(1, room / span)) : 1;
    for (const c of cast) c.x = from + (c.x - first) * f;
  }
  for (const c of cast) c.img.style.left = Math.round(c.x) + "px";
}
window.addEventListener("resize", layoutBanner);

function showPage(name) {
  page = name;
  $$("#nav button").forEach(b => b.classList.toggle("on", b.dataset.page === name));
  $$(".page").forEach(p => p.classList.toggle("on", p.id === "page-" + name));
  const p = PAGES[name];
  $("#pageTitle").textContent = p.title;
  $("#pageSub").textContent = p.sub;
  showScene(p.scene);
  $("#bannerAct").innerHTML = "";
  if (name === "log") bannerButton("Refresh", () => send("refresh"));
  if (name === "parts") bannerButton("Refresh", () => send("parts"));
  document.querySelector("main").classList.toggle("games-on", name === "games");
  gamesPage(name === "games");
  send("page", { name });
}
function bannerButton(text, fn) {
  const b = document.createElement("button"); b.className = "btn"; b.textContent = text; b.onclick = fn;
  $("#bannerAct").appendChild(b);
}
$$("#nav button").forEach(b => b.addEventListener("click", () => showPage(b.dataset.page)));

// ------------------------------------------------------------ buttons and menus
document.addEventListener("click", e => {
  const b = e.target.closest("[data-cmd]");
  if (b) { send(b.dataset.cmd, Object.assign({}, b.dataset)); closeMenus(); return; }
  const m = e.target.closest(".menu");
  if (m && e.target.closest(".menu > .btn")) { const open = m.classList.contains("open"); closeMenus(); m.classList.toggle("open", !open); return; }
  if (!m) closeMenus();
});
function closeMenus() { $$(".menu.open").forEach(m => m.classList.remove("open")); }
document.addEventListener("keydown", e => { if (e.key === "Escape") { closeMenus(); hideDetail(); } });

// ------------------------------------------------------------ log
let rows = [], selected = -1;
$("#filter").addEventListener("change", e => send("filter", { value: +e.target.value }));
let searchTimer;
$("#search").addEventListener("input", e => { clearTimeout(searchTimer); searchTimer = setTimeout(() => send("search", { value: e.target.value }), 200); });
$("#notify").addEventListener("change", e => send("notify", { on: e.target.checked }));

function esc(s) { return String(s == null ? "" : s).replace(/[&<>"]/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]); }
function renderLog(msg) {
  rows = msg.rows || [];
  const body = $("#logBody");
  const html = [];
  for (let i = 0; i < rows.length; i++) {
    const r = rows[i];
    html.push(`<tr data-i="${i}" class="${r.kind || ""}${i === selected ? " sel" : ""}"><td>${esc(r.time)}</td><td>${esc(r.ch)}</td><td>${esc(r.level)}</td><td>${esc(r.source)}</td><td>${esc(r.msg)}</td><td>${esc(r.rep)}</td></tr>`);
  }
  body.innerHTML = html.join("");
  $("#logEmpty").hidden = rows.length > 0 || msg.total > 0;
  if (msg.total > 0 && rows.length === 0) { $("#logEmpty").hidden = false; $("#logEmpty").innerHTML = "<b>Nothing matches.</b><p>Change Show or clear the search.</p>"; }
  if (msg.atTop) $("#logWrap").scrollTop = 0;
}
$("#logBody").addEventListener("click", e => {
  const tr = e.target.closest("tr"); if (!tr) return;
  selected = +tr.dataset.i;
  $$("#logBody tr.sel").forEach(t => t.classList.remove("sel")); tr.classList.add("sel");
  send("details", { index: rows[selected].id });
});
function hideDetail() { $("#detail").hidden = true; }
$("#closeDetail").onclick = hideDetail;
$("#copyDetail").onclick = () => send("copyText", { text: $("#detailText").textContent });

// ------------------------------------------------------------ parts
const ICON = { MilkSuite: "core", MilkSuite_Threat: "threat", MilkSuite_Buffer: "buffer", MilkSuite_Manager: "manager",
  MilkSuite_Journey: "journey", MilkSuite_MemeBoard: "meme", MilkSuite_GoldTrail: "gold", MilkSuite_Whatsit: "whatsit",
  MilkSuite_FrameTune: "frametune", MilkSuite_BagSort: "bagsort", MilkSuite_Journal: "journal", MilkSuite_Finder: "finder", MilkSuite_Emotes: "emotes" };
let parts = [];
function renderParts(msg) {
  parts = msg.list || [];
  const el = $("#parts");
  el.innerHTML = "";
  for (const p of parts) {
    const d = document.createElement("div");
    d.className = "part" + (p.core ? " core" : "") + (p.on ? "" : " off");
    const where = p.installedIn && p.installedIn.length ? "In your AddOns" + (msg.many ? ": " + p.installedIn.join(", ") : "") : "Not in your AddOns";
    d.innerHTML = `<img src="img/icon_${ICON[p.folder] || "core"}.png" alt="">
      <div class="txt"><b>${esc(p.name)}</b><span>${esc(p.about)}</span><em class="${p.installedIn && p.installedIn.length ? "" : "no"}">${esc(p.core ? "Always installed" : where)}</em></div>
      ${p.core ? "" : `<label class="toggle"><input type="checkbox" ${p.on ? "checked" : ""}><i></i></label>`}`;
    if (!p.core) {
      const box = d.querySelector("input");
      const flip = v => { p.on = v; box.checked = v; d.classList.toggle("off", !v); updatePartsNote(); };
      d.addEventListener("click", e => { if (e.target.closest(".toggle")) return; flip(!p.on); });
      box.addEventListener("change", () => flip(box.checked));
    }
    el.appendChild(d);
  }
  $("#applyParts").disabled = !msg.canInstall;
  $("#applyParts").title = msg.canInstall ? "" : (msg.why || "");
  updatePartsNote();
}
function updatePartsNote() {
  const on = parts.filter(p => p.on).length;
  $("#partsNote").textContent = `${on} of ${parts.length} parts chosen.`;
}
$("#allParts").onclick = () => { parts.forEach(p => p.on = true); renderParts({ list: parts, canInstall: !$("#applyParts").disabled }); };
$("#applyParts").onclick = () => send("applyParts", { skipped: parts.filter(p => !p.on && !p.core).map(p => p.folder) });

// ------------------------------------------------------------ drop a .zip on the window
let dragDepth = 0;
window.addEventListener("dragenter", e => { e.preventDefault(); dragDepth++; document.body.classList.add("dragging"); });
window.addEventListener("dragleave", () => { if (--dragDepth <= 0) { dragDepth = 0; document.body.classList.remove("dragging"); } });
window.addEventListener("dragover", e => e.preventDefault());
window.addEventListener("drop", e => {
  e.preventDefault(); dragDepth = 0; document.body.classList.remove("dragging");
  if (page === "meme") return;   // the converter takes its own drops
  const files = [...(e.dataTransfer.files || [])];
  if (files.length && host && host.postMessageWithAdditionalObjects) host.postMessageWithAdditionalObjects({ cmd: "drop" }, files);
});

// ------------------------------------------------------------ messages from the app
function onMessage(msg) {
  switch (msg.type) {
    case "init":
      $("#ver").textContent = "v" + msg.version;
      $("#tbSub").textContent = "v" + msg.version;
      $("#filter").value = String(msg.filter || 0);
      $("#notify").checked = !!msg.notify;
      break;
    case "log": renderLog(msg); break;
    case "details": $("#detailText").textContent = msg.text; $("#detail").hidden = false; break;
    case "status": $("#status").textContent = msg.text; break;
    case "counts": $("#counts").textContent = msg.text; break;
    case "watch": $("#watch").textContent = msg.text; break;
    case "parts": renderParts(msg); break;
    case "converter":
      if (msg.url && $("#conv").src !== msg.url) $("#conv").src = msg.url;
      $("#convEmpty").hidden = !!msg.url;
      if (!msg.url) $("#convEmpty").innerHTML = "<b>" + esc(msg.error || "The converter isn't running.") + "</b>";
      break;
    case "installs":
      $("#installs").textContent = msg.text;
      $("#bundledBtn").hidden = !msg.bundled;
      if (msg.app) {
        $("#appInfo").textContent = "Version " + msg.app + (msg.installed ? ", installed on this PC" : ", running from " + "its download folder") +
          (msg.privateCopy ? " (a private copy: it updates by zip)" : "");
        $("#appInstallBtn").hidden = !!msg.installed;
      }
      if (msg.bundled) $("#bundledBtn").textContent = "Install the addons that came with this app (" + msg.bundled + ")";
      break;
    case "data": $("#dataStat").textContent = msg.text; break;
    case "page": showPage(msg.name); break;
    case "mini": renderMini(msg); break;
    case "dock": renderDock(msg); break;
    case "miniShot": miniShot(msg); break;
    case "games": gamesStart(msg); break;
    case "gamesWow": if (window.Games && Games.running()) Games.setWow(msg.files, msg.running); break;
    case "coop": coopState(msg); break;
    case "coopRoster": coopRoster(msg.roster); break;
    case "coopAddress": coopAddress(msg); break;
    case "coopLine": coopLine(msg.from, msg.text); break;
    case "coopGone": coopGone(msg.id); break;
    case "coopNote": coopNote(msg.text); break;
    case "win": $("#tbMax").innerHTML = msg.max ? "&#10697;" : "&#9634;"; $("#tbMax").title = msg.max ? "Restore" : "Maximise"; break;
  }
}
if (host) host.addEventListener("message", e => onMessage(e.data));

// ------------------------------------------------------------ Games
// The arcade runs in the page (games/games.js). The app gives it the arcade's files, the
// app's saved scores and WoW's saved files; scores go back to the app, and into WoW's files
// while WoW is closed.
let gamesState = "off";   // off, asked, running, failed
function gamesPage(on) {
  if (!window.Games) return;
  if (!on) { document.body.classList.remove("games-full"); Games.pause(); return; }
  if (gamesState === "off") { gamesState = "asked"; send("gamesOpen"); }
  else if (gamesState === "running") Games.resume();
}
async function gamesStart(msg) {
  const note = $("#gamesMsg");
  if (msg.error) { note.textContent = msg.error; gamesState = "failed"; return; }
  $("#gamesName").value = msg.name + (msg.realm ? "-" + msg.realm : "");
  try {
    await Games.start({
      canvas: $("#gameCanvas"), base: msg.base, app: msg.app, files: msg.files, wowRunning: msg.wowRunning,
      name: msg.name, realm: msg.realm,
      onSave: text => send("gamesSave", { text }),
      onWrite: list => send("gamesWrite", { keys: list.map(f => f.key), texts: list.map(f => f.text) }),
      onStatus: text => $("#status").textContent = text,
      onClosed: () => { $("#gamesOpen").hidden = false; },
      // a game picked: it takes the whole window; back at the arcade's menu, the app comes back
      onMode: m => document.body.classList.toggle("games-full", m === "game" && page === "games"),
    });
    note.textContent = "";
    gamesState = "running";
    if (page !== "games") Games.pause();
    if (coop.pendingGo) { const go = coop.pendingGo; coop.pendingGo = null; coopGo(go); }
  } catch (e) {
    gamesState = "failed";
    note.textContent = "The arcade couldn't start: " + (e && e.message || e);
  }
}
$("#gamesOpen").addEventListener("click", () => { $("#gamesOpen").hidden = true; Games.open(); });
$("#gamesName").addEventListener("change", () => {
  const v = $("#gamesName").value.trim();
  send("gamesName", { name: v });
  if (window.Games && Games.running()) { const i = v.indexOf("-"); Games.setName(i < 0 ? v : v.slice(0, i), i < 0 ? "" : v.slice(i + 1)); }
});

// ------------------------------------------------------------ playing together
// The app links the computers (one hosts, up to three join) and carries lines of text; the game
// in each page does the rest. "go|<roster>" from the host starts Murloc Massacre for everyone.
const coop = { state: "off", id: null, roster: "", pendingGo: null };
function coopName() { const v = $("#gamesName").value.trim(); const i = v.indexOf("-"); return (i < 0 ? v : v.slice(0, i)) || "Friend"; }
function coopNote(text, bad) { const n = $("#coopNote"); n.textContent = text || ""; n.classList.toggle("bad", !!bad); }
function coopSend(to, text) { send("coopSend", { to, text }); }
function coopState(msg) {
  coop.state = msg.state;
  if (msg.id) coop.id = msg.id;
  $("#coopOff").hidden = !(msg.state === "off" || msg.state === "joining");
  $("#coopOn").hidden = !$("#coopOff").hidden;
  $("#coopHost").disabled = $("#coopJoin").disabled = msg.state === "joining";
  if (msg.state === "off") { coop.id = null; coopNote(msg.error || "", !!msg.error); }
  if (msg.state === "joining") coopNote("Connecting...");
  if (msg.state === "hosting") {
    const lan = (msg.lan || []).map(a => `<div class="coop-addr">Same house: <code>${esc(a)}</code></div>`).join("");
    $("#coopWhere").innerHTML = `${lan}<div class="coop-addr" id="coopFar">Friends elsewhere: <button class="btn small" id="coopOutside">Let friends elsewhere join</button>`
      + `<div class="muted">This asks your router to let them in while you host, and looks up your internet address for them to type. It's closed again when you leave.</div></div>`;
    $("#coopOutside").addEventListener("click", () => {
      $("#coopFar").innerHTML = `Friends elsewhere: <code id="coopNet">finding your address...</code><button class="btn small" id="coopCopy">Copy</button>`;
      $("#coopCopy").addEventListener("click", () => send("copyText", { text: $("#coopNet").textContent }));
      send("coopOutside", {});
    });
    coopNote("Waiting for friends. Windows may ask to let MilkSuite Log through the firewall: say Allow.");
  }
  if (msg.state === "joined") {
    $("#coopWhere").innerHTML = `<div>You're in <b>${esc(msg.host || "the host")}</b>'s game.</div>`;
    coopNote("Waiting for the host to start. Have the arcade open on this tab.");
    if (window.Games && !Games.running()) gamesPage(true);
  }
  if (msg.roster) coopRoster(msg.roster);
  $("#coopStart").hidden = msg.state !== "hosting";
}
function coopRoster(roster) {
  coop.roster = roster || "";
  const list = coop.roster.split("\n").filter(Boolean).map(l => { const i = l.indexOf("="); return { id: l.slice(0, i), name: l.slice(i + 1) }; });
  $("#coopList").innerHTML = list.map(p => `<div>${p.id === "h" ? "&#9733; " : "&bull; "}${esc(p.name)}${p.id === coop.id ? " <span class='muted'>(you)</span>" : ""}</div>`).join("");
  $("#coopStart").disabled = list.length < 2;
}
function coopAddress(msg) {
  const net = $("#coopNet");
  if (!net) return;
  net.textContent = msg.internet || "unknown";
  if (!msg.router) coopNote("Your router didn't open the way in by itself. Friends in the same house can join; for friends elsewhere, forward port 47815 (TCP) on your router to this computer.");
}
function coopGo(rosterTabs) {
  if (!window.Games || !Games.running()) { coop.pendingGo = rosterTabs; gamesPage(true); return; }
  showPage("games");
  const ok = Games.coop(coop.state === "hosting", coop.id, rosterTabs.replace(/\t/g, "\n"), coopSend);
  if (!ok) coopNote("The game couldn't start co-op.", true);
  else { $("#coop").hidden = true; coopNote(""); }
}
function coopLine(from, text) {
  if (coop.state === "joined" && from === "h" && text.startsWith("go|")) { coopGo(text.slice(3)); return; }
  if (window.Games && Games.running()) Games.netIn(from, text);
}
function coopGone(id) {
  if (window.Games && Games.running()) Games.netGone(id);
  if (id === "h" && coop.state === "joined") { coopState({ state: "off", error: "The host's game closed." }); $("#coop").hidden = false; }
}
$("#coopOpen").addEventListener("click", () => { $("#coop").hidden = !$("#coop").hidden; });
$("#coopClose").addEventListener("click", () => { $("#coop").hidden = true; });
$("#coopHost").addEventListener("click", () => send("coopHost", { name: coopName() }));
$("#coopJoin").addEventListener("click", () => {
  const a = $("#coopAddr").value.trim();
  if (!a) { coopNote("Type the host's address first.", true); return; }
  send("coopJoin", { address: a, name: coopName() });
});
$("#coopAddr").addEventListener("keydown", e => { if (e.key === "Enter") $("#coopJoin").click(); });
$("#coopLeave").addEventListener("click", () => send("coopLeave"));
$("#coopStart").addEventListener("click", () => {
  if (window.Games && Games.inCoop()) { coopNote("A game is already on."); return; }
  const tabs = coop.roster.split("\n").filter(Boolean).join("\t");
  coopSend("*", "go|" + tabs);
  coopGo(tabs);
});

// ------------------------------------------------------------ the window's own top bar
// The app draws no Windows title bar in this look: drag here to move the window,
// double-click to maximise, and the three buttons do what Windows' would.
$("#tbar").addEventListener("mousedown", e => { if (e.button === 0 && !e.target.closest("button")) send("winDrag"); });
$("#tbar").addEventListener("dblclick", e => { if (!e.target.closest("button")) send("winMax"); });
$("#tbMin").addEventListener("click", () => send("winMin"));
$("#tbMax").addEventListener("click", () => send("winMax"));
$("#tbClose").addEventListener("click", () => send("winClose"));

// ------------------------------------------------------------ mini screen
let mini = { screens: [] };
function renderMini(msg) {
  mini = msg;
  $("#miniOn").checked = !!msg.on;
  const el = $("#miniScreens");
  el.innerHTML = "";
  (msg.screens || []).forEach((sc, i) => {
    const row = document.createElement("label");
    row.className = "screen";
    row.innerHTML = `<input type="radio" name="miniScreen" ${sc.name === msg.screen ? "checked" : ""}>
      <b>Monitor ${i + 1}</b> <span>${sc.w} × ${sc.h}${sc.primary ? " (main)" : ""}</span>`;
    row.querySelector("input").addEventListener("change", () => { mini.screen = sc.name; send("miniSet", { on: $("#miniOn").checked, screen: sc.name }); });
    el.appendChild(row);
  });
  $("#miniStatus").textContent = !msg.on ? "Off." : msg.live ? "Live: reading the strip from WoW."
    : msg.wow === false ? "Not live: the app can't find WoW. Is it open, and not minimised?"
    : msg.wow === true ? "Not live: the app found WoW, but not the dots. In WoW, tick Send to the mini screen (/milk screen), use Windowed or Windowed (Fullscreen), and keep that corner uncovered."
    : "Not live: the strip isn't showing in WoW right now.";
  $("#miniMapNote").textContent = msg.map ? "Using the place you chose." : "Using the usual place (top right).";
  $("#miniShow").value = msg.show === "window" ? "window" : "full";
  $("#miniBags").value = msg.bags === "one" ? "one" : "all";
  $("#miniEvery").value = String([0, 5, 10, 30].includes(+msg.every) ? +msg.every : 0);
  $("#miniEvery").disabled = $("#miniBags").value !== "one";
}
function renderDock(dock) {
  $("#dockOn").checked = !!dock.on;
  $("#dockLive").textContent = !dock.on ? "" : dock.live ? "Live: reading the Stream Dock strip from WoW."
    : dock.wow ? "Not live: the app found WoW, but not the dots. In WoW, tick Send to the Stream Dock (/milk dock), use Windowed or Windowed (Fullscreen), and keep that corner uncovered."
    : "Not live: the app can't find WoW. Is it open, and not minimised?";
  $("#dockInstall").textContent = dock.installed ? "Reinstall the plugin" : "Install the plugin in VSD Craft";
  $("#dockStatus").textContent = dock.note || (!dock.craft ? "VSD Craft isn't installed on this PC (or hasn't been opened yet)."
    : !dock.installed ? "The plugin isn't installed yet." : dock.on ? "The plugin is installed." : "Installed. Turn on sharing to use it.");
  $("#dockBinds").textContent = dock.on && dock.binds ? "Game key buttons: " + dock.binds : "";
}
$("#dockOn").addEventListener("change", () => send("dockSet", { on: $("#dockOn").checked }));
$("#dockInstall").addEventListener("click", () => send("dockInstall"));
$("#miniOn").addEventListener("change", () => send("miniSet", { on: $("#miniOn").checked, screen: mini.screen }));
$("#miniIdentify").addEventListener("click", () => send("miniIdentify"));
$("#miniShow").addEventListener("change", () => { mini.show = $("#miniShow").value; send("miniSet", { show: mini.show }); });
function sendBags() {
  $("#miniEvery").disabled = $("#miniBags").value !== "one";
  mini.bags = $("#miniBags").value; mini.every = +$("#miniEvery").value;
  send("miniSet", { bags: mini.bags, every: mini.every });
}
$("#miniBags").addEventListener("change", sendBags);
$("#miniEvery").addEventListener("change", sendBags);
$("#miniMapAdjust").addEventListener("click", () => send("miniShot"));
$("#miniMapCancel").addEventListener("click", () => { $("#miniShotWrap").hidden = true; });
$("#miniMapReset").addEventListener("click", () => { send("miniSet", { map: null }); $("#miniShotWrap").hidden = true; });
let shotBox = null;   // [x, y, w, h] as parts of the picture
function miniShot(msg) {
  $("#miniShotWrap").hidden = false;
  const img = $("#miniShotImg");
  img.onload = () => {
    const W = img.clientWidth, H = img.clientHeight;
    shotBox = (msg.box || [0.8, 0.02, 0.18, 0.18 * W / H]).slice();
    $("#miniSize").value = Math.round(shotBox[2] * W);
    placeBox();
  };
  img.src = msg.src;
}
function placeBox() {
  const img = $("#miniShotImg"), W = img.clientWidth, H = img.clientHeight, b = $("#miniBox");
  shotBox[0] = Math.max(0, Math.min(1 - shotBox[2], shotBox[0]));
  shotBox[1] = Math.max(0, Math.min(1 - shotBox[3], shotBox[1]));
  Object.assign(b.style, { left: shotBox[0] * W + "px", top: shotBox[1] * H + "px", width: shotBox[2] * W + "px", height: shotBox[3] * H + "px" });
}
$("#miniSize").addEventListener("input", () => {
  const img = $("#miniShotImg"), W = img.clientWidth, H = img.clientHeight, px = +$("#miniSize").value;
  const cx = shotBox[0] + shotBox[2] / 2, cy = shotBox[1] + shotBox[3] / 2;
  shotBox[2] = Math.min(1, px / W); shotBox[3] = Math.min(1, px / H);
  shotBox[0] = cx - shotBox[2] / 2; shotBox[1] = cy - shotBox[3] / 2;
  placeBox();
});
$("#miniBox").addEventListener("mousedown", e => {
  e.preventDefault();
  const img = $("#miniShotImg"), W = img.clientWidth, H = img.clientHeight, sx = e.clientX, sy = e.clientY, b0 = shotBox.slice();
  const move = ev => { shotBox[0] = b0[0] + (ev.clientX - sx) / W; shotBox[1] = b0[1] + (ev.clientY - sy) / H; placeBox(); };
  const up = () => { removeEventListener("mousemove", move); removeEventListener("mouseup", up); };
  addEventListener("mousemove", move); addEventListener("mouseup", up);
});
$("#miniMapSave").addEventListener("click", () => { if (shotBox) send("miniSet", { map: shotBox.slice() }); $("#miniShotWrap").hidden = true; });

// ------------------------------------------------------------ preview in a plain browser
function demoHandle(m) {
  if (m.cmd === "ready") {
    onMessage({ type: "init", version: "2.5.9", filter: 0, notify: true });
    onMessage({ type: "watch", text: "Watching WoW Forever (_forever_), 2 accounts" });
    onMessage({ type: "status", text: "Collected 3 new lines at 18:42." });
    onMessage({ type: "counts", text: "214 lines  |  2 errors" });
    const now = ["18:42:10", "18:41:55", "18:40:02", "18:39:47", "18:31:12", "18:30:00"];
    onMessage({ type: "log", total: 6, rows: [
      { id: 1, time: "Dec 23 " + now[0], ch: "Milkman", level: "error", source: "GoldTrail", msg: "UI.lua:214: attempt to index a nil value (field 'ticker')", rep: "x3", kind: "error" },
      { id: 2, time: "Dec 23 " + now[1], ch: "Milkman", level: "info", source: "Quest Journal", msg: "Handed in: Lazy Peons (110 XP, 45c)", rep: "" },
      { id: 3, time: "Dec 23 " + now[2], ch: "Milkman", level: "debug", source: "Threat", msg: "Tank list: Milkman, Grukk", rep: "", kind: "debug" },
      { id: 4, time: "Dec 23 " + now[3], ch: "Milkman", level: "info", source: "MemeBoard", msg: "Played rockon.ogg for 'Level up'", rep: "" },
      { id: 5, time: "", ch: "", level: "", source: "", msg: "-- 2 lines were dropped here (the game's log was full) --", rep: "", kind: "gap" },
      { id: 6, time: "Dec 23 " + now[5], ch: "Milkman", level: "info", source: "Suite", msg: "MilkSuite 2.3.0 loaded: 11 parts", rep: "" },
    ] });
    const L = [["MilkSuite", "MilkSuite core", "The window, saved data and its safeguards.", 1], ["MilkSuite_Threat", "Threat Callouts", "Calls out players who pull aggro off you, or are about to.", 1],
      ["MilkSuite_Buffer", "MilkMans Buffer", "Asks the right player to fix missing buffs and debuffs.", 1], ["MilkSuite_Manager", "MilkMan-ager", "Clickable cooldown icons, and a marquee when one is ready.", 0],
      ["MilkSuite_Journey", "MilkMan's Journey", "Your path and deaths on the world map, with a replay.", 1], ["MilkSuite_MemeBoard", "MemeBoard", "Plays your own sounds and pictures when things happen.", 1],
      ["MilkSuite_GoldTrail", "GoldTrail", "Gold history, gold per hour, a graph and notes.", 1], ["MilkSuite_Whatsit", "Whatsit4", "Hold Shift over a reagent: which recipes use it.", 0],
      ["MilkSuite_FrameTune", "FrameTune", "FPS monitor, graphics tips and auto tuning.", 0], ["MilkSuite_BagSort", "OneBagSort", "Sorts one bag at a time, with a button on each bag.", 1],
      ["MilkSuite_Journal", "Quest Journal", "A pixel-art quest book: sort quests, see rewards, history.", 1],
      ["MilkSuite_Finder", "Finder", "Search every item in the game, with real tooltips.", 0],
      ["MilkSuite_Emotes", "Emote bar", "A small button with your favourite emotes, as a bar or a wheel.", 1]];
    onMessage({ type: "parts", canInstall: true, list: L.map(([folder, name, about, on], i) => ({ folder, name, about, on: !!on, core: i === 0, installedIn: on ? ["_forever_"] : [] })) });
    onMessage({ type: "installs", text: "WoW Forever (_forever_): MilkSuite 2.2.0", bundled: "2.5.9", app: "2.5.9", installed: false });
    onMessage({ type: "data", text: "Last backup: today 18:30 (12 tables, 4,812 records)\n21 backups kept" });
  }
  // the Games tab in a plain browser: serve the repository root and open /app/ui/index.html#games
  if (m.cmd === "gamesOpen") {
    window.demoLog = [];
    onMessage({ type: "games", base: "../../addons/MilkSuite_Arcade/", app: "", wowRunning: false, name: "Milkman", realm: "Realm",
      files: [{ key: "C:\\WoW\\WTF\\Account\\DEMO\\SavedVariables\\MilkSuite.lua",
        text: 'MilkSuiteDB = {\n\t["version"] = 3,\n}\nMilkSuite_ArcadeDB = {\n\t["scores"] = {\n\t\t["murloc"] = {\n\t\t\t{\n\t\t\t\t["s"] = 7000,\n\t\t\t\t["who"] = "Milkman-Realm",\n\t\t\t\t["d"] = "2026-12-20",\n\t\t\t}, -- [1]\n\t\t},\n\t},\n}\n' }] });
  }
  if (m.cmd && (m.cmd.startsWith("games") || m.cmd.startsWith("mini") || m.cmd.startsWith("dock") || (m.cmd === "page" && m.name === "dock")) && window.demoLog) window.demoLog.push(m);
  if (m.cmd === "page" && m.name === "mini")
    onMessage({ type: "mini", on: true, live: true, screen: "\\\\.\\DISPLAY2", map: null,
      screens: [{ name: "\\\\.\\DISPLAY1", w: 2560, h: 1440, primary: true }, { name: "\\\\.\\DISPLAY2", w: 800, h: 480, primary: false }] });
  if (m.cmd === "page" && m.name === "dock") onMessage({ type: "dock", on: false, installed: false, craft: true, note: "", live: false, wow: false });
  if (m.cmd === "miniShot") {
    const c = document.createElement("canvas"); c.width = 640; c.height = 360;
    const g = c.getContext("2d"); const gr = g.createLinearGradient(0, 0, 640, 360);
    gr.addColorStop(0, "#26402a"); gr.addColorStop(1, "#1b2a3a"); g.fillStyle = gr; g.fillRect(0, 0, 640, 360);
    g.fillStyle = "#c8b070"; g.beginPath(); g.arc(560, 70, 55, 0, 7); g.fill();
    onMessage({ type: "miniShot", src: c.toDataURL(), box: [0.78, 0.03, 0.19, 0.34] });
  }
  if (m.cmd === "details") onMessage({ type: "details", text: "Time:      Dec 23 18:42:10\nCharacter: Milkman\nLevel:     error\nSource:    GoldTrail\n\nUI.lua:214: attempt to index a nil value (field 'ticker')" });
}

showPage("log");
send("ready");
const hash = location.hash.slice(1);
if (hash && PAGES[hash]) showPage(hash);

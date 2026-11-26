/* NevadIA — cliente web local. Sin dependencias externas; todo se sirve desde este equipo. */
"use strict";

const S = { stations: [], byId: {}, interests: [], limits: [], status: null, pin: null, kids: false, font: 18, voice: null };
const $ = (sel, root = document) => root.querySelector(sel);
const $$ = (sel, root = document) => Array.from(root.querySelectorAll(sel));

function h(tag, attrs = {}, ...children) {
  const n = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs || {})) {
    if (v === null || v === undefined || v === false) continue;
    if (k === "class") n.className = v;
    else if (k === "text") n.textContent = v;
    else if (k.startsWith("on")) n.addEventListener(k.slice(2), v);
    else n.setAttribute(k, v === true ? "" : v);
  }
  for (const c of children.flat()) {
    if (c === null || c === undefined || c === false) continue;
    n.append(c instanceof Node ? c : document.createTextNode(String(c)));
  }
  return n;
}
function icon(id, cls = "icon") {
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  svg.setAttribute("class", cls); svg.setAttribute("aria-hidden", "true");
  const use = document.createElementNS("http://www.w3.org/2000/svg", "use");
  use.setAttribute("href", "#i-" + id); svg.append(use); return svg;
}
function toast(msg) {
  const t = h("div", { class: "toast", role: "status", text: msg });
  document.body.append(t); setTimeout(() => t.remove(), 3200);
}
async function api(path, opts = {}) {
  const headers = Object.assign({ "Content-Type": "application/json" }, opts.headers || {});
  if (S.pin) headers["X-Admin-Pin"] = S.pin;
  const r = await fetch(path, Object.assign({}, opts, { headers }));
  const data = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(data.error || ("Error " + r.status));
  return data;
}
const ICON_BY = { gate: "gate", drop: "drop", dunes: "dunes", rock: "rock", mountain: "mountain", leaf: "leaf", bird: "bird", snow: "snow", spiral: "spiral", hands: "hands" };

/* ---------------------------------------------------------------- accesibilidad */
function applyPrefs() {
  document.documentElement.style.setProperty("--fs", S.font + "px");
  try { sessionStorage.setItem("nv-font", S.font); } catch (e) { /* sin almacenamiento */ }
}
$("#font-up").addEventListener("click", () => { S.font = Math.min(26, S.font + 2); applyPrefs(); });
$("#font-down").addEventListener("click", () => { S.font = Math.max(14, S.font - 2); applyPrefs(); });
$("#contrast").addEventListener("click", (e) => {
  const on = document.body.classList.toggle("contrast"); e.currentTarget.setAttribute("aria-pressed", on);
});
$("#kids").addEventListener("click", (e) => {
  S.kids = !S.kids; e.currentTarget.setAttribute("aria-pressed", S.kids);
  toast(S.kids ? "Modo niños: explicaciones más sencillas" : "Modo general");
});
try { S.font = parseInt(sessionStorage.getItem("nv-font") || "18", 10) || 18; } catch (e) { /* noop */ }
applyPrefs();

/* Voz: solo voces instaladas en el equipo (localService) para no depender de internet. */
function pickVoice() {
  if (!("speechSynthesis" in window)) return null;
  const vs = speechSynthesis.getVoices().filter(v => v.lang && v.lang.toLowerCase().startsWith("es") && v.localService);
  return vs[0] || null;
}
if ("speechSynthesis" in window) {
  S.voice = pickVoice();
  speechSynthesis.onvoiceschanged = () => { S.voice = pickVoice(); };
}
function speak(text) {
  if (!S.voice) { toast("No hay una voz en español instalada en este equipo."); return; }
  if (speechSynthesis.speaking) { speechSynthesis.cancel(); return; }
  const u = new SpeechSynthesisUtterance(text); u.voice = S.voice; u.lang = S.voice.lang; u.rate = 0.95;
  speechSynthesis.speak(u);
}

/* ---------------------------------------------------------------- estado del sistema */
async function pollStatus() {
  try {
    const st = await api("/api/status"); S.status = st;
    const pill = $("#model-pill"), txt = $("#model-text");
    pill.classList.remove("loading", "off");
    if (st.profile.profile === "lite") { txt.textContent = "Modo ahorro (sin modelo generativo)"; pill.classList.add("off"); }
    else if (st.llm.ready) { txt.textContent = "IA local lista · " + st.profile.model_label.split("·")[0].trim(); }
    else if (st.llm.error) { txt.textContent = "Modelo no disponible: respuestas literales"; pill.classList.add("off"); }
    else { txt.textContent = "Cargando modelo local…"; pill.classList.add("loading"); }
    setTimeout(pollStatus, st.llm.ready ? 20000 : 3000);
  } catch (e) { setTimeout(pollStatus, 4000); }
}

/* ---------------------------------------------------------------- router */
const VIEWS = { "": "view-home", estacion: "view-station", explorar: "view-explore", identificar: "view-identify", fuentes: "view-sources", personal: "view-staff" };
function route() {
  const parts = (location.hash || "#/").replace(/^#\/?/, "").split("/");
  const view = VIEWS[parts[0]] ? parts[0] : "";
  $$(".view").forEach(v => v.classList.toggle("active", v.id === VIEWS[view]));
  if (speechSynthesis && speechSynthesis.speaking) speechSynthesis.cancel();
  if (view === "estacion") renderStation(parts[1]);
  if (view === "explorar") renderExplore();
  if (view === "identificar") renderIdentify();
  if (view === "fuentes") renderSources();
  if (view === "personal") renderStaff();
  window.scrollTo(0, 0);
  $("#main").focus({ preventScroll: true });
}
window.addEventListener("hashchange", route);
document.addEventListener("click", (e) => {
  const go = e.target.closest("[data-go]");
  if (go) { location.hash = go.getAttribute("data-go"); }
});

/* ---------------------------------------------------------------- inicio */
function renderHome() {
  const ol = $("#route"); ol.innerHTML = "";
  for (const st of S.stations) {
    const alt = (st.facts.find(f => /Altitud/.test(f.label)) || {}).value || "";
    ol.append(h("li", {},
      h("button", { class: "station-btn", "data-id": st.id, onclick: () => (location.hash = "#/estacion/" + st.id),
        "aria-label": `${st.name}: ${st.theme}. ${alt}` },
        h("span", { class: "badge-ico" }, icon(ICON_BY[st.icon] || "mountain")),
        h("span", { class: "s-order", text: st.order === 0 ? "Inicio" : "Estación " + st.order }),
        h("span", { class: "s-name", text: st.name + (st.alt_name ? ` (${st.alt_name})` : "") }),
        h("span", { class: "s-theme", text: st.theme }),
        h("span", { class: "s-alt", text: alt }))));
  }
  const chips = $("#limit-chips"); chips.innerHTML = "";
  for (const q of S.limits) chips.append(h("button", { class: "chip limit", onclick: () => askIn($("#home-ask"), q, null), text: q }));
}

/* ---------------------------------------------------------------- estación */
function renderStation(id) {
  const st = S.byId[id]; if (!st) { location.hash = "#/"; return; }
  const view = $("#view-station"); view.dataset.station = id;
  $("#st-ico").innerHTML = ""; $("#st-ico").append(icon(ICON_BY[st.icon] || "mountain"));
  $("#st-role").textContent = `${st.role} · ${st.theme}`;
  $("#st-name").textContent = st.name + (st.alt_name ? ` (también ${st.alt_name})` : "");
  const facts = $("#st-facts"); facts.innerHTML = "";
  for (const f of st.facts) facts.append(h("span", { class: "fact" }, h("b", { text: f.label + ": " }), f.value,
    h("button", { onclick: () => openViewer(f.citation), "aria-label": `Ver fuente de ${f.label}`, text: `p. ${f.page}` })));
  const cards = $("#st-cards"); cards.innerHTML = "";
  for (const c of st.cards) cards.append(h("article", { class: "card ocard", "data-type": c.type },
    h("div", { class: "kicker", text: c.title }), h("p", { text: c.text }),
    h("button", { class: "btn ghost small", onclick: () => openViewer(c.citation) }, icon("book"), `${c.citation.short_title} · p. ${c.page}`)));
  const chips = $("#st-chips"); chips.innerHTML = "";
  for (const q of st.questions) chips.append(h("button", { class: "chip", onclick: () => askIn(view, q, id), text: q }));
  $("[data-answer-slot]", view).innerHTML = "";
  $("#st-q").value = "";
}

/* ---------------------------------------------------------------- preguntas */
document.addEventListener("submit", (e) => {
  const form = e.target.closest("[data-ask-form]"); if (!form) return;
  e.preventDefault();
  const input = $("input", form); const q = input.value.trim(); if (!q) { input.focus(); return; }
  const container = form.closest(".view").id === "view-station" ? $("#view-station") : $("#home-ask");
  askIn(container, q, container.id === "view-station" ? container.dataset.station : null);
});

function progressBox() {
  const steps = [["buscar", "Buscando en los guiones oficiales"], ["evidencia", "Evidencia encontrada"], ["ia", "Redactando con la IA local"], ["verificar", "Verificando cada oración contra el guion"]];
  const box = h("div", { class: "progress", role: "status", "aria-live": "polite" });
  const map = {};
  for (const [k, label] of steps) { const s = h("div", { class: "step" }, h("span", { class: "sdot" }), label); map[k] = s; box.append(s); }
  box.set = (k, state) => { if (map[k]) { map[k].classList.remove("doing", "done"); map[k].classList.add(state); } };
  box.hide = (k) => { if (map[k]) map[k].style.display = "none"; };
  return box;
}

async function askIn(container, question, station, detail = "breve") {
  const slot = $("[data-answer-slot]", container);
  slot.innerHTML = "";
  const prog = progressBox(); slot.append(prog); prog.set("buscar", "doing");
  prog.scrollIntoView({ behavior: "smooth", block: "nearest" });
  try {
    const r = await fetch("/api/ask", { method: "POST", headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ question, station, detail, level: S.kids ? "ninos" : "general" }) });
    if (!r.ok || !r.body) throw new Error("Error " + r.status);
    const reader = r.body.getReader(); const dec = new TextDecoder(); let buf = "";
    while (true) {
      const { value, done } = await reader.read(); if (done) break;
      buf += dec.decode(value, { stream: true });
      let i;
      while ((i = buf.indexOf("\n")) >= 0) {
        const line = buf.slice(0, i).trim(); buf = buf.slice(i + 1);
        if (!line) continue;
        const ev = JSON.parse(line);
        if (ev.event === "evidence") {
          prog.set("buscar", "done"); prog.set("evidencia", "done");
          const pv = h("div", { class: "preview" }, h("b", { text: "Texto del guion: " }),
            ev.answer.sentences.map(s => s.text).join(" "));
          prog.append(pv);
          if (ev.llm_pending) prog.set("ia", "doing"); else { prog.hide("ia"); prog.hide("verificar"); }
        } else if (ev.event === "final") {
          slot.innerHTML = ""; slot.append(renderAnswer(ev.response, container));
          if (S.autoView && ev.response.citations.length) { S.autoView = false; openViewer(ev.response.citations[0]); }
        }
      }
    }
  } catch (err) {
    slot.innerHTML = "";
    slot.append(h("div", { class: "answer abstained" }, h("div", { class: "answer-head" }, icon("alert"), "No pude procesar la pregunta"),
      h("div", { class: "answer-body", text: "Ocurrió un problema local (" + err.message + "). Consulta a tu guía o al personal del parque." })));
  }
}

const HEADS = {
  answered: ["shield", "Respuesta con fuente"], abstained: ["info", "Sin información oficial suficiente"],
  referred: ["guide", "Consulta al personal del parque"], refused: ["shield", "No puedo hacer eso"], clarify: ["info", "¿Me cuentas un poco más?"],
};
const BADGE = {
  ia_verificada: "IA local · verificada", literal: "Texto literal del guion", cultural: "Memoria cultural / tradición oral",
  fechado: "Dato con fecha", discrepancia: "Los guiones difieren", salud: "Salud: solo educativo", seguridad: "Seguridad",
  ficha: "Ficha revisada del personal", verificada: "Respuesta verificada", grafo: "Grafo de conocimiento", estacion: "Resumen de la estación",
};
const MODE = {
  politica: "Política del Guardián", verificada: "Respuesta verificada", discrepancia: "Registro de diferencias", grafo: "Grafo de conocimiento",
  literal: "Texto literal", ia_local_verificada: "Modelo local + verificación", literal_normativo: "Texto normativo literal",
  abstencion: "Abstención segura", estacion: "Resumen de estación", aviso_vigente: "Aviso vigente del personal",
};
const NOTICE_ICON = { contradiction: "alert", dated: "alert", cultural: "spiral", health: "alert", info: "info" };

function citeButton(resp, n) {
  const c = resp.citations[n - 1]; if (!c) return null;
  const label = c.doc_id === "ficha" ? "Ficha" : `p. ${c.page}`;
  return h("button", { class: "cite-btn", onclick: () => openViewer(c), "aria-label": `Fuente ${n}: ${c.short_title} ${label}`, text: label });
}

function renderAnswer(resp, container) {
  const [ico, title] = HEADS[resp.status] || HEADS.answered;
  const card = h("article", { class: "answer " + (resp.status || "answered"), "aria-live": "polite" });
  card.append(h("div", { class: "answer-head" }, icon(ico), title));
  card.append(h("div", { class: "answer-q", text: "«" + resp.question + "»" }));
  const body = h("div", { class: "answer-body" });
  for (const s of resp.answer.sentences) {
    body.append(h("p", { class: "sent " + (s.kind || "") }, s.kind === "literal" ? "«" + s.text.replace(/^«|»\.?$/g, "") + "»" : s.text,
      s.cite ? citeButton(resp, s.cite) : null));
  }
  card.append(body);
  const badges = [...new Set(resp.badges || [])].filter(b => BADGE[b]);
  if (badges.length) card.append(h("div", { class: "badges" }, badges.map(b => h("span", { class: "badge " + b, text: BADGE[b] }))));
  for (const n of resp.notices || []) if (n.text) card.append(h("div", { class: "notice " + n.type }, icon(NOTICE_ICON[n.type] || "info"), h("span", { text: n.text })));
  if (resp.context && resp.context.sentences.length) {
    card.append(h("div", { class: "context" }, h("h4", { text: resp.context.title }),
      resp.context.sentences.map(s => h("p", { style: "margin:.2rem 0" }, s.text, s.cite ? citeButton(resp, s.cite) : null))));
  }
  if (resp.referral) card.append(h("div", { class: "referral" }, icon("guide"), h("span", { text: resp.referral })));
  if (resp.citations.length) {
    const src = h("div", { class: "sources" }, h("h4", { text: "Fuentes que respaldan esta respuesta" }));
    resp.citations.forEach((c, i) => src.append(h("div", { class: "src" },
      h("span", { class: "src-n", text: i + 1 }),
      h("div", {}, h("div", { class: "src-t", text: c.doc_id === "ficha" ? `${c.doc_title} (v${c.version})` : `${c.doc_title} · página ${c.page}` }),
        h("div", { class: "src-q", text: "«" + c.quote + "»" })),
      h("button", { class: "btn ghost small", onclick: () => openViewer(c) }, icon("book"), c.doc_id === "ficha" ? "Ver ficha" : "Ver página"))));
    card.append(src);
  }
  const actions = h("div", { class: "answer-actions" });
  if (resp.more_available && resp.status === "answered") actions.append(h("button", { class: "btn glaciar small",
    onclick: () => askIn(container, resp.question, resp.station, "ampliar") }, icon("plus"), "Ampliar explicación"));
  const speakText = resp.answer.sentences.map(s => s.text).join(" ") + (resp.referral ? " " + resp.referral : "");
  actions.append(h("button", { class: "btn ghost small", onclick: () => speak(speakText), disabled: !S.voice }, icon("speaker"), "Escuchar"));
  card.append(actions);
  const t = resp.timings_ms || {};
  const meta = [MODE[resp.mode] || resp.mode, resp.cached ? "desde caché verificada" : null,
    `${t.total ?? "?"} ms`, resp.llm && resp.llm.gen_tokens ? `${resp.llm.gen_tokens} tokens a ${resp.llm.gen_tps} tok/s` : null,
    `conocimiento v${resp.kb_version}`, resp.profile !== "lite" ? resp.model : "sin modelo generativo"].filter(Boolean).join(" · ");
  card.append(h("div", { class: "meta", text: meta }));
  if ((resp.guardian.rejected || []).length) {
    card.append(h("details", { class: "meta" }, h("summary", { text: `El Guardián descartó ${resp.guardian.rejected.length} oración(es) generada(s)` }),
      resp.guardian.rejected.map(r => h("div", { text: `• ${r.reason}: «${r.text}»` }))));
  }
  return card;
}

/* ---------------------------------------------------------------- visor de fuentes */
const viewer = $("#viewer");
$("#viewer-close").addEventListener("click", () => viewer.close());
viewer.addEventListener("click", (e) => { if (e.target === viewer) viewer.close(); });

async function openViewer(c, page) {
  const body = $("#viewer-body"); body.innerHTML = "";
  if (c.doc_id === "ficha") {
    $("#viewer-title").textContent = c.doc_title;
    let data = {};
    try { data = await api("/api/ficha/" + encodeURIComponent(c.card_id)); } catch (e) { /* ficha retirada */ }
    const d = data.data || {};
    body.append(h("div", { class: "viewer-side", style: "grid-column:1/-1" },
      h("blockquote", { text: d.contenido || c.quote }),
      h("p", { class: "kv" }, h("b", { text: "Título: " }), d.titulo || ""),
      h("p", { class: "kv" }, h("b", { text: "Tipo: " }), d.tipo || c.tipo || ""),
      h("p", { class: "kv" }, h("b", { text: "Fuente: " }), (d.fuente && (d.fuente.documento + (d.fuente.detalle ? " · " + d.fuente.detalle : ""))) || ""),
      h("p", { class: "kv" }, h("b", { text: "Versión: " }), String(data.version || c.version || ""), " · ", h("b", { text: "Estado: " }), data.status || ""),
      h("p", { class: "kv" }, h("b", { text: "Revisada por: " }), (data.reviewed_by || "") + " · " + (data.reviewed_at || "")),
      d.vigencia && d.vigencia.hasta ? h("p", { class: "kv" }, h("b", { text: "Vigente hasta: " }), d.vigencia.hasta) : null));
    viewer.showModal(); return;
  }
  const p = page || c.page;
  let info = { image: c.image, width: c.width, height: c.height, pages: null, title: c.doc_title };
  if (page && page !== c.page) { try { info = await api(`/api/page/${c.doc_id}/${p}`); } catch (e) { return; } }
  else { try { const extra = await api(`/api/page/${c.doc_id}/${p}`); info.pages = extra.pages; } catch (e) { /* noop */ } }
  $("#viewer-title").textContent = `${c.doc_title} · página ${p}`;
  const wrap = h("div", { class: "page-wrap" }, h("img", { src: info.image, alt: `Página ${p} de ${c.doc_title}` }));
  if (p === c.page) for (const r of c.rects || []) {
    wrap.append(h("div", { class: "hl", style: `left:${r[0] / info.width * 100}%;top:${r[1] / info.height * 100}%;width:${(r[2] - r[0]) / info.width * 100}%;height:${(r[3] - r[1]) / info.height * 100}%` }));
  }
  const side = h("div", { class: "viewer-side" },
    p === c.page ? h("blockquote", { text: "«" + c.quote + "»" }) : h("p", { class: "kv", text: "Página vecina (sin resaltado)." }),
    h("p", { class: "kv" }, h("b", { text: "Documento: " }), c.doc_title),
    h("p", { class: "kv" }, h("b", { text: "Página: " }), `${p}${info.pages ? " de " + info.pages : ""}`),
    c.section ? h("p", { class: "kv" }, h("b", { text: "Sección: " }), c.section) : null,
    h("p", { class: "kv", text: "El pasaje resaltado es el que respalda la respuesta. Puedes verificarlo en el PDF original con el mismo número de página." }),
    h("div", { class: "viewer-nav" },
      h("button", { class: "btn ghost small", disabled: p <= 1, onclick: () => openViewer(c, p - 1) }, "← Página anterior"),
      p !== c.page ? h("button", { class: "btn small", onclick: () => openViewer(c) }, "Volver a la cita") : null,
      h("button", { class: "btn ghost small", disabled: info.pages && p >= info.pages, onclick: () => openViewer(c, p + 1) }, "Página siguiente →")));
  body.append(wrap, side);
  if (!viewer.open) viewer.showModal();
}

/* ---------------------------------------------------------------- explorar */
let exploreReady = false;
function renderExplore() {
  if (exploreReady) return; exploreReady = true;
  const box = $("#ex-interests");
  for (const it of S.interests) box.append(h("button", { class: "chip toggle", "aria-pressed": "false", "data-id": it.id,
    onclick: (e) => { const b = e.currentTarget; b.setAttribute("aria-pressed", b.getAttribute("aria-pressed") !== "true"); } },
    icon(ICON_BY[it.icon] || "leaf"), " " + it.name));
  $("#ex-form").addEventListener("submit", async (e) => {
    e.preventDefault();
    const interests = $$("#ex-interests [aria-pressed=true]").map(b => b.dataset.id);
    const text = $("#ex-text").value.trim();
    const out = $("#ex-result"); out.innerHTML = "";
    if (!interests.length && !text) { toast("Elige un interés o escribe qué quieres conocer"); return; }
    try { const r = await api("/api/explore", { method: "POST", body: JSON.stringify({ interests, text }) }); out.append(renderExperience(r)); }
    catch (err) { toast(err.message); }
  });
}
function renderExperience(r) {
  if (r.blocked) return h("div", { class: "answer referred" }, h("div", { class: "answer-head" }, icon("guide"), "Consulta al personal"), h("div", { class: "answer-body", text: r.message }));
  if (r.empty) return h("div", { class: "answer abstained" }, h("div", { class: "answer-head" }, icon("info"), "Sin relaciones documentadas"),
    h("div", { class: "answer-body", text: "No encontré en los guiones relaciones para esos intereses. Prueba con agua, frailejones, cóndor, rocas o cultura." }));
  const wrap = h("div", {});
  wrap.append(h("h2", { text: "Tu experiencia: " + (r.entities.slice(0, 6).join(", ") || r.interests.join(", ")) }));
  const stops = h("div", { class: "stops" });
  for (const s of r.stops) {
    const card = h("article", { class: "card stop" },
      h("div", { class: "kicker", style: "font-size:.8rem;font-weight:800;color:var(--muted)", text: (s.station.order === 0 ? "Inicio" : "Estación " + s.station.order) + (s.station.altitude ? " · " + s.station.altitude : "") }),
      h("h3", {}, h("a", { href: "#/estacion/" + s.station.id, text: s.station.name }), " · ", s.station.theme));
    for (const it of s.items) {
      const item = h("div", { class: "item" }, h("h4", { text: it.name }), it.scientific ? h("div", { class: "sci", text: it.scientific }) : null);
      for (const rel of it.relations) item.append(h("p", { style: "margin:.25rem 0" }, h("b", { text: rel.rel[0].toUpperCase() + rel.rel.slice(1) + ": " }),
        "«" + rel.citation.quote + "»", h("button", { class: "cite-btn", onclick: () => openViewer(rel.citation), text: "p. " + rel.citation.page })));
      for (const rc of it.recognize) item.append(h("p", { class: "tip" }, h("b", { text: "Cómo reconocerlo: " }), rc.text,
        h("button", { class: "cite-btn", onclick: () => openViewer(rc.citation), text: "p. " + rc.citation.page })));
      if (it.caution) item.append(h("div", { class: "caution", text: it.caution }));
      card.append(item);
    }
    stops.append(card);
  }
  wrap.append(stops);
  wrap.append(h("div", { class: "card" }, r.notes.map(n => h("p", { style: "margin:.2rem 0", class: "kv", text: "• " + n }))));
  return wrap;
}

/* ---------------------------------------------------------------- identificar */
let identifyReady = false;
async function renderIdentify() {
  if (identifyReady) return; identifyReady = true;
  const r = await api("/api/identify"); const grid = $("#id-options");
  for (const o of r.observations) grid.append(h("button", { class: "obs", "aria-pressed": "false", onclick: async (e) => {
    $$(".obs", grid).forEach(b => b.setAttribute("aria-pressed", "false")); e.currentTarget.setAttribute("aria-pressed", "true");
    const res = await api("/api/identify/" + o.id); const out = $("#id-result"); out.innerHTML = ""; out.append(renderCandidates(res));
    out.scrollIntoView({ behavior: "smooth", block: "nearest" });
  } }, icon(ICON_BY[o.icon] || "leaf"), h("span", { text: o.label })));
}
function renderCandidates(res) {
  const wrap = h("div", { class: "answer", style: "margin-top:1rem" }, h("div", { class: "answer-head" }, icon("eye"), "Posibles coincidencias"));
  const body = h("div", { class: "answer-body" });
  for (const c of res.candidates) {
    const item = h("div", { class: "item" }, h("h4", { text: c.name }), c.scientific ? h("div", { class: "sci", text: c.scientific }) : null);
    for (const ev of c.evidence) item.append(h("p", { class: "tip" }, ev.text, h("button", { class: "cite-btn", onclick: () => openViewer(ev.citation), text: "p. " + ev.citation.page })));
    if (c.no_traits) item.append(h("p", { class: "kv", text: c.no_traits }));
    if (c.where.length) item.append(h("p", { class: "kv" }, h("b", { text: "Dónde lo registran los guiones: " }),
      ...c.where.map((w, i) => h("span", {}, (i ? " · " : "") + `${w.station} (${w.rel}) `, h("button", { class: "cite-btn", onclick: () => openViewer(w.citation), text: "p. " + w.citation.page })))));
    if (c.caution) item.append(h("div", { class: "caution", text: c.caution }));
    body.append(item);
  }
  wrap.append(body);
  if (res.note) wrap.append(h("div", { class: "notice info" }, icon("info"), h("span", { text: res.note })));
  wrap.append(h("div", { class: "notice dated" }, icon("alert"), h("span", { text: res.certainty })));
  return wrap;
}

/* ---------------------------------------------------------------- fuentes */
async function renderSources() {
  const st = await api("/api/status"); const docs = $("#src-docs"); docs.innerHTML = "";
  for (const d of st.documents) docs.append(h("div", { class: "card doc" }, icon("book"),
    h("div", {}, h("h3", { text: d.title }), h("div", { class: "kv", text: `${d.pages} páginas · huella SHA-256 ${d.sha256.slice(0, 16)}…` }))));
  const hw = st.hardware, llm = st.llm;
  $("#src-system").innerHTML = "";
  $("#src-system").append(h("h3", { text: "Este equipo" }),
    h("p", { class: "kv" }, h("b", { text: "Perfil: " }), `${st.profile.profile} · ${st.profile.model_label}` + (llm.backend ? ` · ${llm.backend.toUpperCase()}` : "")),
    h("p", { class: "kv" }, h("b", { text: "Modelo: " }), llm.ready ? `listo (cargó en ${llm.load_seconds} s, ${llm.rss_mb ?? "?"} MB)` : (llm.error || "cargando…")),
    h("p", { class: "kv" }, h("b", { text: "Conocimiento: " }), `versión ${st.kb_version} · ${st.chunks} fragmentos indexados`),
    h("p", { class: "kv" }, h("b", { text: "Hardware: " }), `${hw.cpu || hw.machine} · ${hw.cores_physical} núcleos · RAM ${hw.ram_total_gb} GB (${hw.ram_free_gb} GB libres)` + (hw.vulkan ? " · GPU Vulkan" : "")),
    h("p", { class: "kv" }, h("b", { text: "Privacidad: " }), "no se guardan preguntas ni datos personales; solo conteos agregados."));
}

/* ---------------------------------------------------------------- personal */
let staffBound = false;
function renderStaff() {
  if (!staffBound) {
    staffBound = true;
    $("#pin-form").addEventListener("submit", async (e) => {
      e.preventDefault(); S.pin = $("#pin").value.trim();
      try { await api("/api/admin/check"); $("#staff-login").hidden = true; $("#staff-panel").hidden = false; loadStaff(); }
      catch (err) { S.pin = null; toast("PIN inválido"); }
    });
    $("#demo-card").addEventListener("click", () => {
      $("#c-id").value = "aguacerales-sendero"; $("#c-title").value = "Permanecer en el sendero en Aguacerales";
      $("#c-station").value = "aguacerales"; $("#c-type").value = "norma";
      $("#c-content").value = "En Aguacerales se debe permanecer en el sendero y evitar afectar la vegetación.";
      $("#c-src").value = "Presentación oficial del reto «Guía de páramo sin señal» (UTON)"; $("#c-detail").value = "Diapositiva 7 · Aguacerales · Actuar";
      $("#c-test").value = "¿Puedo salir del sendero en Aguacerales?"; $("#c-until").value = "";
    });
    $("#card-form").addEventListener("submit", async (e) => {
      e.preventDefault();
      const tipo = $("#c-type").value, until = $("#c-until").value;
      const data = { id: $("#c-id").value, titulo: $("#c-title").value, estacion: $("#c-station").value, tipo,
        contenido: $("#c-content").value, fuente: { documento: $("#c-src").value, detalle: $("#c-detail").value },
        pregunta_prueba: $("#c-test").value, autor: "Personal UTON", vigencia: until ? { hasta: until } : {} };
      await propose(data);
    });
    $("#card-file").addEventListener("change", async (e) => {
      const f = e.target.files[0]; if (!f) return;
      try { await propose(JSON.parse(await f.text())); } catch (err) { toast("Archivo inválido: " + err.message); }
      e.target.value = "";
    });
  }
  if (S.pin) loadStaff();
}
async function propose(data) {
  const msg = $("#card-msg"); msg.innerHTML = "";
  try {
    const r = await api("/api/admin/fichas", { method: "POST", body: JSON.stringify(data) });
    msg.append(h("div", { class: "okbox", text: `Ficha «${r.id}» v${r.version} propuesta: queda pendiente de revisión.` }));
    for (const w of r.warnings || []) msg.append(h("div", { class: "warn", text: `Posible contradicción: la ficha dice ${w.ficha} ${w.unit}; ${w.doc} p. ${w.page} dice ${w.guion.join(", ")} ${w.unit}.` }));
    loadStaff();
  } catch (err) { msg.append(h("div", { class: "warn", text: err.message })); }
}
async function loadStaff() {
  const [cards, audit, stats] = await Promise.all([api("/api/admin/fichas"), api("/api/admin/auditoria"), api("/api/admin/estadisticas")]);
  const t = h("table", {}, h("thead", {}, h("tr", {}, ["Ficha", "Versión", "Estado", "Contenido", "Acciones"].map(x => h("th", { text: x })))));
  const tb = h("tbody");
  for (const c of cards.fichas) {
    const acts = h("td");
    if (c.status === "pendiente") acts.append(h("button", { class: "btn small", onclick: () => review(c.id, c.version) }, "Revisar y aprobar"));
    if (c.status === "aprobada") acts.append(h("button", { class: "btn danger small", onclick: () => retire(c.id) }, "Retirar / revertir"));
    tb.append(h("tr", {}, h("td", {}, h("b", { text: c.data.titulo }), h("div", { class: "kv", text: c.id })), h("td", { text: "v" + c.version }),
      h("td", {}, h("span", { class: "status " + c.status, text: c.status })), h("td", { class: "kv", text: c.data.contenido.slice(0, 140) }), acts));
  }
  t.append(tb);
  const ct = $("#cards-table"); ct.innerHTML = ""; ct.append(h("p", { class: "kv", text: `Versión del conocimiento: ${cards.kb_version}` }), cards.fichas.length ? t : h("p", { text: "Aún no hay fichas." }));
  const at = $("#audit-table"); at.innerHTML = "";
  at.append(h("table", {}, h("tbody", {}, audit.auditoria.slice(0, 12).map(a => h("tr", {}, h("td", { class: "kv", text: a.ts }), h("td", { text: a.actor }), h("td", {}, h("b", { text: a.action })), h("td", { class: "kv", text: a.detail.slice(0, 160) }))))));
  const sTab = $("#stats-table"); sTab.innerHTML = "";
  sTab.append(h("p", { class: "kv", text: stats.nota }), h("table", {}, h("thead", {}, h("tr", {}, ["Día", "Intención", "Resultado", "Modo", "Consultas", "Tiempo medio"].map(x => h("th", { text: x })))),
    h("tbody", {}, stats.estadisticas.slice(0, 20).map(s => h("tr", {}, h("td", { text: s.day }), h("td", { text: s.intent }), h("td", { text: s.status }), h("td", { text: s.mode }), h("td", { text: s.n }), h("td", { text: Math.round(s.total_ms / s.n) + " ms" }))))));
}
async function review(id, version) {
  const reviewer = prompt("Nombre o cargo de quien revisa y aprueba:", "Coordinación UTON");
  if (!reviewer) return;
  try {
    const r = await api(`/api/admin/fichas/${encodeURIComponent(id)}/${version}/aprobar`, { method: "POST", body: JSON.stringify({ reviewer }) });
    const msg = $("#card-msg"); msg.innerHTML = "";
    msg.append(h("div", { class: r.comprobacion.ok ? "okbox" : "warn",
      text: `Aprobada. Conocimiento v${r.kb_version}. Comprobación «${r.pregunta_prueba}»: ${r.comprobacion.ok ? "la respuesta ya cita la ficha ✔" : "la respuesta aún no cita la ficha"}.` }));
    loadStaff();
  } catch (err) { toast(err.message); }
}
async function retire(id) {
  if (!confirm("¿Retirar esta ficha? Se restaurará la versión anterior si existe.")) return;
  try { const r = await api(`/api/admin/fichas/${encodeURIComponent(id)}/retirar`, { method: "POST", body: JSON.stringify({ reviewer: "Coordinación UTON" }) });
    toast(`Ficha retirada. Conocimiento v${r.kb_version}`); loadStaff(); } catch (err) { toast(err.message); }
}

/* ---------------------------------------------------------------- arranque */
(async function init() {
  try {
    const data = await api("/api/stations");
    S.stations = data.stations; S.interests = data.interests; S.limits = data.limit_questions;
    S.stations.forEach(s => (S.byId[s.id] = s));
    renderHome(); route(); pollStatus();
    // Enlace directo para demostraciones: /?pregunta=...&estacion=lunares[&ver=1]
    const qs = new URLSearchParams(location.search);
    if (qs.get("explorar")) {
      history.replaceState(null, "", location.pathname + location.search + "#/explorar"); route();
      $("#ex-text").value = qs.get("explorar"); $("#ex-form").requestSubmit();
    }
    if (qs.get("identificar")) {
      history.replaceState(null, "", location.pathname + location.search + "#/identificar"); route();
      api("/api/identify/" + encodeURIComponent(qs.get("identificar"))).then(res => { $("#id-result").append(renderCandidates(res)); });
    }
    if (qs.get("pregunta")) {
      const st = qs.get("estacion");
      if (st && S.byId[st]) { history.replaceState(null, "", location.pathname + location.search + "#/estacion/" + st); route(); }
      const container = st && S.byId[st] ? $("#view-station") : $("#home-ask");
      S.autoView = qs.get("ver") === "1";
      askIn(container, qs.get("pregunta"), st && S.byId[st] ? st : null);
    }
  } catch (e) {
    document.body.prepend(h("div", { class: "warn", text: "No se pudo iniciar NevadIA: " + e.message }));
  }
})();

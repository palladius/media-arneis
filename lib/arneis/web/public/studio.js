// Arneis Studio — Permalink-first Moviola, Live SSE, Voice Comments & Keyframe Drag-and-Drop

const I18N = {
  en: {
    synoptic_title: "Projects",
    filter_all: "All",
    filter_needs_remux: "Needs Remux",
    col_updated: "Updated",
    col_project: "Project",
    col_kind: "Kind",
    col_progress: "Progress",
    col_cost: "Cost",
    col_status: "Status",
    synoptic_hint: "Click any row to open the live Moviola storyboard, leave keyboard or voice comments, and reorder clips.",
    btn_remux: "Remux Montage",
    btn_logs: "Logs",
    btn_voice: "Voice",
    btn_send: "Send",
    logs_title: "CLI Activity",
    montage_title: "Montage",
    studio_hint: "Play any video and pause on a keyframe (t_n) — dragging the card carries that exact paused frame as the drag ghost to reorder the montage.",
    approve: "Approve",
    lock: "Lock",
    comment: "Comment",
    takes: "Takes",
    restore: "Restore",
    send_redo: "Comment & Redo",
    voice_comment: "Voice",
    recording: "Stop Rec",
    generating: "Generating asset...",
    polling: "Polling Veo operation...",
    pending: "Queued / Pending...",
    not_started: "Not started",
    regenerate: "Regenerate",
    regenerate_confirm: "Regenerate this asset? The current take will be moved to Takes.",
    regenerate_started: "Regeneration started.",
    regenerate_failed: "Regenerate failed",
    regenerate_busy: "Already generating — wait for it to finish.",
    took: "took",
    elapsed_title: "Elapsed since generation start",
    duration_title: "Total generation time",
    eta_default: "default",
    empty_projects: "No media projects found in out/ yet. Run 'arnectl apply' to create one.",
    reordered_toast: "Order saved. Click 'Remux Montage' to assemble the new sequence.",
    remux_started: "Deterministic ffmpeg remux started ($0 AI cost).",
    comment_placeholder: "Write feedback for this card (e.g. 'no bats, brighter sky') or use Voice...",
    director_placeholder: "Director command (e.g. 'video 2 rifallo, ma senza pipistrelli')...",
    locked_toast: "Asset is locked. Unlock it before redoing.",
    transcribing: "Transcribing voice with Gemini...",
    model_video: "Video",
    model_image: "Image",
    model_not_wired: "(not wired yet)",
    model_saved: "Model saved",
    model_save_failed: "Model change failed",
    models_stale: "models.yaml {n} days old",
    err_policy_title: "Content policy",
    err_generic_title: "Generation failed",
    err_copy: "Copy error",
    err_copied: "Error copied to clipboard",
    err_unknown: "Unknown error (see Logs)"
  },
  it: {
    synoptic_title: "Progetti",
    filter_all: "Tutti",
    filter_needs_remux: "Da Rimontare",
    col_updated: "Aggiornato",
    col_project: "Progetto",
    col_kind: "Tipo",
    col_progress: "Avanzamento",
    col_cost: "Costo",
    col_status: "Stato",
    synoptic_hint: "Clicca una riga per aprire la Moviola live, commentare da tastiera o voce e riordinare le clip.",
    btn_remux: "Rimonta Video",
    btn_logs: "Log CLI",
    btn_voice: "Voce",
    btn_send: "Invia",
    logs_title: "Attività CLI",
    montage_title: "Montaggio",
    studio_hint: "Premi Play su un video e fermati su un fotogramma (t_n) — trascinando la card porterai esattamente quel frame per riordinare la storia.",
    approve: "Approva",
    lock: "Blocca",
    comment: "Commenta",
    takes: "Versioni",
    restore: "Ripristina",
    send_redo: "Commenta e Rifai",
    voice_comment: "Voce",
    recording: "Stop Rec",
    generating: "Generazione in corso...",
    polling: "Polling operazione Veo...",
    pending: "In coda / Pending...",
    not_started: "Non avviato",
    regenerate: "Rigenera",
    regenerate_confirm: "Rigenerare questo asset? La versione attuale verrà spostata in Versioni.",
    regenerate_started: "Rigenerazione avviata.",
    regenerate_failed: "Rigenerazione fallita",
    regenerate_busy: "Generazione già in corso — attendi che finisca.",
    took: "durata",
    elapsed_title: "Tempo trascorso dall'avvio della generazione",
    duration_title: "Tempo totale di generazione",
    eta_default: "predefinito",
    empty_projects: "Nessun progetto trovato in out/. Lancia 'arnectl apply' per crearne uno.",
    reordered_toast: "Ordine salvato. Clicca 'Rimonta Video' per assemblare la nuova sequenza.",
    remux_started: "Rimontaggio deterministico ffmpeg avviato (costo AI $0).",
    comment_placeholder: "Scrivi feedback su questa card (es. 'senza pipistrelli') oppure usa Voce...",
    director_placeholder: "Comando regista (es. 'video 2 rifallo, ma senza pipistrelli')...",
    locked_toast: "Asset bloccato. Sbloccalo prima di rifarlo.",
    transcribing: "Trascrizione vocale con Gemini...",
    model_video: "Video",
    model_image: "Immagini",
    model_not_wired: "(non ancora collegato)",
    model_saved: "Modello salvato",
    model_save_failed: "Cambio modello fallito",
    models_stale: "models.yaml vecchio di {n} giorni",
    err_policy_title: "Policy contenuti",
    err_generic_title: "Generazione fallita",
    err_copy: "Copia errore",
    err_copied: "Errore copiato negli appunti",
    err_unknown: "Errore sconosciuto (vedi Log)"
  }
};

// Canonical Carlessian State Manager (URL Query > localStorage > Default)
export function createPageState(storageKey, defaults) {
  function read() {
    let saved = {};
    try { saved = JSON.parse(localStorage.getItem(storageKey) || "{}"); } catch {}
    const params = Object.fromEntries(new URLSearchParams(window.location.search));
    return { ...defaults, ...saved, ...params };
  }

  function write(patch, { push = false } = {}) {
    const next = { ...read(), ...patch };
    try { localStorage.setItem(storageKey, JSON.stringify(next)); } catch {}
    const url = new URL(window.location.href);
    for (const [k, v] of Object.entries(next)) {
      if (v === undefined || v === null || v === "" || String(v) === String(defaults[k])) {
        url.searchParams.delete(k);
      } else {
        url.searchParams.set(k, String(v));
      }
    }
    try {
      window.history[push ? "pushState" : "replaceState"](next, "", url);
    } catch {}
    return next;
  }

  return { read, write };
}

const SVG = {
  video: `<svg class="icon" viewBox="0 0 24 24"><path d="m16 13 5.223 3.482a.5.5 0 0 0 .777-.416V7.87a.5.5 0 0 0-.752-.432L16 10.5"/><rect x="2" y="6" width="14" height="12" rx="2"/></svg>`,
  image: `<svg class="icon" viewBox="0 0 24 24"><rect width="18" height="18" x="3" y="3" rx="2" ry="2"/><circle cx="9" cy="9" r="2"/><path d="m21 15-3.086-3.086a2 2 0 0 0-2.828 0L6 21"/></svg>`,
  audio: `<svg class="icon" viewBox="0 0 24 24"><path d="M9 18V5l12-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="18" cy="16" r="3"/></svg>`,
  grip: `<svg class="icon" viewBox="0 0 24 24"><circle cx="9" cy="5" r="1"/><circle cx="9" cy="12" r="1"/><circle cx="9" cy="19" r="1"/><circle cx="15" cy="5" r="1"/><circle cx="15" cy="12" r="1"/><circle cx="15" cy="19" r="1"/></svg>`,
  thumb: `<svg class="icon" viewBox="0 0 24 24"><path d="M7 10v12"/><path d="M15 5.88 14 10h5.83a2 2 0 0 1 1.92 2.56l-2.33 8A2 2 0 0 1 17.5 22H4a2 2 0 0 1-2-2v-8a2 2 0 0 1 2-2h2.76a2 2 0 0 0 1.79-1.11L12 2a3.13 3.13 0 0 1 3 3.88Z"/></svg>`,
  lock: `<svg class="icon" viewBox="0 0 24 24"><rect width="18" height="11" x="3" y="11" rx="2" ry="2"/><path d="M7 11V7a5 5 0 0 1 10 0v4"/></svg>`,
  unlock: `<svg class="icon" viewBox="0 0 24 24"><rect width="18" height="11" x="3" y="11" rx="2" ry="2"/><path d="M7 11V7a5 5 0 0 1 9.9-1"/></svg>`,
  comment: `<svg class="icon" viewBox="0 0 24 24"><path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/></svg>`,
  mic: `<svg class="icon" viewBox="0 0 24 24"><path d="M12 2a3 3 0 0 0-3 3v7a3 3 0 0 0 6 0V5a3 3 0 0 0-3-3Z"/><path d="M19 10v2a7 7 0 0 1-14 0v-2"/><line x1="12" x2="12" y1="19" y2="22"/></svg>`,
  history: `<svg class="icon" viewBox="0 0 24 24"><path d="M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8"/><path d="M3 3v5h5"/><path d="M12 7v5l4 2"/></svg>`,
  check: `<svg class="icon" viewBox="0 0 24 24"><polyline points="20 6 9 17 4 12"/></svg>`,
  refresh: `<svg class="icon" viewBox="0 0 24 24"><path d="M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8"/><path d="M21 3v5h-5"/><path d="M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16"/><path d="M8 16H3v5"/></svg>`,
  clock: `<svg class="icon" viewBox="0 0 24 24"><circle cx="12" cy="12" r="10"/><polyline points="12 6 12 12 16 14"/></svg>`,
  pause: `<svg class="icon" viewBox="0 0 24 24"><circle cx="12" cy="12" r="10"/><line x1="10" x2="10" y1="9" y2="15"/><line x1="14" x2="14" y1="9" y2="15"/></svg>`,
  copy: `<svg class="icon" viewBox="0 0 24 24"><rect width="14" height="14" x="8" y="8" rx="2" ry="2"/><path d="M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2"/></svg>`
};

const DOW_EN = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
const DOW_IT = ["Dom", "Lun", "Mar", "Mer", "Gio", "Ven", "Sab"];

function escapeHtml(str) {
  return String(str ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
}

function formatSec(sec) {
  if (sec === null || sec === undefined || Number.isNaN(Number(sec))) return "";
  const s = Number(sec);
  const m = Math.floor(s / 60);
  const rem = (s % 60).toFixed(1).padStart(4, "0");
  return `${String(m).padStart(2, "0")}:${rem}`;
}

// Wall-clock elapsed as mm:ss (or h:mm:ss); "--:--" when unknown
function formatClock(sec) {
  if (sec === null || sec === undefined || !Number.isFinite(Number(sec))) return "--:--";
  const s = Math.max(0, Math.floor(Number(sec)));
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const r = String(s % 60).padStart(2, "0");
  return h > 0 ? `${h}:${String(m).padStart(2, "0")}:${r}` : `${String(m).padStart(2, "0")}:${r}`;
}

// Compact final duration: "52s", "1m 05s", "1h 02m"
function formatDuration(sec) {
  const s = Math.max(0, Math.round(Number(sec)));
  if (s < 60) return `${s}s`;
  if (s < 3600) return `${Math.floor(s / 60)}m ${String(s % 60).padStart(2, "0")}s`;
  return `${Math.floor(s / 3600)}h ${String(Math.floor((s % 3600) / 60)).padStart(2, "0")}m`;
}

function elapsedSince(isoStr) {
  const started = Date.parse(isoStr || "");
  if (Number.isNaN(started)) return null;
  return Math.max(0, (Date.now() - started) / 1000);
}

function formatDateGrid(isoStr, lang) {
  const d = new Date(isoStr);
  if (Number.isNaN(d.getTime())) return `<span class="date-iso">-</span>`;
  const dowArr = lang === "it" ? DOW_IT : DOW_EN;
  const dow = dowArr[d.getDay()];
  const isWknd = d.getDay() === 0 || d.getDay() === 6;
  const yyyy = d.getFullYear();
  const mm = String(d.getMonth() + 1).padStart(2, "0");
  const dd = String(d.getDate()).padStart(2, "0");
  const hh = String(d.getHours()).padStart(2, "0");
  const mi = String(d.getMinutes()).padStart(2, "0");
  return `<span class="date-grid"><span class="date-dow ${isWknd ? "date-dow--wknd" : ""}">${dow}</span><span class="date-iso">${yyyy}-${mm}-${dd}</span><span class="date-time">${hh}:${mi}</span></span>`;
}

function statusClass(status) {
  if (status === "done" || status === "verified") return "status-badge--done";
  if (status === "failed") return "status-badge--failed";
  if (status === "in_progress" || status === "polling") return "status-badge--running";
  return "status-badge--pending";
}

function showToast(msg) {
  const host = document.getElementById("toast-host");
  if (!host) return;
  const el = document.createElement("div");
  el.className = "toast";
  el.textContent = msg;
  host.appendChild(el);
  setTimeout(() => el.remove(), 3500);
}

// Reusable Push-to-Talk Voice Recorder (MediaRecorder -> POST /api/transcribe -> fills target input)
function attachVoiceRecorder(button, targetInput, getLang) {
  let recorder = null;
  let chunks = [];

  button.addEventListener("click", async () => {
    const t = I18N[getLang()] || I18N.en;
    if (recorder && recorder.state === "recording") {
      recorder.stop();
      return;
    }

    if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
      showToast("Microphone API unavailable in this browser context.");
      return;
    }

    try {
      const stream = await navigator.mediaDevices.getUserMedia({ audio: true });
      const mimeType = MediaRecorder.isTypeSupported("audio/webm") ? "audio/webm" : "";
      recorder = new MediaRecorder(stream, mimeType ? { mimeType } : undefined);
      chunks = [];

      recorder.ondataavailable = (e) => { if (e.data.size > 0) chunks.push(e.data); };
      recorder.onstop = async () => {
        stream.getTracks().forEach((tr) => tr.stop());
        button.classList.remove("pill-btn--recording");
        const label = button.querySelector("span");
        if (label) label.textContent = t.btn_voice;

        const blob = new Blob(chunks, { type: recorder.mimeType || "audio/webm" });
        if (blob.size === 0) return;

        showToast(t.transcribing);
        const fd = new FormData();
        fd.append("audio", blob, "voice.webm");
        try {
          const res = await fetch("/api/transcribe", { method: "POST", body: fd });
          const data = await res.json();
          if (data.text) {
            targetInput.value = targetInput.value ? `${targetInput.value} ${data.text}` : data.text;
            targetInput.focus();
          } else if (data.error) {
            showToast(data.error);
          }
        } catch (err) {
          showToast(`Transcribe error: ${err.message}`);
        }
      };

      recorder.start();
      button.classList.add("pill-btn--recording");
      const label = button.querySelector("span");
      if (label) label.textContent = t.recording;
    } catch (err) {
      showToast(`Mic error: ${err.message}`);
    }
  });
}

function applyThemeAndLang(state) {
  document.documentElement.dataset.theme = state.theme || "dark";
  document.documentElement.lang = state.lang || "en";
  document.querySelectorAll("[data-lang]").forEach((btn) => {
    const active = btn.dataset.lang === (state.lang || "en");
    btn.setAttribute("aria-checked", String(active));
    btn.setAttribute("aria-pressed", String(active));
  });

  const dict = I18N[state.lang] || I18N.en;
  document.querySelectorAll("[data-i18n]").forEach((el) => {
    const key = el.getAttribute("data-i18n");
    if (dict[key]) el.textContent = dict[key];
  });

  const dirInput = document.getElementById("director-input");
  if (dirInput) dirInput.placeholder = dict.director_placeholder;
}

async function hydrateFooter() {
  try {
    const res = await fetch("/api/health");
    const data = await res.json();
    const vEl = document.getElementById("footer-version");
    const eEl = document.getElementById("footer-env");
    const bugEl = document.getElementById("add-bug-link");
    if (vEl && data.version) vEl.textContent = `v${data.version}`;
    if (eEl && data.env) eEl.textContent = `ENV: ${data.env}`;
    if (bugEl && data.repo_url) {
      const body = encodeURIComponent(`URL: ${window.location.href}\nVersion: v${data.version}\nENV: ${data.env}\n`);
      bugEl.href = `${data.repo_url}/issues/new?title=Arneis+Studio+Bug&body=${body}`;
    }
  } catch {}
}

// ============================================================
// PAGE 1: SYNOPTIC OVERVIEW (synoptic.html)
// ============================================================
async function initSynoptic() {
  const pageState = createPageState("arneis_synoptic_state", {
    lang: "en",
    theme: "dark",
    kind: "all",
    remux: "0",
    q: ""
  });

  let allProjects = [];
  const tbody = document.getElementById("projects-tbody");
  const searchInput = document.getElementById("global-search");
  const remuxBtn = document.getElementById("remux-filter");
  const remuxBox = document.getElementById("remux-filter-box");

  function render() {
    const st = pageState.read();
    applyThemeAndLang(st);
    const dict = I18N[st.lang] || I18N.en;

    searchInput.value = st.q || "";
    document.querySelectorAll("[data-kind]").forEach((btn) => {
      const active = btn.dataset.kind === st.kind;
      btn.setAttribute("aria-checked", String(active));
      btn.setAttribute("aria-pressed", String(active));
    });
    const remuxOn = st.remux === "1";
    remuxBtn.setAttribute("aria-checked", String(remuxOn));
    remuxBox.textContent = remuxOn ? "✓" : "";

    const q = (st.q || "").toLowerCase();
    const filtered = allProjects.filter((p) => {
      if (st.kind !== "all" && p.kind !== st.kind) return false;
      if (remuxOn && !p.needs_remux) return false;
      if (q && !`${p.title} ${p.id} ${p.kind}`.toLowerCase().includes(q)) return false;
      return true;
    });

    if (filtered.length === 0) {
      tbody.innerHTML = `<tr><td colspan="7" style="color: var(--text-muted); text-align: center; padding: 20px;">${escapeHtml(dict.empty_projects)}</td></tr>`;
      return;
    }

    tbody.innerHTML = filtered.map((p) => {
      const iconSvg = p.kind === "VideoProject" ? SVG.video : SVG.image;
      const pct = p.asset_count > 0 ? `${p.done_count}/${p.asset_count}` : "-";
      const costClass = p.total_cost_usd > 10 ? "num-chip--warn" : "num-chip--neutral";
      const stCls = statusClass(p.running ? "in_progress" : p.status);
      const stLabel = p.running ? "running" : (p.needs_remux ? "needs_remux" : p.status);
      const href = `/studio.html?project=${encodeURIComponent(p.id)}&lang=${encodeURIComponent(st.lang)}&theme=${encodeURIComponent(st.theme)}`;
      return `
        <tr data-href="${href}">
          <td style="color: var(--text-muted);">${iconSvg}</td>
          <td>${formatDateGrid(p.updated_at, st.lang)}</td>
          <td><strong>${escapeHtml(p.title)}</strong> <span style="color: var(--text-dim); font-size: 11px;">${escapeHtml(p.id)}</span></td>
          <td style="color: var(--text-muted);">${escapeHtml(p.kind)}</td>
          <td><span class="num-chip ${p.done_count === p.asset_count && p.asset_count > 0 ? "num-chip--ok" : "num-chip--warn"}">${pct}</span></td>
          <td><span class="num-chip ${costClass}">$${Number(p.total_cost_usd || 0).toFixed(2)}</span></td>
          <td><span class="status-badge ${stCls}">${p.status === "done" && !p.needs_remux ? SVG.check : ""} ${escapeHtml(stLabel)}</span></td>
        </tr>`;
    }).join("");

    tbody.querySelectorAll("tr[data-href]").forEach((row) => {
      row.addEventListener("click", () => { window.location.href = row.dataset.href; });
    });
  }

  // Controls
  searchInput.addEventListener("input", () => { pageState.write({ q: searchInput.value }); render(); });
  document.addEventListener("keydown", (e) => {
    if (e.key === "/" && document.activeElement.tagName !== "INPUT" && document.activeElement.tagName !== "TEXTAREA") {
      e.preventDefault();
      searchInput.focus();
    }
  });
  document.querySelectorAll("[data-kind]").forEach((btn) => {
    btn.addEventListener("click", () => { pageState.write({ kind: btn.dataset.kind }); render(); });
  });
  remuxBtn.addEventListener("click", () => {
    const cur = pageState.read().remux === "1";
    pageState.write({ remux: cur ? "0" : "1" });
    render();
  });
  document.querySelectorAll("[data-lang]").forEach((btn) => {
    btn.addEventListener("click", () => { pageState.write({ lang: btn.dataset.lang }); render(); });
  });
  document.getElementById("theme-toggle").addEventListener("click", () => {
    const cur = pageState.read().theme;
    pageState.write({ theme: cur === "dark" ? "light" : "dark" });
    render();
  });

  render();
  const res = await fetch("/api/projects");
  const data = await res.json();
  allProjects = data.projects || [];
  render();
}

// ============================================================
// PAGE 2: MOVIOLA & DIRECTOR STUDIO (studio.html)
// ============================================================
async function initStudio() {
  const pageState = createPageState("arneis_studio_state", {
    project: "",
    lang: "en",
    theme: "dark",
    q: "",
    logs: "0"
  });

  let currentProject = null;
  let openComments = new Set();
  let openTakes = new Set();
  let draggedAssetId = null;
  let sseSource = null;
  let modelsCatalog = null;
  let lastRenderSig = null;
  const cardCache = new Map(); // assetId -> { sig, el }

  // Fields that change without any visible effect on a card (or are updated locally) must not trigger a rebuild.
  function assetSignature(asset, st) {
    const { poster_time_sec, eta_sec, eta_samples, ...stable } = asset; // eslint-disable-line no-unused-vars
    return JSON.stringify([stable, st.lang, openComments.has(asset.id), openTakes.has(asset.id)]);
  }

  function projectSignature(st) {
    if (!currentProject) return null;
    const { updated_at, job, ...rest } = currentProject; // eslint-disable-line no-unused-vars
    const jobStable = job ? { running: job.running, command: job.command, exit_code: job.exit_code } : null;
    return JSON.stringify([rest, jobStable, st.lang, st.theme, st.q, st.logs, [...openComments], [...openTakes], !!modelsCatalog]);
  }

  const grid = document.getElementById("storyboard-grid");
  const searchInput = document.getElementById("global-search");
  const remuxBtn = document.getElementById("remux-btn");
  const logsToggle = document.getElementById("logs-toggle");
  const logsPanel = document.getElementById("logs-panel");
  const logsPre = document.getElementById("logs-pre");
  const directorInput = document.getElementById("director-input");
  const directorMic = document.getElementById("director-mic-btn");
  const directorSend = document.getElementById("director-send-btn");
  const confirmBanner = document.getElementById("director-confirm");

  attachVoiceRecorder(directorMic, directorInput, () => pageState.read().lang);

  async function loadProject() {
    const st = pageState.read();
    if (!st.project) {
      const listRes = await fetch("/api/projects");
      const listData = await listRes.json();
      if (listData.projects && listData.projects.length > 0) {
        pageState.write({ project: listData.projects[0].id });
      } else {
        grid.innerHTML = `<p style="color: var(--text-muted);">No projects available.</p>`;
        return;
      }
    }
    const projId = pageState.read().project;
    const res = await fetch(`/api/projects/${encodeURIComponent(projId)}`);
    if (!res.ok) {
      grid.innerHTML = `<p style="color: var(--bad);">Project '${escapeHtml(projId)}' not found.</p>`;
      return;
    }
    currentProject = await res.json();
    renderStudio();
    connectSSE(projId);
  }

  function connectSSE(projId) {
    if (sseSource) sseSource.close();
    const ssePill = document.getElementById("sse-pill");
    sseSource = new EventSource(`/api/projects/${encodeURIComponent(projId)}/events`);
    sseSource.onopen = () => {
      ssePill.textContent = "LIVE";
      ssePill.className = "num-chip num-chip--ok";
    };
    sseSource.addEventListener("state", (e) => {
      try {
        currentProject = JSON.parse(e.data);
        renderStudio();
      } catch {}
    });
    sseSource.addEventListener("log", (e) => {
      try {
        const { line } = JSON.parse(e.data);
        appendLogLine(line);
      } catch {}
    });
    sseSource.onerror = () => {
      ssePill.textContent = "RECONNECT";
      ssePill.className = "num-chip num-chip--warn";
    };
  }

  // CLI log line: errors in red, prefixed with the card they belong to (scene_N / Scene N)
  function appendLogLine(rawLine) {
    const line = String(rawLine ?? "");
    const isError = /❌|\bError:/i.test(line);
    let prefix = "";
    if (isError) {
      const m = line.match(/\bscene[_ ](\d+)\b/i);
      if (m) {
        const a = ((currentProject && currentProject.assets) || []).find((x) => x.id === `scene_${m[1]}`);
        prefix = a ? `[#${a.position} · ${a.label}] ` : `[scene_${m[1]}] `;
      }
    }
    const span = document.createElement("span");
    span.className = isError ? "log-line log-line--error" : "log-line";
    span.textContent = `${prefix}${line}`;
    if (logsPre.childNodes.length > 0) logsPre.appendChild(document.createTextNode("\n"));
    logsPre.appendChild(span);
    logsPre.scrollTop = logsPre.scrollHeight;
  }

  function renderStudio() {
    const st = pageState.read();
    const sig = projectSignature(st);
    if (sig !== null && sig === lastRenderSig) return; // nothing visible changed: keep DOM (and playing media) intact
    lastRenderSig = sig;

    applyThemeAndLang(st);
    const dict = I18N[st.lang] || I18N.en;
    if (document.activeElement !== searchInput) searchInput.value = st.q || "";

    const showLogs = st.logs === "1";
    logsToggle.setAttribute("aria-pressed", String(showLogs));
    logsPanel.classList.toggle("hidden", !showLogs);

    if (!currentProject) return;

    document.getElementById("project-title").textContent = currentProject.title;
    document.getElementById("project-kind-chip").textContent = currentProject.kind;
    document.getElementById("cost-pill").textContent = `$${Number(currentProject.total_cost_usd || 0).toFixed(2)}`;

    const stBadge = document.getElementById("project-status-badge");
    const isRunning = currentProject.job && currentProject.job.running;
    stBadge.className = `status-badge ${statusClass(isRunning ? "in_progress" : currentProject.status)}`;
    stBadge.textContent = isRunning ? "running" : currentProject.status;

    remuxBtn.classList.toggle("pill-btn--warn", !!currentProject.needs_remux);

    if (currentProject.job) {
      document.getElementById("job-cmd-label").textContent = currentProject.job.running
        ? `Running: ${currentProject.job.command}`
        : (currentProject.job.command ? `Last: ${currentProject.job.command} (exit ${currentProject.job.exit_code})` : "Idle");
      if (currentProject.job.logs && currentProject.job.logs.length > 0 && !logsPre.textContent) {
        currentProject.job.logs.forEach((l) => appendLogLine(l));
      }
    }

    renderModelPicker(dict);

    // Montage / Music panel: keep the same <video>/<audio> nodes; only touch src when the media URL changes.
    const montagePanel = document.getElementById("montage-panel");
    const montageContent = document.getElementById("montage-content");
    const hasPrimary = currentProject.primary_media_url && currentProject.primary_media_type === "video";
    const hasMusic = currentProject.background_music && currentProject.background_music.has_media;
    if (hasPrimary || hasMusic) {
      montagePanel.classList.remove("hidden");
      syncMontageMedia(montageContent, hasPrimary ? currentProject.primary_media_url : null, hasMusic ? currentProject.background_music.media_url : null);
      const mStatus = document.getElementById("montage-status");
      mStatus.className = `status-badge ${currentProject.needs_remux ? "status-badge--running" : "status-badge--done"}`;
      mStatus.textContent = currentProject.needs_remux ? "needs remux" : "up to date";
    } else {
      montagePanel.classList.add("hidden");
    }

    // Storyboard Cards (keyed, incremental: only rebuild cards whose signature changed)
    const q = (st.q || "").toLowerCase();
    const assets = (currentProject.assets || []).filter((a) => {
      if (!q) return true;
      return `${a.label} ${a.id} ${a.description} ${a.feedback || ""}`.toLowerCase().includes(q);
    });

    Array.from(grid.children).forEach((child) => { if (!child.dataset.assetId) child.remove(); });
    const wanted = new Set(assets.map((a) => a.id));
    for (const [id, entry] of cardCache) {
      if (!wanted.has(id)) {
        entry.el.remove();
        cardCache.delete(id);
      }
    }

    assets.forEach((asset, idx) => {
      const aSig = assetSignature(asset, st);
      let entry = cardCache.get(asset.id);
      if (!entry || entry.sig !== aSig) {
        const fresh = buildAssetCard(asset, dict, st);
        if (entry) {
          // Preserve an in-progress comment draft across rebuilds
          const oldTa = entry.el.querySelector(".comment-form textarea");
          const newTa = fresh.querySelector(".comment-form textarea");
          if (oldTa && newTa && oldTa.value) newTa.value = oldTa.value;
          if (entry.el.parentNode === grid) grid.replaceChild(fresh, entry.el);
        }
        entry = { sig: aSig, el: fresh };
        cardCache.set(asset.id, entry);
      }
      // Move only when out of place (detaching a playing <video> would pause/reload it)
      const atIdx = grid.children[idx];
      if (atIdx !== entry.el) grid.insertBefore(entry.el, atIdx || null);
    });
  }

  function syncMontageMedia(host, videoUrl, musicUrl) {
    let video = host.querySelector("video[data-montage-video]");
    if (videoUrl) {
      if (!video) {
        video = document.createElement("video");
        video.dataset.montageVideo = "1";
        video.controls = true;
        video.preload = "metadata";
        video.style.cssText = "max-height: 180px; border-radius: 8px; background: #000;";
        host.prepend(video);
      }
      if (video.getAttribute("src") !== videoUrl) video.setAttribute("src", videoUrl);
    } else if (video) {
      video.remove();
    }

    let music = host.querySelector("[data-montage-music]");
    if (musicUrl) {
      if (!music) {
        music = document.createElement("div");
        music.dataset.montageMusic = "1";
        music.innerHTML = `<div style="font-size: 12px; color: var(--text-muted); margin-bottom: 4px;">${SVG.audio} Background Music</div><audio controls preload="metadata"></audio>`;
        host.appendChild(music);
      }
      const audio = music.querySelector("audio");
      if (audio.getAttribute("src") !== musicUrl) audio.setAttribute("src", musicUrl);
    } else if (music) {
      music.remove();
    }
  }

  // ---- Model selector (etc/models.yaml via /api/models; selection persisted per project in .state.yaml) ----
  async function loadModelsCatalog() {
    try {
      const res = await fetch("/api/models");
      if (res.ok) modelsCatalog = await res.json();
    } catch {}
    lastRenderSig = null;
    renderStudio();
  }

  function renderModelPicker(dict) {
    const picker = document.getElementById("model-picker");
    if (!picker) return;
    picker.classList.toggle("hidden", !modelsCatalog);
    if (!modelsCatalog) return;

    picker.querySelectorAll("select[data-model-kind]").forEach((sel) => {
      const kind = sel.dataset.modelKind;
      const kindData = (modelsCatalog.kinds || {})[kind] || { models: [] };
      const current = (currentProject.models || {})[kind] || kindData.default;
      const optsHtml = (kindData.models || []).map((m) => {
        const supported = m.supported !== false;
        const parts = [m.label || m.id];
        if (m.cost_tier) parts.push(m.cost_tier);
        if (m.max_seconds) parts.push(`${m.max_seconds}s`);
        const text = `${parts.join(" · ")}${supported ? "" : ` ${dict.model_not_wired}`}`;
        return `<option value="${escapeHtml(m.id)}" ${supported ? "" : "disabled"} ${m.id === current ? "selected" : ""} title="${escapeHtml(`${m.id} — ${m.notes || ""}`)}">${escapeHtml(text)}</option>`;
      }).join("");
      if (sel.dataset.optsHtml !== optsHtml) {
        sel.innerHTML = optsHtml;
        sel.dataset.optsHtml = optsHtml;
      }
      if (sel.value !== current) sel.value = current;
      const curModel = (kindData.models || []).find((m) => m.id === current);
      sel.title = curModel ? `${curModel.id} — ${curModel.notes || ""}` : String(current || "");
    });

    const badge = document.getElementById("models-stale-badge");
    if (badge) {
      badge.classList.toggle("hidden", !modelsCatalog.stale);
      if (modelsCatalog.stale) {
        badge.textContent = dict.models_stale.replace("{n}", String(modelsCatalog.age_days ?? "?"));
        badge.title = modelsCatalog.warning || `etc/models.yaml updated_at ${modelsCatalog.updated_at || "?"} (max ${modelsCatalog.max_age_days} days)`;
      }
    }
  }

  async function setProjectModel(kind, modelId) {
    const projId = pageState.read().project;
    const dict = I18N[pageState.read().lang] || I18N.en;
    let data = {};
    try {
      const res = await fetch(`/api/projects/${encodeURIComponent(projId)}/models`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ [kind]: modelId })
      });
      try { data = await res.json(); } catch {}
      if (!res.ok) {
        showToast(`${dict.model_save_failed}: ${data.error || `HTTP ${res.status}`}`);
      } else {
        showToast(`${dict.model_saved}: ${kind} = ${modelId}`);
      }
    } catch (err) {
      showToast(`${dict.model_save_failed}: ${err.message}`);
    }
    const projRes = await fetch(`/api/projects/${encodeURIComponent(projId)}`);
    if (projRes.ok) {
      currentProject = await projRes.json();
      lastRenderSig = null;
      renderStudio();
    }
  }

  document.querySelectorAll("#model-picker select[data-model-kind]").forEach((sel) => {
    sel.addEventListener("change", () => setProjectModel(sel.dataset.modelKind, sel.value));
  });

  function buildAssetCard(asset, dict, st) {
    const card = document.createElement("article");
    card.className = `asset-card ${asset.locked ? "asset-card--locked" : ""}`;
    card.dataset.assetId = asset.id;
    card.draggable = true;

    const isFailed = asset.status === "failed";
    const isRunning = asset.status === "in_progress" || asset.status === "polling";
    const isPending = !isFailed && (!asset.has_media || ["pending", "in_progress", "polling"].includes(asset.status));
    const isFinished = ["done", "verified", "failed", "done_with_warnings"].includes(asset.status);
    const canRegenerate = asset.media_type === "video" || asset.media_type === "image";
    const etaSec = Number(asset.eta_sec || 60);
    const startedIso = asset.started_at || "";
    const initialElapsed = elapsedSince(startedIso);
    let finalDurationSec = null;
    if (isFinished && asset.started_at && asset.finished_at) {
      const d = (Date.parse(asset.finished_at) - Date.parse(asset.started_at)) / 1000;
      if (Number.isFinite(d) && d >= 0) finalDurationSec = d;
    }
    const modelId = asset.model || "unknown model";
    const keyframeLabel = asset.poster_time_sec != null ? formatSec(asset.poster_time_sec) : "";
    const evalChip = asset.eval_score != null
      ? `<span class="num-chip ${asset.eval_score >= 7 ? "num-chip--ok" : "num-chip--bad"}">${asset.eval_score}/10</span>`
      : "";

    let mediaHtml = "";
    if (isFailed) {
      const rawErr = asset.error || dict.err_unknown;
      const isPolicy = /third-party content providers|content polic|safety|responsible ai/i.test(rawErr);
      mediaHtml = `
        <div class="media-error">
          <div class="media-error-title">${escapeHtml(isPolicy ? dict.err_policy_title : dict.err_generic_title)}</div>
          <div class="media-error-raw">
            <pre class="media-error-msg">${escapeHtml(rawErr)}</pre>
            <button type="button" class="icon-btn media-error-copy" data-action="copy-error" title="${escapeHtml(dict.err_copy)}" aria-label="${escapeHtml(dict.err_copy)}">${SVG.copy}</button>
          </div>
          ${asset.error_hint ? `<div class="media-error-hint">${escapeHtml(asset.error_hint)}</div>` : ""}
          ${canRegenerate ? `<button type="button" class="pill-btn pill-btn--primary media-error-regen" data-action="regenerate-inline">${SVG.refresh} <span>${escapeHtml(dict.regenerate)}</span></button>` : ""}
        </div>`;
    } else if (isPending && isRunning) {
      const waitMsg = asset.status === "polling" ? dict.polling : dict.generating;
      mediaHtml = `
        <div class="media-skeleton">
          <div class="spinner"></div>
          <div style="font-size: 12.5px; font-weight: 600;">${escapeHtml(waitMsg)}</div>
          <div class="eta-wrap" data-progress data-started="${escapeHtml(startedIso)}" data-eta="${etaSec}">
            <div class="eta-bar"><div class="eta-fill"></div></div>
            <div class="eta-label">${formatClock(initialElapsed)} / ~${formatClock(etaSec)}</div>
          </div>
          ${asset.feedback ? `<div style="font-size: 11.5px; color: var(--accent);">"${escapeHtml(asset.feedback)}"</div>` : ""}
        </div>`;
    } else if (isPending) {
      // Calm, static placeholder: not started yet (no spinner, no shimmer)
      mediaHtml = `
        <div class="media-idle">
          <span class="media-idle-icon">${asset.media_type === "image" ? SVG.image : (asset.media_type === "audio" ? SVG.audio : SVG.video)}</span>
          <span class="media-idle-label">${escapeHtml(dict.not_started)}</span>
          ${asset.feedback ? `<div class="media-idle-feedback">"${escapeHtml(asset.feedback)}"</div>` : ""}
        </div>`;
    } else if (asset.media_type === "video") {
      mediaHtml = `
        <video src="${asset.media_url}" controls preload="metadata" playsinline></video>
        <span class="keyframe-pill ${keyframeLabel ? "" : "hidden"}" data-keyframe-pill>${keyframeLabel ? `t = ${keyframeLabel}` : ""}</span>`;
    } else if (asset.media_type === "image") {
      mediaHtml = `<img src="${asset.media_url}" alt="${escapeHtml(asset.label)}">`;
    } else {
      mediaHtml = `<audio controls src="${asset.media_url}" style="width: 90%;"></audio>`;
    }

    const commentsOpen = openComments.has(asset.id);
    const takesOpen = openTakes.has(asset.id);
    const historyCount = (asset.feedback_history || []).length;
    const takesCount = (asset.trash_takes || []).length;

    let clockHtml = "";
    if (isRunning) {
      clockHtml = `<span class="card-clock card-clock--live" data-clock data-started="${escapeHtml(startedIso)}" title="${escapeHtml(dict.elapsed_title)}">${SVG.clock}<span data-clock-text>${formatClock(initialElapsed)}</span></span>`;
    } else if (finalDurationSec !== null) {
      clockHtml = `<span class="card-clock" title="${escapeHtml(dict.duration_title)}">${SVG.clock}<span>${escapeHtml(dict.took)} ${formatDuration(finalDurationSec)}</span></span>`;
    }
    const etaTitle = `ETA self-calibrated on ${Number(asset.eta_samples || 0)} past runs`;
    const etaText = `ETA ~${formatDuration(etaSec)}${asset.eta_samples ? ` (n=${Number(asset.eta_samples)})` : ` (${dict.eta_default})`}`;

    card.innerHTML = `
      <div class="card-head">
        <span class="drag-handle" title="Drag to reorder">${SVG.grip} #${asset.position} · ${escapeHtml(asset.label)}</span>
        <div class="card-head-meta">
          ${clockHtml}
          ${evalChip}
          <span class="model-chip model-chip--head" title="${escapeHtml(modelId)}">${escapeHtml(modelId)}</span>
          <span class="status-badge ${statusClass(asset.status)}">${escapeHtml(asset.status)}</span>
        </div>
      </div>
      <div class="card-media">${mediaHtml}</div>
      <div class="card-body">
        <div class="eta-meta" title="${escapeHtml(etaTitle)}">${etaText}</div>
        <p class="card-desc" title="${escapeHtml(asset.description)}">${escapeHtml(asset.description)}</p>
      </div>
      <div class="card-actions">
        <button type="button" class="pill-btn ${asset.approved ? "pill-btn--ok" : ""}" data-action="approve" aria-pressed="${asset.approved}">
          ${SVG.thumb} <span>${dict.approve}</span>
        </button>
        <button type="button" class="pill-btn ${asset.locked ? "pill-btn--ok" : ""}" data-action="lock" aria-pressed="${asset.locked}">
          ${asset.locked ? SVG.lock : SVG.unlock} <span>${dict.lock}</span>
        </button>
        <button type="button" class="pill-btn" data-action="toggle-comment" aria-pressed="${commentsOpen}">
          ${SVG.comment} <span>${dict.comment}${historyCount ? ` (${historyCount})` : ""}</span>
        </button>
        ${takesCount > 0 ? `<button type="button" class="pill-btn" data-action="toggle-takes" aria-pressed="${takesOpen}">${SVG.history} <span>${dict.takes} (${takesCount})</span></button>` : ""}
        ${canRegenerate ? `<button type="button" class="pill-btn" data-action="regenerate" ${isRunning ? "disabled" : ""} title="${escapeHtml(isRunning ? dict.regenerate_busy : dict.regenerate)}">${SVG.refresh} <span>${dict.regenerate}</span></button>` : ""}
      </div>
      <div class="comment-drawer ${commentsOpen ? "" : "hidden"}">
        <div class="comment-list">
          ${(asset.feedback_history || []).map((c) => `
            <div class="comment-item">
              <div class="comment-meta">${escapeHtml(c.ts || "")}</div>
              <div>${escapeHtml(c.text || c)}</div>
            </div>`).join("")}
        </div>
        <div class="comment-form">
          <textarea placeholder="${escapeHtml(dict.comment_placeholder)}"></textarea>
          <div class="comment-form-actions">
            <button type="button" class="pill-btn" data-action="card-mic">${SVG.mic} <span>${dict.voice_comment}</span></button>
            <button type="button" class="pill-btn pill-btn--primary" data-action="submit-comment">${dict.send_redo}</button>
          </div>
        </div>
      </div>
      <div class="takes-drawer ${takesOpen ? "" : "hidden"}">
        ${(asset.trash_takes || []).map((tk) => `
          <div class="take-row">
            <a href="${tk.url}" target="_blank" rel="noopener">${escapeHtml(tk.id)}</a>
            <button type="button" class="pill-btn" data-action="restore-take" data-take-id="${escapeHtml(tk.id)}">${dict.restore}</button>
          </div>`).join("")}
      </div>
    `;

    // Wire <video> keyframe restoration + pause-at-t_n persistence
    const videoEl = card.querySelector("video");
    const pillEl = card.querySelector("[data-keyframe-pill]");
    if (videoEl) {
      if (asset.poster_time_sec != null && asset.poster_time_sec > 0) {
        videoEl.addEventListener("loadedmetadata", () => {
          try {
            if (asset.poster_time_sec < videoEl.duration) {
              videoEl.currentTime = asset.poster_time_sec;
            }
          } catch {}
        }, { once: true });
      }
      let everPlayed = false;
      videoEl.addEventListener("play", () => { everPlayed = true; });
      videoEl.addEventListener("pause", () => {
        // Ignore synthetic pauses from DOM churn (detached node) or never-played elements at t=0
        if (!videoEl.isConnected || !card.isConnected) return;
        if (!everPlayed && videoEl.currentTime === 0) return;
        const t = Number(videoEl.currentTime.toFixed(2));
        if (asset.poster_time_sec != null && Number(asset.poster_time_sec) === t) return;
        asset.poster_time_sec = t;
        if (pillEl) {
          pillEl.textContent = `t = ${formatSec(t)}`;
          pillEl.classList.remove("hidden");
        }
        updateAssetState(asset.id, { poster_time_sec: t });
      });
    }

    // Wire Drag & Drop with EXACT paused video frame (<canvas>) as Drag Ghost!
    card.addEventListener("dragstart", (e) => {
      draggedAssetId = asset.id;
      card.classList.add("dragging");
      e.dataTransfer.effectAllowed = "move";
      e.dataTransfer.setData("text/plain", asset.id);

      const mediaSource = card.querySelector("video") || card.querySelector("img");
      if (mediaSource) {
        try {
          const canvas = document.createElement("canvas");
          canvas.width = 220;
          canvas.height = 124;
          const ctx = canvas.getContext("2d");
          ctx.fillStyle = "#0f1115";
          ctx.fillRect(0, 0, canvas.width, canvas.height);
          ctx.drawImage(mediaSource, 0, 0, canvas.width, canvas.height);
          // Overlay label + exact paused timestamp t_n
          ctx.fillStyle = "rgba(15, 17, 21, 0.82)";
          ctx.fillRect(6, canvas.height - 26, canvas.width - 12, 20);
          ctx.fillStyle = "#38bdf8";
          ctx.font = "bold 11px Inter, sans-serif";
          const tLabel = videoEl ? ` · t=${formatSec(videoEl.currentTime)}` : "";
          ctx.fillText(`#${asset.position} ${asset.label}${tLabel}`, 12, canvas.height - 12);
          // Attach offscreen briefly so browser snapshots the canvas cleanly
          canvas.style.position = "fixed";
          canvas.style.top = "-9999px";
          document.body.appendChild(canvas);
          e.dataTransfer.setDragImage(canvas, 110, 62);
          setTimeout(() => canvas.remove(), 0);
        } catch {}
      }
    });

    card.addEventListener("dragend", () => {
      card.classList.remove("dragging");
      grid.querySelectorAll(".drag-over").forEach((el) => el.classList.remove("drag-over"));
      draggedAssetId = null;
    });

    card.addEventListener("dragover", (e) => {
      e.preventDefault();
      if (draggedAssetId && draggedAssetId !== asset.id) {
        card.classList.add("drag-over");
      }
    });

    card.addEventListener("dragleave", () => card.classList.remove("drag-over"));

    card.addEventListener("drop", async (e) => {
      e.preventDefault();
      card.classList.remove("drag-over");
      const fromId = draggedAssetId || e.dataTransfer.getData("text/plain");
      if (!fromId || fromId === asset.id) return;

      const ids = (currentProject.assets || []).map((a) => a.id);
      const fromIdx = ids.indexOf(fromId);
      const toIdx = ids.indexOf(asset.id);
      if (fromIdx < 0 || toIdx < 0) return;

      ids.splice(toIdx, 0, ids.splice(fromIdx, 1)[0]);
      await reorderAssets(ids);
    });

    // Wire Card Buttons
    card.querySelector('[data-action="approve"]').addEventListener("click", () => {
      updateAssetState(asset.id, { approved: !asset.approved });
    });
    card.querySelector('[data-action="lock"]').addEventListener("click", () => {
      updateAssetState(asset.id, { locked: !asset.locked });
    });
    card.querySelector('[data-action="toggle-comment"]').addEventListener("click", () => {
      if (openComments.has(asset.id)) openComments.delete(asset.id);
      else openComments.add(asset.id);
      renderStudio();
    });
    const takesBtn = card.querySelector('[data-action="toggle-takes"]');
    if (takesBtn) {
      takesBtn.addEventListener("click", () => {
        if (openTakes.has(asset.id)) openTakes.delete(asset.id);
        else openTakes.add(asset.id);
        renderStudio();
      });
    }

    // Wire Per-Card Blog Comment + Voice Mic
    const textarea = card.querySelector(".comment-form textarea");
    const cardMicBtn = card.querySelector('[data-action="card-mic"]');
    const submitBtn = card.querySelector('[data-action="submit-comment"]');
    attachVoiceRecorder(cardMicBtn, textarea, () => pageState.read().lang);
    submitBtn.addEventListener("click", async () => {
      const text = textarea.value.trim();
      if (!text) return;
      if (asset.locked) {
        showToast(dict.locked_toast);
        return;
      }
      await sendFeedback(text, asset.id);
      textarea.value = "";
    });

    card.querySelectorAll('[data-action="restore-take"]').forEach((btn) => {
      btn.addEventListener("click", () => restoreTake(asset.id, btn.dataset.takeId));
    });

    const regenBtn = card.querySelector('[data-action="regenerate"]');
    const copyBtn = card.querySelector('[data-action="copy-error"]');
    if (copyBtn) {
      copyBtn.addEventListener("click", async () => {
        try {
          await navigator.clipboard.writeText(asset.error || "");
          showToast(dict.err_copied);
        } catch (err) {
          showToast(`Clipboard error: ${err.message}`);
        }
      });
    }
    const inlineRegen = card.querySelector('[data-action="regenerate-inline"]');
    if (inlineRegen && regenBtn) inlineRegen.addEventListener("click", () => regenBtn.click());
    if (regenBtn) {
      regenBtn.addEventListener("click", async () => {
        if (asset.locked) {
          showToast(dict.locked_toast);
          return;
        }
        if (isRunning) {
          showToast(dict.regenerate_busy);
          return;
        }
        // Only ask for confirmation when there is an existing take that would be archived
        if (asset.has_media && !window.confirm(dict.regenerate_confirm)) return;
        regenBtn.disabled = true;
        await regenerateAsset(asset.id);
        regenBtn.disabled = false;
      });
    }

    return card;
  }

  async function updateAssetState(assetId, patch) {
    const projId = pageState.read().project;
    const res = await fetch(`/api/projects/${encodeURIComponent(projId)}/assets/${encodeURIComponent(assetId)}/state`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(patch)
    });
    if (res.ok) {
      const projRes = await fetch(`/api/projects/${encodeURIComponent(projId)}`);
      if (projRes.ok) {
        currentProject = await projRes.json();
        if (!("poster_time_sec" in patch)) renderStudio();
      }
    }
  }

  async function reorderAssets(orderedIds) {
    const projId = pageState.read().project;
    const dict = I18N[pageState.read().lang] || I18N.en;
    const res = await fetch(`/api/projects/${encodeURIComponent(projId)}/reorder`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ ordered_ids: orderedIds })
    });
    if (res.ok) {
      showToast(dict.reordered_toast);
      const projRes = await fetch(`/api/projects/${encodeURIComponent(projId)}`);
      if (projRes.ok) {
        currentProject = await projRes.json();
        renderStudio();
      }
    }
  }

  async function sendFeedback(prompt, targetId = null) {
    const projId = pageState.read().project;
    confirmBanner.classList.add("hidden");
    const res = await fetch(`/api/projects/${encodeURIComponent(projId)}/feedback`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ prompt, target_id: targetId, auto_resume: true })
    });
    const data = await res.json();
    if (data.status === "needs_confirmation" && data.candidates) {
      confirmBanner.innerHTML = `<span>Select target for "<strong>${escapeHtml(prompt)}</strong>":</span>` +
        data.candidates.map((c) => `<button type="button" class="pill-btn" data-pick="${escapeHtml(c.id)}">${escapeHtml(c.id)}</button>`).join("");
      confirmBanner.classList.remove("hidden");
      confirmBanner.querySelectorAll("[data-pick]").forEach((btn) => {
        btn.addEventListener("click", () => sendFeedback(prompt, btn.dataset.pick));
      });
      return;
    }
    if (!res.ok) {
      showToast(data.error || "Feedback failed");
      return;
    }
    showToast(`Feedback applied to ${data.target_id}`);
    const projRes = await fetch(`/api/projects/${encodeURIComponent(projId)}`);
    if (projRes.ok) {
      currentProject = await projRes.json();
      renderStudio();
    }
  }

  async function regenerateAsset(assetId) {
    const projId = pageState.read().project;
    const dict = I18N[pageState.read().lang] || I18N.en;
    let res;
    let data = {};
    try {
      res = await fetch(`/api/projects/${encodeURIComponent(projId)}/assets/${encodeURIComponent(assetId)}/regenerate`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({})
      });
      try { data = await res.json(); } catch {}
    } catch (err) {
      showToast(`${dict.regenerate_failed}: ${err.message}`);
      return;
    }
    if (!res.ok) {
      showToast(data.error || `${dict.regenerate_failed} (HTTP ${res.status})`);
      return;
    }
    const queuedNote = data.job && data.job.queued ? " ⏳ queued after current job" : "";
    showToast(`${dict.regenerate_started} (${data.asset_id || assetId})${queuedNote}`);
    const projRes = await fetch(`/api/projects/${encodeURIComponent(projId)}`);
    if (projRes.ok) {
      currentProject = await projRes.json();
      renderStudio();
    }
  }

  async function restoreTake(assetId, takeId) {
    const projId = pageState.read().project;
    const res = await fetch(`/api/projects/${encodeURIComponent(projId)}/assets/${encodeURIComponent(assetId)}/restore`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ take_id: takeId })
    });
    const data = await res.json();
    if (!res.ok) {
      showToast(data.error || "Restore failed");
      return;
    }
    showToast(`Restored ${takeId}`);
    const projRes = await fetch(`/api/projects/${encodeURIComponent(projId)}`);
    if (projRes.ok) {
      currentProject = await projRes.json();
      renderStudio();
    }
  }

  // Global Studio Controls
  directorSend.addEventListener("click", async () => {
    const text = directorInput.value.trim();
    if (!text) return;
    await sendFeedback(text, null);
    directorInput.value = "";
  });
  directorInput.addEventListener("keydown", (e) => {
    if (e.key === "Enter") directorSend.click();
  });

  remuxBtn.addEventListener("click", async () => {
    const projId = pageState.read().project;
    const dict = I18N[pageState.read().lang] || I18N.en;
    const res = await fetch(`/api/projects/${encodeURIComponent(projId)}/remux`, { method: "POST" });
    if (res.ok) {
      showToast(dict.remux_started);
      pageState.write({ logs: "1" });
      renderStudio();
    }
  });

  logsToggle.addEventListener("click", () => {
    const cur = pageState.read().logs === "1";
    pageState.write({ logs: cur ? "0" : "1" });
    renderStudio();
  });
  searchInput.addEventListener("input", () => { pageState.write({ q: searchInput.value }); renderStudio(); });
  document.addEventListener("keydown", (e) => {
    if (e.key === "/" && document.activeElement.tagName !== "INPUT" && document.activeElement.tagName !== "TEXTAREA") {
      e.preventDefault();
      searchInput.focus();
    }
  });
  document.querySelectorAll("[data-lang]").forEach((btn) => {
    btn.addEventListener("click", () => { pageState.write({ lang: btn.dataset.lang }); renderStudio(); });
  });
  document.getElementById("theme-toggle").addEventListener("click", () => {
    const cur = pageState.read().theme;
    pageState.write({ theme: cur === "dark" ? "light" : "dark" });
    renderStudio();
  });

  await loadProject();
  loadModelsCatalog();
}

// Live ticking progress bars + header clocks for running assets (wall clock since started_at vs self-calibrated ETA)
setInterval(() => {
  document.querySelectorAll("[data-progress]").forEach((el) => {
    const eta = Number(el.dataset.eta || 60);
    const elapsed = elapsedSince(el.dataset.started);
    const fill = el.querySelector(".eta-fill");
    const label = el.querySelector(".eta-label");
    if (elapsed === null) {
      if (label) label.textContent = `--:-- / ~${formatClock(eta)}`;
      return;
    }
    const pct = Math.min(100, (elapsed / eta) * 100);
    if (fill) {
      fill.style.width = `${pct.toFixed(1)}%`;
      fill.classList.toggle("eta-fill--over", elapsed > eta);
    }
    if (label) label.textContent = elapsed > eta ? `${formatClock(elapsed)} (over ~${formatClock(eta)} ETA)` : `${formatClock(elapsed)} / ~${formatClock(eta)}`;
  });
  document.querySelectorAll("[data-clock]").forEach((el) => {
    const txt = el.querySelector("[data-clock-text]");
    if (txt) txt.textContent = formatClock(elapsedSince(el.dataset.started));
  });
}, 1000);

// Bootstrap
hydrateFooter();
const page = document.body.dataset.page;
if (page === "synoptic") initSynoptic();
if (page === "studio") initStudio();

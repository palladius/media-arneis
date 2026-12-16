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
    montage_title: "Final trailer",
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
    err_unknown: "Unknown error (see Logs)",
    cast_label: "Cast",
    cast_hint: "Applies to next generations — press Regenerate.",
    cast_saved: "Cast saved — applies to next generations, press Regenerate.",
    cast_save_failed: "Cast change failed",
    cast_empty: "No characters in data/characters/",
    timeline_title: "Timeline",
    timeline_total: "Total",
    timeline_hint: "Drag blocks to reorder, drag the edges to trim (0.1s snap), select a block to cut at the card playhead.",
    montage_outdated: "Montage out of date",
    montage_uptodate: "up to date",
    montage_rendering: "rendering…",
    montage_not_rendered: "not rendered",
    trim_in: "In",
    trim_out: "Out",
    trim_end: "end",
    trim_of: "of",
    set_in_playhead: "Set in at playhead",
    cut_at_playhead: "Cut at playhead",
    trim_reset: "Reset trim",
    trim_saved: "Trim saved — montage out of date.",
    trim_failed: "Trim failed",
    no_playhead: "Play or scrub this scene's card video first.",
    select_block: "Select a block to edit its in/out points.",
    render_final: "Render final trailer",
    final_none: "No final trailer yet — press Render final trailer.",
    music_label: "Background music",
    final_duration: "Timeline length",
    job_running: "A job is running — wait for it to finish.",
    rate: "Rate",
    rate_all: "Rate all",
    rating: "Rating…",
    redo: "Redo",
    rate_started: "AV rating started (Gemini watches and listens to the clip).",
    rate_all_started: "AV rating of all clips + montage started.",
    rate_failed: "Rating failed",
    rate_busy: "Rating already running.",
    rating_total: "Total",
    r_video: "Video",
    r_audio: "Audio",
    r_overall: "Overall",
    r_likeness: "Likeness",
    r_issues: "Top issues",
    r_transcript: "Transcript",
    r_feedback: "Suggested feedback",
    redo_hint: "Score below 8.0: opens the comment box pre-filled with the rater's suggested feedback."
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
    montage_title: "Trailer finale",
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
    err_unknown: "Errore sconosciuto (vedi Log)",
    cast_label: "Cast",
    cast_hint: "Vale per le prossime generazioni — premi Rigenera.",
    cast_saved: "Cast salvato — vale per le prossime generazioni, premi Rigenera.",
    cast_save_failed: "Cambio cast fallito",
    cast_empty: "Nessun personaggio in data/characters/",
    timeline_title: "Timeline",
    timeline_total: "Totale",
    timeline_hint: "Trascina i blocchi per riordinare, trascina i bordi per tagliare (scatto 0.1s), seleziona un blocco per tagliare alla testina della card.",
    montage_outdated: "Montaggio da aggiornare",
    montage_uptodate: "aggiornato",
    montage_rendering: "montaggio in corso…",
    montage_not_rendered: "non montato",
    trim_in: "Inizio",
    trim_out: "Fine",
    trim_end: "fine",
    trim_of: "di",
    set_in_playhead: "Inizio alla testina",
    cut_at_playhead: "Taglia alla testina",
    trim_reset: "Annulla taglio",
    trim_saved: "Taglio salvato — montaggio da aggiornare.",
    trim_failed: "Taglio fallito",
    no_playhead: "Prima avvia o scorri il video della card di questa scena.",
    select_block: "Seleziona un blocco per modificarne inizio e fine.",
    render_final: "Monta il trailer finale",
    final_none: "Nessun trailer finale — premi Monta il trailer finale.",
    music_label: "Musica di sottofondo",
    final_duration: "Durata timeline",
    job_running: "Un job è in corso — attendi che finisca.",
    rate: "Valuta",
    rate_all: "Valuta tutto",
    rating: "Valutazione…",
    redo: "Rifallo",
    rate_started: "Valutazione AV avviata (Gemini guarda e ascolta la clip).",
    rate_all_started: "Valutazione AV di tutte le clip + montaggio avviata.",
    rate_failed: "Valutazione fallita",
    rate_busy: "Valutazione già in corso.",
    rating_total: "Totale",
    r_video: "Video",
    r_audio: "Audio",
    r_overall: "Complessivo",
    r_likeness: "Somiglianza",
    r_issues: "Problemi principali",
    r_transcript: "Trascrizione",
    r_feedback: "Feedback suggerito",
    redo_hint: "Voto sotto 8.0: apre il commento già compilato con il feedback suggerito dal valutatore."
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
  copy: `<svg class="icon" viewBox="0 0 24 24"><rect width="14" height="14" x="8" y="8" rx="2" ry="2"/><path d="M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2"/></svg>`,
  scissors: `<svg class="icon" viewBox="0 0 24 24"><circle cx="6" cy="6" r="3"/><path d="M8.12 8.12 12 12"/><path d="M20 4 8.12 15.88"/><circle cx="6" cy="18" r="3"/><path d="M14.8 14.8 20 20"/></svg>`,
  bracketIn: `<svg class="icon" viewBox="0 0 24 24"><path d="M9 4H6v16h3"/><path d="M13 12h7"/><path d="m16 9 -3 3 3 3"/></svg>`,
  undo: `<svg class="icon" viewBox="0 0 24 24"><path d="M3 7v6h6"/><path d="M21 17a9 9 0 0 0-9-9 9 9 0 0 0-6 2.3L3 13"/></svg>`,
  gauge: `<svg class="icon" viewBox="0 0 24 24"><path d="m12 14 4-4"/><path d="M3.34 19a10 10 0 1 1 17.32 0"/></svg>`,
  redo: `<svg class="icon" viewBox="0 0 24 24"><path d="M21 7v6h-6"/><path d="M3 17a9 9 0 0 1 9-9 9 9 0 0 1 6 2.3l3 2.7"/></svg>`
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
      const base = p.href ? `/${p.href}` : `/studio.html?project=${encodeURIComponent(p.id)}`;
      const href = `${base}&lang=${encodeURIComponent(st.lang)}&theme=${encodeURIComponent(st.theme)}`;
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
    logs: "0",
    sel: ""
  });

  let currentProject = null;
  let openComments = new Set();
  let openTakes = new Set();
  let draggedAssetId = null;
  let sseSource = null;
  let modelsCatalog = null;
  let lastRenderSig = null;
  let charactersCatalog = null;
  let lastCastSig = null;
  let lastTimelineSig = null;
  let lastEditorSig = null;
  let lastMontageInfoSig = null;
  let tlTrim = null; // active trim-handle drag: { id, edge, startX, pxPerSec, in0, out0, full, el }
  let tlDraggedId = null; // timeline block being reordered
  const cardCache = new Map(); // assetId -> { sig, el }

  // Fields that change without any visible effect on a card (or are updated locally) must not trigger a rebuild.
  // in/out/duration are rendered by the timeline, never by the card: trimming must not recreate a playing <video>.
  function assetSignature(asset, st) {
    // rating is synced in place by syncCardRating (a score landing must not recreate a playing <video>)
    const { poster_time_sec, eta_sec, eta_samples, in_sec, out_sec, media_duration_sec, rating, ...stable } = asset; // eslint-disable-line no-unused-vars
    return JSON.stringify([stable, st.lang, openComments.has(asset.id), openTakes.has(asset.id)]);
  }

  function projectSignature(st) {
    if (!currentProject) return null;
    const { updated_at, job, ...rest } = currentProject; // eslint-disable-line no-unused-vars
    const jobStable = job ? { running: job.running, command: job.command, exit_code: job.exit_code } : null;
    return JSON.stringify([rest, jobStable, st.lang, st.theme, st.q, st.logs, st.sel, [...openComments], [...openTakes], !!modelsCatalog, !!charactersCatalog]);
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
      const firstReal = (listData.projects || []).find((p) => p.kind !== "Draft");
      if (firstReal) {
        pageState.write({ project: firstReal.id });
      } else {
        grid.innerHTML = `<p style="color: var(--text-muted);">No projects available.</p>`;
        return;
      }
    }
    const projId = pageState.read().project;
    const res = await fetch(`/api/projects/${encodeURIComponent(projId)}`);
    if (!res.ok) {
      const err = await res.json().catch(() => ({}));
      if (err.draft && err.href) { window.location.replace(`/${err.href}`); return; }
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
    remuxBtn.disabled = !!isRunning;
    remuxBtn.title = isRunning ? dict.job_running : "";

    if (currentProject.job) {
      document.getElementById("job-cmd-label").textContent = currentProject.job.running
        ? `Running: ${currentProject.job.command}`
        : (currentProject.job.command ? `Last: ${currentProject.job.command} (exit ${currentProject.job.exit_code})` : "Idle");
      if (currentProject.job.logs && currentProject.job.logs.length > 0 && !logsPre.textContent) {
        currentProject.job.logs.forEach((l) => appendLogLine(l));
      }
    }

    renderModelPicker(dict);
    renderCast(dict);
    renderMontage(dict, isRunning);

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
      entry.el.classList.toggle("asset-card--selected", asset.id === st.sel);
      syncCardRating(entry.el, asset, dict);
    });
    renderRatingHeader(dict);

    renderTimeline(dict, st);
  }

  // ---- Cast picker (data/characters via /api/characters; selection persisted in .state.yaml characters) ----
  async function loadCharactersCatalog() {
    try {
      const res = await fetch("/api/characters");
      if (res.ok) charactersCatalog = (await res.json()).characters || [];
    } catch {}
    lastRenderSig = null;
    renderStudio();
  }

  function initialOf(name) {
    return escapeHtml(String(name || "?").trim().charAt(0).toUpperCase() || "?");
  }

  function renderCast(dict) {
    const bar = document.getElementById("cast-bar");
    const host = document.getElementById("cast-chips");
    const show = !!charactersCatalog && currentProject.kind === "VideoProject";
    bar.classList.toggle("hidden", !show);
    if (!show) return;
    const chosen = new Set(currentProject.characters || []);
    const sig = JSON.stringify([charactersCatalog, [...chosen], dict.cast_empty]);
    if (sig === lastCastSig) return;
    lastCastSig = sig;
    if (charactersCatalog.length === 0) {
      host.innerHTML = `<span class="cast-hint">${escapeHtml(dict.cast_empty)}</span>`;
      return;
    }
    host.innerHTML = charactersCatalog.map((c) => {
      const on = chosen.has(c.id);
      const avatar = c.thumb_url
        ? `<img class="cast-avatar" src="${escapeHtml(c.thumb_url)}" alt="" loading="lazy">`
        : `<span class="cast-avatar cast-avatar--initial">${initialOf(c.name)}</span>`;
      return `<button type="button" class="cast-chip" data-char-id="${escapeHtml(c.id)}" aria-pressed="${on}" title="${escapeHtml(c.id)}">${avatar}<span>${escapeHtml(c.name)}</span></button>`;
    }).join("");
  }

  document.getElementById("cast-chips").addEventListener("click", async (e) => {
    const chip = e.target.closest("[data-char-id]");
    if (!chip || !currentProject) return;
    const dict = I18N[pageState.read().lang] || I18N.en;
    const cur = new Set(currentProject.characters || []);
    const id = chip.dataset.charId;
    if (cur.has(id)) cur.delete(id); else cur.add(id);
    const projId = pageState.read().project;
    try {
      const res = await fetch(`/api/projects/${encodeURIComponent(projId)}/characters`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ characters: [...cur] })
      });
      let data = {};
      try { data = await res.json(); } catch {}
      showToast(res.ok ? dict.cast_saved : `${dict.cast_save_failed}: ${data.error || `HTTP ${res.status}`}`);
    } catch (err) {
      showToast(`${dict.cast_save_failed}: ${err.message}`);
    }
    await refreshProject();
  });

  async function refreshProject() {
    const projId = pageState.read().project;
    const projRes = await fetch(`/api/projects/${encodeURIComponent(projId)}`);
    if (projRes.ok) {
      currentProject = await projRes.json();
      renderStudio();
    }
  }

  // ---- Timeline (order + in/out trim per scene) ----
  const tlPanel = document.getElementById("timeline-panel");
  const tlTrack = document.getElementById("timeline-track");
  const tlEditor = document.getElementById("timeline-editor");
  const DEFAULT_CLIP_SEC = 8;

  function cardVideo(assetId) {
    const entry = cardCache.get(assetId);
    return entry ? entry.el.querySelector(".card-media video") : null;
  }

  function fullDuration(asset) {
    if (asset.media_duration_sec) return Number(asset.media_duration_sec);
    const v = cardVideo(asset.id);
    if (v && Number.isFinite(v.duration) && v.duration > 0) return v.duration;
    return DEFAULT_CLIP_SEC;
  }

  function trimOf(asset) {
    const full = fullDuration(asset);
    const inSec = Math.max(0, Number(asset.in_sec || 0));
    const outSec = asset.out_sec != null ? Math.min(Number(asset.out_sec), full) : full;
    return { full, inSec, outSec, dur: Math.max(0.1, outSec - inSec) };
  }

  const snap = (x) => Math.round(x * 10) / 10;
  const fmtS = (x) => `${Number(x).toFixed(1)}s`;

  function timelineAssets() {
    return (currentProject && currentProject.assets || []).filter((a) => a.media_type === "video");
  }

  function renderTimeline(dict, st) {
    const assets = timelineAssets();
    const show = currentProject && currentProject.kind === "VideoProject" && assets.length > 0;
    tlPanel.classList.toggle("hidden", !show);
    if (!show) return;

    const outdated = currentProject.montage_status === "pending" || !!currentProject.needs_remux;
    document.getElementById("timeline-outdated").classList.toggle("hidden", !outdated);
    const total = assets.reduce((sum, a) => sum + (a.has_media ? trimOf(a).dur : 0), 0);
    document.getElementById("timeline-total").textContent = formatSec(total);

    if (tlTrim) return; // never rebuild under the user's pointer; re-rendered on pointerup

    const rows = assets.map((a) => {
      const t = trimOf(a);
      return [a.id, a.position, a.label, a.has_media, t.inSec, t.outSec, t.full, a.keyframe_url || ""];
    });
    const sig = JSON.stringify([rows, st.sel, st.lang]);
    if (sig !== lastTimelineSig) {
      lastTimelineSig = sig;
      tlTrack.innerHTML = assets.map((a) => {
        const t = trimOf(a);
        const sel = a.id === st.sel;
        const bg = a.keyframe_url ? ` style="--tl-bg: url('${escapeHtml(a.keyframe_url)}'); flex-grow: ${t.dur.toFixed(2)};"` : ` style="flex-grow: ${t.dur.toFixed(2)};"`;
        const trimmed = t.inSec > 0 || t.outSec < t.full - 0.05;
        return `
          <div class="tl-block ${sel ? "tl-block--selected" : ""} ${a.has_media ? "" : "tl-block--empty"} ${a.keyframe_url ? "tl-block--thumb" : ""}" role="listitem" draggable="true" data-tl-id="${escapeHtml(a.id)}" aria-selected="${sel}"${bg}>
            <span class="tl-handle tl-handle--in" data-handle="in" title="${escapeHtml(dict.trim_in)}" aria-label="${escapeHtml(dict.trim_in)}"></span>
            <div class="tl-body">
              <span class="tl-name">#${a.position} ${escapeHtml(a.label)}</span>
              <span class="tl-dur tabular">${trimmed ? `${SVG.scissors} ` : ""}<span data-tl-dur>${fmtS(t.dur)}</span></span>
            </div>
            <span class="tl-playhead hidden" data-tl-playhead></span>
            <span class="tl-handle tl-handle--out" data-handle="out" title="${escapeHtml(dict.trim_out)}" aria-label="${escapeHtml(dict.trim_out)}"></span>
          </div>`;
      }).join("");
    }
    renderTimelineEditor(dict, st);
  }

  function renderTimelineEditor(dict, st) {
    const asset = timelineAssets().find((a) => a.id === st.sel);
    const t = asset ? trimOf(asset) : null;
    const sig = JSON.stringify([asset ? [asset.id, asset.position, asset.label, t.inSec, t.outSec, t.full, asset.out_sec == null] : null, st.lang]);
    if (sig === lastEditorSig) return;
    if (tlEditor.contains(document.activeElement) && document.activeElement.tagName === "INPUT") return; // don't clobber typing
    lastEditorSig = sig;
    if (!asset) {
      tlEditor.innerHTML = `<span class="tl-ed-empty">${escapeHtml(dict.select_block)}</span>`;
      return;
    }
    tlEditor.innerHTML = `
      <span class="tl-ed-title">#${asset.position} · ${escapeHtml(asset.label)}</span>
      <label class="tl-ed-field">${escapeHtml(dict.trim_in)}
        <input type="number" class="tabular" step="0.1" min="0" data-tl-in value="${t.inSec.toFixed(1)}">
      </label>
      <label class="tl-ed-field">${escapeHtml(dict.trim_out)}
        <input type="number" class="tabular" step="0.1" min="0" data-tl-out value="${asset.out_sec == null ? "" : t.outSec.toFixed(1)}" placeholder="${escapeHtml(dict.trim_end)}">
      </label>
      <span class="tl-ed-full tabular">${fmtS(t.dur)} ${escapeHtml(dict.trim_of)} ${fmtS(t.full)}</span>
      <button type="button" class="pill-btn" data-tl-act="set-in">${SVG.bracketIn} <span>${escapeHtml(dict.set_in_playhead)}</span></button>
      <button type="button" class="pill-btn pill-btn--primary" data-tl-act="cut">${SVG.scissors} <span>${escapeHtml(dict.cut_at_playhead)}</span></button>
      <button type="button" class="pill-btn" data-tl-act="reset">${SVG.undo} <span>${escapeHtml(dict.trim_reset)}</span></button>`;
  }

  async function saveTrim(assetId, inSec, outSec) {
    const projId = pageState.read().project;
    const dict = I18N[pageState.read().lang] || I18N.en;
    const asset = timelineAssets().find((a) => a.id === assetId);
    const full = asset ? fullDuration(asset) : null;
    const body = {
      in_sec: Math.max(0, snap(inSec)),
      out_sec: outSec == null || (full && outSec >= full - 0.05) ? null : snap(outSec)
    };
    if (asset) { asset.in_sec = body.in_sec; asset.out_sec = body.out_sec; } // optimistic
    try {
      const res = await fetch(`/api/projects/${encodeURIComponent(projId)}/assets/${encodeURIComponent(assetId)}/trim`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(body)
      });
      let data = {};
      try { data = await res.json(); } catch {}
      showToast(res.ok ? dict.trim_saved : `${dict.trim_failed}: ${data.error || `HTTP ${res.status}`}`);
    } catch (err) {
      showToast(`${dict.trim_failed}: ${err.message}`);
    }
    lastTimelineSig = null;
    lastEditorSig = null;
    await refreshProject();
  }

  function selectBlock(assetId) {
    pageState.write({ sel: assetId || "" });
    renderStudio();
    const entry = cardCache.get(assetId);
    if (entry) entry.el.scrollIntoView({ block: "nearest", behavior: "smooth" });
  }

  // Trim handles: pointer-drag with 0.1s snapping, live label + card video scrub preview
  tlTrack.addEventListener("pointerdown", (e) => {
    const handle = e.target.closest("[data-handle]");
    if (!handle) return;
    const block = handle.closest("[data-tl-id]");
    const asset = timelineAssets().find((a) => a.id === block.dataset.tlId);
    if (!asset || !asset.has_media) return;
    e.preventDefault();
    e.stopPropagation();
    const t = trimOf(asset);
    tlTrim = {
      id: asset.id, edge: handle.dataset.handle, startX: e.clientX,
      pxPerSec: Math.max(4, block.getBoundingClientRect().width / t.dur),
      in0: t.inSec, out0: t.outSec, full: t.full, inSec: t.inSec, outSec: t.outSec, el: block, moved: false
    };
    block.classList.add("tl-block--trimming");
    handle.setPointerCapture(e.pointerId);
  });

  tlTrack.addEventListener("pointermove", (e) => {
    if (!tlTrim) return;
    const delta = (e.clientX - tlTrim.startX) / tlTrim.pxPerSec;
    if (Math.abs(e.clientX - tlTrim.startX) > 2) tlTrim.moved = true;
    if (tlTrim.edge === "in") {
      tlTrim.inSec = Math.min(Math.max(0, snap(tlTrim.in0 + delta)), snap(tlTrim.outSec - 0.1));
    } else {
      tlTrim.outSec = Math.max(Math.min(tlTrim.full, snap(tlTrim.out0 + delta)), snap(tlTrim.inSec + 0.1));
    }
    const dur = Math.max(0.1, tlTrim.outSec - tlTrim.inSec);
    tlTrim.el.style.flexGrow = dur.toFixed(2);
    const durEl = tlTrim.el.querySelector("[data-tl-dur]");
    if (durEl) durEl.textContent = `${fmtS(tlTrim.inSec)} → ${fmtS(tlTrim.outSec)} (${fmtS(dur)})`;
    const v = cardVideo(tlTrim.id);
    if (v && v.paused && v.readyState >= 1) {
      try { v.currentTime = tlTrim.edge === "in" ? tlTrim.inSec : tlTrim.outSec; } catch {}
    }
  });

  async function endTrim() {
    if (!tlTrim) return;
    const d = tlTrim;
    tlTrim = null;
    d.el.classList.remove("tl-block--trimming");
    lastTimelineSig = null;
    if (!d.moved || (d.inSec === d.in0 && d.outSec === d.out0)) {
      selectBlock(d.id);
      return;
    }
    if (pageState.read().sel !== d.id) pageState.write({ sel: d.id });
    await saveTrim(d.id, d.inSec, d.outSec);
  }
  tlTrack.addEventListener("pointerup", endTrim);
  tlTrack.addEventListener("pointercancel", endTrim);

  tlTrack.addEventListener("click", (e) => {
    if (e.target.closest("[data-handle]")) return;
    const block = e.target.closest("[data-tl-id]");
    if (block) selectBlock(block.dataset.tlId);
  });

  // Timeline block reorder (HTML5 DnD, reuses /reorder)
  tlTrack.addEventListener("dragstart", (e) => {
    const block = e.target.closest("[data-tl-id]");
    if (!block || tlTrim) { e.preventDefault(); return; }
    tlDraggedId = block.dataset.tlId;
    block.classList.add("dragging");
    e.dataTransfer.effectAllowed = "move";
    e.dataTransfer.setData("text/plain", tlDraggedId);
  });
  tlTrack.addEventListener("dragover", (e) => {
    if (!tlDraggedId) return;
    e.preventDefault();
    const block = e.target.closest("[data-tl-id]");
    tlTrack.querySelectorAll(".drag-over").forEach((el) => { if (el !== block) el.classList.remove("drag-over"); });
    if (block && block.dataset.tlId !== tlDraggedId) block.classList.add("drag-over");
  });
  tlTrack.addEventListener("dragend", () => {
    tlTrack.querySelectorAll(".dragging, .drag-over").forEach((el) => el.classList.remove("dragging", "drag-over"));
    tlDraggedId = null;
  });
  tlTrack.addEventListener("drop", async (e) => {
    e.preventDefault();
    const block = e.target.closest("[data-tl-id]");
    const fromId = tlDraggedId;
    tlDraggedId = null;
    tlTrack.querySelectorAll(".dragging, .drag-over").forEach((el) => el.classList.remove("dragging", "drag-over"));
    if (!block || !fromId || fromId === block.dataset.tlId) return;
    const ids = (currentProject.assets || []).map((a) => a.id);
    const fromIdx = ids.indexOf(fromId);
    const toIdx = ids.indexOf(block.dataset.tlId);
    if (fromIdx < 0 || toIdx < 0) return;
    ids.splice(toIdx, 0, ids.splice(fromIdx, 1)[0]);
    await reorderAssets(ids);
  });

  // Numeric in/out editor + playhead actions on the selected block
  tlEditor.addEventListener("change", (e) => {
    const sel = pageState.read().sel;
    const asset = timelineAssets().find((a) => a.id === sel);
    if (!asset || !e.target.matches("[data-tl-in], [data-tl-out]")) return;
    const inVal = Number(tlEditor.querySelector("[data-tl-in]").value || 0);
    const outRaw = tlEditor.querySelector("[data-tl-out]").value;
    const outVal = outRaw === "" ? null : Number(outRaw);
    e.target.blur();
    saveTrim(asset.id, inVal, outVal);
  });
  tlEditor.addEventListener("click", (e) => {
    const btn = e.target.closest("[data-tl-act]");
    if (!btn) return;
    const dict = I18N[pageState.read().lang] || I18N.en;
    const asset = timelineAssets().find((a) => a.id === pageState.read().sel);
    if (!asset) return;
    const t = trimOf(asset);
    if (btn.dataset.tlAct === "reset") {
      saveTrim(asset.id, 0, null);
      return;
    }
    const v = cardVideo(asset.id);
    if (!v || !Number.isFinite(v.currentTime) || v.readyState < 1) {
      showToast(dict.no_playhead);
      return;
    }
    const now = snap(v.currentTime);
    if (btn.dataset.tlAct === "set-in") {
      if (now >= t.outSec - 0.1) { showToast(`${dict.trim_failed}: ${fmtS(now)} ≥ ${fmtS(t.outSec)}`); return; }
      saveTrim(asset.id, now, asset.out_sec == null ? null : t.outSec);
    } else if (now > t.inSec + 0.1) {
      saveTrim(asset.id, t.inSec, now); // cut: playhead becomes the out point
    } else if (now < t.outSec - 0.1) {
      saveTrim(asset.id, now, asset.out_sec == null ? null : t.outSec); // playhead before in: becomes the in point
    } else {
      showToast(dict.no_playhead);
    }
  });

  // Card playback drives the playhead marker inside its timeline block
  function updateTimelinePlayhead(assetId, time) {
    const block = tlTrack.querySelector(`[data-tl-id="${CSS.escape(assetId)}"]`);
    const marker = block && block.querySelector("[data-tl-playhead]");
    const asset = timelineAssets().find((a) => a.id === assetId);
    if (!marker || !asset) return;
    const t = trimOf(asset);
    const inside = time >= t.inSec && time <= t.outSec;
    marker.classList.toggle("hidden", !inside);
    if (inside) marker.style.left = `${(((time - t.inSec) / t.dur) * 100).toFixed(2)}%`;
  }

  // ---- Final montage panel (big player keyed on final_video_url; Render = POST /remux) ----
  const renderFinalBtn = document.getElementById("render-final-btn");

  function renderMontage(dict, isRunning) {
    const panel = document.getElementById("montage-panel");
    const player = document.getElementById("montage-player");
    const info = document.getElementById("montage-info");
    const finalUrl = currentProject.final_video_url
      || (currentProject.primary_media_type === "video" ? currentProject.primary_media_url : null);
    const music = currentProject.background_music;
    const hasMusic = music && music.has_media;
    const show = currentProject.kind === "VideoProject" || !!finalUrl || hasMusic;
    panel.classList.toggle("hidden", !show);
    if (!show) return;

    const jobCmd = (currentProject.job && currentProject.job.command) || "";
    const remuxing = isRunning && /remux/.test(jobCmd);
    const pending = currentProject.montage_status === "pending" || !!currentProject.needs_remux;
    const mStatus = document.getElementById("montage-status");
    let cls = "status-badge--done";
    let label = dict.montage_uptodate;
    if (remuxing) { cls = "status-badge--running"; label = dict.montage_rendering; }
    else if (!finalUrl) { cls = "status-badge--pending"; label = dict.montage_not_rendered; }
    else if (pending) { cls = "status-badge--running"; label = dict.montage_outdated; }
    mStatus.className = `status-badge ${cls}`;
    mStatus.textContent = label;

    renderFinalBtn.disabled = !!isRunning;
    renderFinalBtn.title = isRunning ? dict.job_running : "";
    renderFinalBtn.classList.toggle("pill-btn--warn", pending && !isRunning && !!finalUrl);

    // Big player: same <video> node, src swapped only when the (mtime-versioned) URL changes
    let video = player.querySelector("video[data-montage-video]");
    let empty = player.querySelector("[data-montage-empty]");
    if (finalUrl) {
      if (empty) empty.remove();
      if (!video) {
        video = document.createElement("video");
        video.dataset.montageVideo = "1";
        video.controls = true;
        video.preload = "metadata";
        video.playsInline = true;
        player.appendChild(video);
      }
      if (video.getAttribute("src") !== finalUrl) video.setAttribute("src", finalUrl);
    } else {
      if (video) video.remove();
      if (!empty) {
        empty = document.createElement("div");
        empty.dataset.montageEmpty = "1";
        empty.className = "montage-empty";
        player.appendChild(empty);
      }
      empty.innerHTML = `${SVG.video}<span>${escapeHtml(dict.final_none)}</span>`;
    }

    // Info column: static text by signature; the music <audio> node is kept across renders
    const total = timelineAssets().reduce((sum, a) => sum + (a.has_media ? trimOf(a).dur : 0), 0);
    const infoSig = JSON.stringify([currentProject.title, total.toFixed(1), hasMusic ? [music.label, music.model, music.description] : null, (currentProject.characters || []), st_lang()]);
    let textBox = info.querySelector("[data-montage-text]");
    if (!textBox) {
      textBox = document.createElement("div");
      textBox.dataset.montageText = "1";
      info.prepend(textBox);
    }
    if (infoSig !== lastMontageInfoSig) {
      lastMontageInfoSig = infoSig;
      const cast = (currentProject.characters || []).map((id) => {
        const c = (charactersCatalog || []).find((x) => x.id === id);
        return escapeHtml(c ? c.name : id);
      }).join(", ");
      textBox.innerHTML = `
        <div class="montage-info-title">${escapeHtml(currentProject.title)}</div>
        <div class="montage-info-row"><span>${escapeHtml(dict.final_duration)}</span><span class="tabular">${formatSec(total)}</span></div>
        ${cast ? `<div class="montage-info-row"><span>${escapeHtml(dict.cast_label)}</span><span>${cast}</span></div>` : ""}
        ${hasMusic ? `<div class="montage-info-row"><span>${SVG.audio} ${escapeHtml(dict.music_label)}</span><span class="model-chip" title="${escapeHtml(music.description || "")}">${escapeHtml(music.model || "")}</span></div>` : ""}`;
    }
    let audio = info.querySelector("audio[data-montage-music]");
    if (hasMusic) {
      if (!audio) {
        audio = document.createElement("audio");
        audio.dataset.montageMusic = "1";
        audio.controls = true;
        audio.preload = "metadata";
        info.appendChild(audio);
      }
      if (audio.getAttribute("src") !== music.media_url) audio.setAttribute("src", music.media_url);
    } else if (audio) {
      audio.remove();
    }
  }

  function st_lang() {
    return pageState.read().lang;
  }

  async function triggerRemux() {
    const projId = pageState.read().project;
    const dict = I18N[pageState.read().lang] || I18N.en;
    if (currentProject && currentProject.job && currentProject.job.running) {
      showToast(dict.job_running);
      return;
    }
    renderFinalBtn.disabled = true;
    remuxBtn.disabled = true;
    try {
      const res = await fetch(`/api/projects/${encodeURIComponent(projId)}/remux`, { method: "POST" });
      let data = {};
      try { data = await res.json(); } catch {}
      if (res.ok) {
        showToast(dict.remux_started);
        pageState.write({ logs: "1" });
      } else {
        showToast(data.error || `Remux failed (HTTP ${res.status})`);
      }
    } catch (err) {
      showToast(`Remux failed: ${err.message}`);
    }
    lastRenderSig = null;
    await refreshProject();
  }

  renderFinalBtn.addEventListener("click", triggerRemux);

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
      const posterAttr = asset.keyframe_url ? ` poster="${escapeHtml(asset.keyframe_url)}"` : "";
      mediaHtml = `
        <video src="${asset.media_url}"${posterAttr} controls preload="metadata" playsinline></video>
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
    const castHtml = (asset.characters || []).length
      ? `<span class="card-cast">${asset.characters.map((cid) => `<span class="cast-avatar cast-avatar--sm" title="${escapeHtml(cid)}" data-initial="${initialOf(cid)}"><img src="/characters/${encodeURIComponent(cid)}/thumb" alt="" loading="lazy"></span>`).join("")}</span>`
      : "";
    const kfTitle = asset.keyframe_model ? ` title="keyframe: ${escapeHtml(asset.keyframe_model)}"` : "";
    const etaText = `ETA ~${formatDuration(etaSec)}${asset.eta_samples ? ` (n=${Number(asset.eta_samples)})` : ` (${dict.eta_default})`}`;

    card.innerHTML = `
      <div class="card-head">
        <span class="drag-handle" title="Drag to reorder">${SVG.grip} #${asset.position} · ${escapeHtml(asset.label)}</span>
        <div class="card-head-meta"${kfTitle}>
          ${castHtml}
          ${clockHtml}
          ${evalChip}
          <span class="rating-slot" data-rating-slot></span>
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
        ${asset.media_type === "video" && asset.has_media && !asset.is_mock ? `<button type="button" class="pill-btn" data-action="rate" title="${escapeHtml(dict.rate)}">${SVG.gauge} <span>${dict.rate}</span></button>` : ""}
        <span data-redo-slot></span>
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
    card.querySelectorAll(".card-cast img").forEach((img) => {
      img.addEventListener("error", () => {
        const holder = img.parentElement;
        holder.classList.add("cast-avatar--initial");
        holder.textContent = holder.dataset.initial || "?";
      }, { once: true });
    });
    if (videoEl) {
      videoEl.addEventListener("loadedmetadata", () => {
        if (!asset.media_duration_sec) { lastTimelineSig = null; renderTimeline(I18N[pageState.read().lang] || I18N.en, pageState.read()); }
      }, { once: true });
      videoEl.addEventListener("timeupdate", () => updateTimelinePlayhead(asset.id, videoEl.currentTime));
      videoEl.addEventListener("seeked", () => updateTimelinePlayhead(asset.id, videoEl.currentTime));
    }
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

    const rateBtn = card.querySelector('[data-action="rate"]');
    if (rateBtn) rateBtn.addEventListener("click", () => startRating(asset.id));
    // Redo lives in a slot refreshed in place by syncCardRating: delegate the click
    card.querySelector("[data-redo-slot]").addEventListener("click", (e) => {
      if (e.target.closest('[data-action="redo"]')) openRedo(asset.id);
    });

    return card;
  }

  // ---- AV autorater (util/av_rater.py via /api/projects/:id/.../rate) ----

  function scoreClass(v) {
    if (v == null) return "num-chip--neutral";
    if (v >= 8.0) return "num-chip--ok";
    if (v >= 6.0) return "num-chip--warn";
    return "num-chip--bad";
  }

  function fmtScore(v) {
    return v == null || Number.isNaN(Number(v)) ? "–" : Number(v).toFixed(1);
  }

  function ratingJobScope() {
    const job = currentProject && currentProject.rating_job;
    return job && job.status === "running" ? job.scope : null;
  }

  function ratingPopover(r, dict) {
    const rows = [
      [dict.r_video, r.video_quality], [dict.r_audio, r.audio_quality], [dict.r_overall, r.overall]
    ];
    if (r.likeness != null) rows.push([dict.r_likeness, r.likeness]);
    const issues = (r.issues || []).slice(0, 3).map((i) =>
      `<li><span class="rating-issue-type">${escapeHtml(i.type)} · ${escapeHtml(i.severity)} · ${fmtScore(i.timestamp_sec)}s</span> ${escapeHtml(i.quote)}${i.fix ? ` <em>→ ${escapeHtml(i.fix)}</em>` : ""}</li>`).join("");
    const tr = r.transcript || {};
    return `
      <div class="rating-pop" role="tooltip">
        <table class="rating-grid">${rows.map(([k, v]) => `<tr><th>${escapeHtml(k)}</th><td><span class="num-chip ${scoreClass(v)}">${fmtScore(v)}</span></td></tr>`).join("")}</table>
        ${issues ? `<div class="rating-pop-h">${escapeHtml(dict.r_issues)}</div><ul class="rating-issues">${issues}</ul>` : ""}
        ${tr.text ? `<div class="rating-pop-h">${escapeHtml(dict.r_transcript)}${tr.language ? ` (${escapeHtml(tr.language)})` : ""}</div><div class="rating-transcript">${escapeHtml(tr.text)}</div>` : ""}
        ${r.suggested_feedback ? `<div class="rating-pop-h">${escapeHtml(dict.r_feedback)}</div><div class="rating-transcript">${escapeHtml(r.suggested_feedback)}</div>` : ""}
        <div class="rating-pop-meta">${escapeHtml(r.model || "")} · ${escapeHtml(r.rated_at || "")}</div>
      </div>`;
  }

  // Updates only the badge + Redo slots of an existing card (no rebuild).
  function syncCardRating(el, asset, dict) {
    const r = asset.rating;
    const scope = ratingJobScope();
    const busy = scope === asset.id || scope === "project";
    const sig = JSON.stringify([r || null, busy, dict.rate]);
    if (el.dataset.ratingSig === sig) return;
    el.dataset.ratingSig = sig;
    const slot = el.querySelector("[data-rating-slot]");
    const redo = el.querySelector("[data-redo-slot]");
    const rateBtn = el.querySelector('[data-action="rate"]');
    if (rateBtn) {
      rateBtn.disabled = busy;
      rateBtn.querySelector("span").textContent = busy ? dict.rating : dict.rate;
    }
    if (slot) {
      slot.innerHTML = r && r.overall != null
        ? `<span class="rating-badge num-chip ${scoreClass(r.overall)}" tabindex="0" aria-label="${escapeHtml(dict.r_overall)} ${fmtScore(r.overall)}">${SVG.gauge}${fmtScore(r.overall)}${ratingPopover(r, dict)}</span>`
        : "";
    }
    if (redo) {
      redo.innerHTML = r && r.overall != null && r.overall < 8.0 && !asset.locked
        ? `<button type="button" class="pill-btn pill-btn--redo" data-action="redo" title="${escapeHtml(dict.redo_hint)}">${SVG.redo} <span>${dict.redo}</span></button>`
        : "";
    }
  }

  // Header: project TOTAL chip + Rate all button, created once next to the cost pill.
  function renderRatingHeader(dict) {
    const cost = document.getElementById("cost-pill");
    if (!cost) return;
    let total = document.getElementById("rating-total-pill");
    let btn = document.getElementById("rate-all-btn");
    if (!total) {
      total = document.createElement("span");
      total.id = "rating-total-pill";
      total.className = "num-chip num-chip--neutral rating-total hidden";
      cost.insertAdjacentElement("afterend", total);
      btn = document.createElement("button");
      btn.id = "rate-all-btn";
      btn.type = "button";
      btn.className = "pill-btn";
      btn.innerHTML = `${SVG.gauge} <span></span>`;
      btn.addEventListener("click", () => startRating(null));
      total.insertAdjacentElement("afterend", btn);
    }
    const t = currentProject && currentProject.rating ? currentProject.rating.total : null;
    total.classList.toggle("hidden", t == null);
    total.className = `num-chip ${scoreClass(t)} rating-total${t == null ? " hidden" : ""}`;
    total.innerHTML = `${SVG.gauge} ${escapeHtml(dict.rating_total)} ${fmtScore(t)}`;
    total.title = currentProject && currentProject.rating ? `${dict.rating_total}: ${fmtScore(t)} · ${currentProject.rating.rated_at || ""}` : "";
    const hasVideo = ((currentProject && currentProject.assets) || []).some((a) => a.media_type === "video" && a.has_media && !a.is_mock);
    const busy = ratingJobScope() === "project";
    btn.classList.toggle("hidden", !hasVideo);
    btn.disabled = busy;
    btn.querySelector("span").textContent = busy ? dict.rating : dict.rate_all;
  }

  async function startRating(assetId) {
    const projId = pageState.read().project;
    const dict = I18N[pageState.read().lang] || I18N.en;
    const url = assetId
      ? `/api/projects/${encodeURIComponent(projId)}/assets/${encodeURIComponent(assetId)}/rate`
      : `/api/projects/${encodeURIComponent(projId)}/rate`;
    try {
      const res = await fetch(url, { method: "POST", headers: { "Content-Type": "application/json" }, body: "{}" });
      const data = await res.json().catch(() => ({}));
      if (res.status === 409 && data.running) { showToast(dict.rate_busy); return; }
      if (!res.ok) { showToast(data.error || `${dict.rate_failed} (HTTP ${res.status})`); return; }
      showToast(assetId ? dict.rate_started : dict.rate_all_started);
    } catch (err) {
      showToast(`${dict.rate_failed}: ${err.message}`);
    }
  }

  // Redo: open the comment drawer pre-filled with the rater's suggested feedback (editable, one click to send).
  function openRedo(assetId) {
    const asset = ((currentProject && currentProject.assets) || []).find((a) => a.id === assetId);
    const text = asset && asset.rating ? (asset.rating.suggested_feedback || "") : "";
    openComments.add(assetId);
    renderStudio();
    const entry = cardCache.get(assetId);
    const ta = entry && entry.el.querySelector(".comment-form textarea");
    if (ta) {
      if (!ta.value.trim()) ta.value = text;
      ta.focus();
      ta.setSelectionRange(ta.value.length, ta.value.length);
    }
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

  remuxBtn.addEventListener("click", triggerRemux);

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
  loadCharactersCatalog();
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

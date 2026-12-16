#!/usr/bin/env -S uv run
# /// script
# requires-python = ">=3.11"
# dependencies = [
#     "google-genai",
#     "pillow",
#     "pyyaml",
# ]
# ///
"""
Arneis AV Rater 🎧🎬 — multimodal AUDIO+VIDEO autorater (Gemini on Vertex AI).

It sends the actual mp4 (video AND audio track) to Gemini, so the model WATCHES and LISTENS:
wrong Italian word stress ("Zùrigo" instead of "Zurìgo", "tanti àuguri" instead of "tanti augùri"),
nonsense speech, lip-sync, morphing, garbled on-screen text, plot fit, likeness.

Usage:
  util/av_rater.py clip    --video X.mp4 --scene-text "..." [--language it|en|it+en|auto] [--refs DIR] [--keyframe K.png]
  util/av_rater.py project --dir OUTDIR [--language ...] [--no-montage] [--parallel 2] [--force]

Project mode caches each clip's result in video/scene_N/av_rating.json (reused while the mp4 and scene text are
unchanged) and retries 429 quota errors with exponential backoff.

Output: strict JSON on stdout (logs on stderr).
  clip:    {video_quality, audio_quality, overall, likeness, issues[], transcript{language,text}, suggested_feedback, model, rated_at}
  project: {clips: [{scene, video, ...clip}], montage: {...}|null, total, model, rated_at}

Scores are 0.0-10.0 with ONE decimal. total = 0.7*mean(clip overall) + 0.3*min(clip overall), then blended
75/25 with the montage overall if a montage was rated.

Auth: Vertex AI via ADC only (GOOGLE_CLOUD_PROJECT, default ric-cccwiki; location global). No API keys.
Env: ARNEIS_RATER_MODEL (default gemini-4-neon), ARNEIS_RATER_THINKING (default HIGH),
     ARNEIS_RATER_MAX_INLINE_MB (default 15: bigger videos are transcoded to 720p before upload),
     ARNEIS_RATER_HTTP_TIMEOUT (seconds per Gemini request, default 300).
"""
import argparse
import concurrent.futures
import io
import json
import os
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
PROJECT = os.getenv("GOOGLE_CLOUD_PROJECT") or os.getenv("ARNEIS_RATER_PROJECT") or "ric-cccwiki"
LOCATION = os.getenv("ARNEIS_RATER_LOCATION", "global")
MODEL = os.getenv("ARNEIS_RATER_MODEL", "gemini-4-neon")
THINKING = os.getenv("ARNEIS_RATER_THINKING", "HIGH")
MAX_INLINE_MB = float(os.getenv("ARNEIS_RATER_MAX_INLINE_MB", "15"))
HTTP_TIMEOUT_SEC = float(os.getenv("ARNEIS_RATER_HTTP_TIMEOUT", "300"))
AUTH_ERRORS = ("Reauthentication is needed", "UNAUTHENTICATED", "PERMISSION_DENIED", "403 Forbidden",
               "DefaultCredentialsError", "invalid_grant")
IMAGE_EXT = {".png", ".jpg", ".jpeg", ".webp"}

ISSUE_TYPES = ["pronunciation", "grammar", "nonsense_speech", "lip_sync", "artifact", "morphing",
               "text_garbled", "plot", "likeness", "audio_mix", "accent", "continuity", "other"]

SYSTEM = """You are ARNEIS AV RATER, a ruthless broadcast QA supervisor and Italian diction coach.
You receive a generated video clip WITH ITS AUDIO TRACK. You must actually WATCH every frame and LISTEN to every word.

Rubric (each 0.0-10.0, one decimal; be STRICT: 8.0+ only if genuinely broadcast-quality, 6-7.9 = usable with flaws,
<6 = must be redone):
- video_quality: realism, physics, artifacts, morphing faces/hands/objects, garbled or fake on-screen text/subtitles,
  composition and camera work.
- audio_quality: does the Italian sound NATIVE (Emilia-Romagna / standard Italian prosody, no English/Spanish accent),
  CORRECT WORD STRESS (e.g. Zurìgo NOT Zùrigo, augùri NOT àuguri, compleànno), grammar, words that actually make sense
  (no gibberish / invented words), voice-to-lip sync, music/ambience balance vs dialogue intelligibility.
  English lines: native-sounding, intelligible, correct words. If there is no speech, judge music/sfx/ambience only.
- overall: holistic, including how well the clip serves the SCENE TEXT (are the requested lines said? the action shown?).
- likeness: ONLY if reference photos are given: how much the main person IS that real person (face shape, hair, age,
  build). Otherwise null.

Transcribe EXACTLY what is said (not what should be said), with the language. Quote mispronunciations phonetically
with an accent on the stressed vowel as you HEAR it (e.g. "Zùrigo"), and the fix with the correct stress.
Each issue: type, severity (low|medium|high|critical), timestamp_sec (float, approx), quote (what you see/hear),
fix (concrete correction).
suggested_feedback: ONE short, concrete, imperative director note IN ITALIAN, ready to paste into a "Comment & Redo"
box for the video generator (max ~40 words), addressing the worst 1-3 problems, e.g.
"La voce dice 'Zùrigo': deve dire 'Zurìgo'; rimuovi i sottotitoli finti". If the clip is already excellent, say what
to keep and the single best improvement."""


def log(msg):
    print(msg, file=sys.stderr, flush=True)


def one_decimal(x):
    try:
        v = float(x)
    except (TypeError, ValueError):
        return None
    return round(min(max(v, 0.0), 10.0), 1)


def load_lexicon(language):
    """Diction hints from data/diction/<lang>.yaml (Italian only for now)."""
    if "it" not in (language or "auto") and language != "auto":
        return ""
    path = REPO_ROOT / "data" / "diction" / "it.yaml"
    if not path.exists():
        return ""
    import yaml

    data = yaml.safe_load(path.read_text()) or {}
    lines = [f"- {w['word']}: correct = {w['stressed']} ({w['phonetic']})"
             + (f"; common errors: {', '.join(w['wrong'])}" if w.get("wrong") else "")
             for w in data.get("words", [])]
    return "ITALIAN DICTION REFERENCE (correct word stress):\n" + "\n".join(lines)


def schema(with_likeness):
    issue = {"type": "OBJECT", "properties": {
        "type": {"type": "STRING", "enum": ISSUE_TYPES},
        "severity": {"type": "STRING", "enum": ["low", "medium", "high", "critical"]},
        "timestamp_sec": {"type": "NUMBER"},
        "quote": {"type": "STRING"},
        "fix": {"type": "STRING"}},
        "required": ["type", "severity", "timestamp_sec", "quote", "fix"]}
    props = {
        "transcript": {"type": "OBJECT", "properties": {
            "language": {"type": "STRING"}, "text": {"type": "STRING"}}, "required": ["language", "text"]},
        "video_quality": {"type": "NUMBER"},
        "audio_quality": {"type": "NUMBER"},
        "overall": {"type": "NUMBER"},
        "issues": {"type": "ARRAY", "items": issue},
        "suggested_feedback": {"type": "STRING"},
    }
    required = ["transcript", "video_quality", "audio_quality", "overall", "issues", "suggested_feedback"]
    if with_likeness:
        props["likeness"] = {"type": "NUMBER"}
        required.append("likeness")
    return {"type": "OBJECT", "properties": props, "required": required}


def video_bytes(path):
    """Inline mp4 bytes; transcode to 720p/~2Mbps (keeping audio) if bigger than MAX_INLINE_MB."""
    size_mb = Path(path).stat().st_size / 1e6
    if size_mb <= MAX_INLINE_MB:
        return Path(path).read_bytes()
    log(f"🗜️  {path} is {size_mb:.1f}MB > {MAX_INLINE_MB}MB: transcoding to 720p for upload")
    with tempfile.TemporaryDirectory() as td:
        out = Path(td) / "small.mp4"
        subprocess.run(["ffmpeg", "-nostdin", "-loglevel", "error", "-y", "-i", str(path), "-vf", "scale=-2:720",
                        "-c:v", "libx264", "-preset", "veryfast", "-b:v", "1800k", "-maxrate", "2200k",
                        "-bufsize", "4000k", "-c:a", "aac", "-b:a", "128k", str(out)],
                       check=True, stdin=subprocess.DEVNULL, timeout=300)
        return out.read_bytes()


def image_part(path, max_side=1024):
    from google.genai import types
    from PIL import Image

    img = Image.open(path).convert("RGB")
    img.thumbnail((max_side, max_side))
    buf = io.BytesIO()
    img.save(buf, format="JPEG", quality=88)
    return types.Part.from_bytes(data=buf.getvalue(), mime_type="image/jpeg")


def ref_images(refs_dir, limit=6):
    if not refs_dir:
        return []
    d = Path(refs_dir)
    if not d.is_dir():
        return []
    return sorted(p for p in d.rglob("*") if p.suffix.lower() in IMAGE_EXT)[:limit]


def call_gemini(parts, resp_schema, retries=6):
    from google import genai
    from google.genai import types

    # Per-request HTTP timeout: a stuck multimodal call must fail (and be retried) instead of hanging forever.
    client = genai.Client(vertexai=True, project=PROJECT, location=LOCATION,
                          http_options=types.HttpOptions(timeout=int(HTTP_TIMEOUT_SEC * 1000)))
    last = None
    for attempt in range(retries):
        try:
            kwargs = dict(system_instruction=SYSTEM, response_mime_type="application/json",
                          response_schema=resp_schema, temperature=0.4)
            try:
                cfg = types.GenerateContentConfig(**kwargs, thinking_config=types.ThinkingConfig(thinking_level=THINKING))
                resp = client.models.generate_content(model=MODEL, contents=parts, config=cfg)
            except Exception as e:  # model/sdk without thinking_level support
                if "thinking" not in str(e).lower():
                    raise
                resp = client.models.generate_content(model=MODEL, contents=parts,
                                                      config=types.GenerateContentConfig(**kwargs))
            text = (resp.text or "").strip()
            if text.startswith("```"):
                text = text.strip("`").split("\n", 1)[1].rsplit("```", 1)[0]
            return json.loads(text)
        except Exception as e:
            last = e
            msg = str(e)
            log(f"⚠️  rater attempt {attempt + 1} failed: {msg[:160]}")
            if any(k in msg for k in AUTH_ERRORS):  # human action needed (re-login / scopes): never retry
                raise RuntimeError(f"auth error, run `gcloud auth application-default login`: {msg[:300]}")
            if attempt + 1 < retries:
                # 429 TPM quota: back off hard (video+audio requests are token-heavy)
                time.sleep(min(30 * (2 ** attempt), 240) if ("429" in msg or "RESOURCE_EXHAUSTED" in msg) else 3)
    raise RuntimeError(f"rater failed after {retries} attempts: {last}")


def normalize(data, with_likeness):
    issues = []
    for i in data.get("issues") or []:
        if not isinstance(i, dict):
            continue
        issues.append({
            "type": str(i.get("type", "other")),
            "severity": str(i.get("severity", "medium")),
            "timestamp_sec": round(float(i.get("timestamp_sec") or 0.0), 1),
            "quote": str(i.get("quote", "")),
            "fix": str(i.get("fix", "")),
        })
    order = {"critical": 0, "high": 1, "medium": 2, "low": 3}
    issues.sort(key=lambda i: order.get(i["severity"], 4))
    tr = data.get("transcript") or {}
    if isinstance(tr, str):
        tr = {"language": "unknown", "text": tr}
    return {
        "video_quality": one_decimal(data.get("video_quality")),
        "audio_quality": one_decimal(data.get("audio_quality")),
        "overall": one_decimal(data.get("overall")),
        "likeness": one_decimal(data.get("likeness")) if with_likeness else None,
        "issues": issues,
        "transcript": {"language": str(tr.get("language", "unknown")), "text": str(tr.get("text", ""))},
        "suggested_feedback": str(data.get("suggested_feedback", "")).strip(),
        "model": MODEL,
        "rated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
    }


def rate_clip(video, scene_text, language="auto", refs=None, keyframe=None, kind="scene clip"):
    from google.genai import types

    refs_list = ref_images(refs)
    with_likeness = bool(refs_list)
    parts = []
    if refs_list:
        parts.append(types.Part.from_text(text=f"REFERENCE PHOTOS of the real person ({len(refs_list)}):"))
        parts += [image_part(p) for p in refs_list]
    if keyframe and Path(keyframe).exists():
        parts.append(types.Part.from_text(text="KEYFRAME (intended first frame):"))
        parts.append(image_part(keyframe))
    parts.append(types.Part.from_text(text=f"THE {kind.upper()} TO RATE (video with audio track):"))
    parts.append(types.Part.from_bytes(data=video_bytes(video), mime_type="video/mp4"))
    lang_note = {"it": "Expected spoken language: Italian.", "en": "Expected spoken language: English.",
                 "it+en": "Expected spoken languages: Italian and English (bilingual)."}.get(
        language, "Detect the spoken language(s) yourself.")
    lexicon = load_lexicon(language)
    parts.append(types.Part.from_text(text=(
        f"SCENE TEXT (what the director asked for):\n{scene_text.strip()}\n\n{lang_note}\n\n{lexicon}\n\n"
        "Rate it now. Return strict JSON only.")))
    log(f"🎧 rating {video} ({MODEL})")
    return normalize(call_gemini(parts, schema(with_likeness)), with_likeness)


def project_total(clip_scores, montage_score=None):
    scores = [s for s in clip_scores if s is not None]
    if not scores:
        return one_decimal(montage_score) if montage_score is not None else None
    total = 0.7 * (sum(scores) / len(scores)) + 0.3 * min(scores)
    if montage_score is not None:
        total = 0.75 * total + 0.25 * montage_score
    return one_decimal(total)


def guess_language(text):
    t = f" {text.lower()} "
    it = any(w in t for w in [" auguri", " compleanno", " squadra", " ciao", " non ", " siamo", " leggenda",
                              " italian", "zurigo", " grazie"])
    en = any(w in t for w in [" let's", " happy birthday", " we ", " the ", " cheers", " english"])
    return "it+en" if it and en else ("it" if it else ("en" if en else "auto"))


def rate_project(outdir, language=None, montage=True, parallel=2, refs=None, force=False):
    import yaml

    outdir = Path(outdir)
    state = yaml.safe_load((outdir / ".state.yaml").read_text()) or {}
    jobs = []
    for s in state.get("scenes") or []:
        video = outdir / "video" / f"scene_{s['scene']}" / "video.mp4"
        if not video.exists() or Path(f"{video}.mock").exists():
            continue
        text = str(s.get("description", ""))
        kf = outdir / "video" / f"scene_{s['scene']}" / "keyframe.png"
        jobs.append((s["scene"], video, text, kf if kf.exists() else None))

    def run(job):
        scene, video, text, kf = job
        cache = video.parent / "av_rating.json"
        sig = {"video_mtime": video.stat().st_mtime, "video_size": video.stat().st_size, "scene_text": text, "model": MODEL}
        if not force and cache.exists():
            try:
                cached = json.loads(cache.read_text())
                if cached.get("_sig") == sig:
                    log(f"♻️  scene {scene}: cached rating (video unchanged), overall {cached.get('overall')}")
                    return {"scene": scene, "video": str(video.relative_to(outdir)),
                            **{k: v for k, v in cached.items() if k != "_sig"}}
            except Exception:
                pass
        try:
            r = rate_clip(video, text, language or guess_language(text), refs=refs, keyframe=kf)
            cache.write_text(json.dumps({**r, "_sig": sig}, ensure_ascii=False, indent=2))
            log(f"✅ scene {scene}: video {r['video_quality']} audio {r['audio_quality']} overall {r['overall']}")
        except Exception as e:  # a single failing clip must not kill the project rating
            r = {"error": str(e)[:500], "overall": None}
            log(f"❌ scene {scene}: {str(e)[:200]}")
        return {"scene": scene, "video": str(video.relative_to(outdir)), **r}

    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, parallel)) as ex:
        clips = list(ex.map(run, jobs))

    montage_res = None
    if montage:
        candidates = []
        for y in outdir.glob("*.yaml"):
            if y.name.startswith("."):
                continue
            try:
                spec = (yaml.safe_load(y.read_text()) or {}).get("spec") or {}
            except Exception:
                continue
            if spec.get("output_filename"):
                candidates.append(outdir / spec["output_filename"])
        candidates += [p for p in sorted(outdir.glob("*.mp4"))]
        final = next((p for p in candidates if p.exists() and not Path(f"{p}.mock").exists()), None)
        if final:
            story = "\n".join(f"SCENE {s.get('scene')}: {str(s.get('description', '')).strip()}"
                              for s in state.get("scenes") or [])
            text = f"FINAL MONTAGE of '{state.get('project_title', '')}' (title card + scenes + music).\n{story}"
            try:
                montage_res = {"video": final.name,
                               **rate_clip(final, text, language or guess_language(story), kind="final montage")}
            except Exception as e:
                montage_res = {"video": final.name, "error": str(e)[:500], "overall": None}

    return {
        "clips": clips,
        "montage": montage_res,
        "total": project_total([c.get("overall") for c in clips], montage_res and montage_res.get("overall")),
        "model": MODEL,
        "rated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
    }


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    c = sub.add_parser("clip", help="rate one clip")
    c.add_argument("--video", required=True)
    c.add_argument("--scene-text", required=True)
    c.add_argument("--language", default="auto", choices=["it", "en", "it+en", "auto"])
    c.add_argument("--refs")
    c.add_argument("--keyframe")
    p = sub.add_parser("project", help="rate every scene clip + final montage of an output dir")
    p.add_argument("--dir", required=True)
    p.add_argument("--language", choices=["it", "en", "it+en", "auto"])
    p.add_argument("--refs")
    p.add_argument("--no-montage", action="store_true")
    p.add_argument("--parallel", type=int, default=2)
    p.add_argument("--force", action="store_true", help="ignore cached per-clip ratings (video/scene_N/av_rating.json)")
    a = ap.parse_args()

    try:
        if a.cmd == "clip":
            if not Path(a.video).exists():
                raise SystemExit(f"video not found: {a.video}")
            res = rate_clip(a.video, a.scene_text, a.language, refs=a.refs, keyframe=a.keyframe)
        else:
            res = rate_project(a.dir, a.language, montage=not a.no_montage, parallel=a.parallel, refs=a.refs,
                               force=a.force)
    except RuntimeError as e:
        log(f"❌ {e}")
        sys.exit(2)
    print(json.dumps(res, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()

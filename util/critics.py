#!/usr/bin/env -S uv run
# /// script
# requires-python = ">=3.11"
# dependencies = [
#     "google-genai",
#     "pillow",
# ]
# ///
"""
Arneis Adversarial Critics 🎭 — reusable Gemini-on-Vertex critics for video projects.

Critics (strict JSON on stdout):
  * Jean-Luc 🇫🇷  — snobbish Cahiers du Cinéma cinéaste. Scores storyboards (plot) and rendered clips/sequences.
  * Mamma 🇮🇹     — Riccardo's mother ("ogni scarrafone è bello a mamma sua"): face-likeness critic vs reference photos.
  * Writer ✍️     — rewrites scenes given canon + critic demands (helper for plot rounds).

Usage:
  util/critics.py plot  --storyboard sb.json [--video final.mp4]
  util/critics.py clip  --video x.mp4 --refs DIR --keyframe k.png --scene-text "..." [--storyboard sb.json] [--critic both|mamma|jeanluc]
  util/critics.py write --storyboard sb.json --brief brief.txt [--critique crit.json] [--keep 1]

Storyboard JSON: {"title": "...", "brief": "...", "scenes": [{"scene": 1, "title": "...", "description": "..."}, ...]}

Auth: Vertex AI via ADC only (GOOGLE_CLOUD_PROJECT, default ric-cccwiki; location global). No API keys.
Env: ARNEIS_CRITIC_MODEL (default gemini-4-neon), ARNEIS_CRITIC_VISION_MODEL (default gemini-4-neon),
     ARNEIS_CRITIC_THINKING (default HIGH).
"""
import argparse
import io
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

from google import genai
from google.genai import types

PROJECT = os.getenv("GOOGLE_CLOUD_PROJECT") or os.getenv("ARNEIS_CRITIC_PROJECT") or "ric-cccwiki"
LOCATION = os.getenv("ARNEIS_CRITIC_LOCATION", "global")
TEXT_MODEL = os.getenv("ARNEIS_CRITIC_MODEL", "gemini-4-neon")
VISION_MODEL = os.getenv("ARNEIS_CRITIC_VISION_MODEL", "gemini-4-neon")
THINKING = os.getenv("ARNEIS_CRITIC_THINKING", "HIGH")
FRAME_TIMES = [1.0, 4.0, 7.0]

JEANLUC_PERSONA = """You are JEAN-LUC, a snobbish, chain-smoking French cinéaste and critic from the Cahiers du Cinéma.
You hate almost everything, especially lazy Hollywood clichés, AI slop and comedy without timing. You sprinkle French
("quelle horreur", "mon Dieu", "c'est nul", "bof") into English. You are STINGY: 5 = mediocre, 7 = decent,
8 = genuinely good, 9+ ONLY for something you would grudgingly admit is brilliant (tight setup->payoff, surprising
but inevitable gags, real emotion, perfect rhythm). Never inflate. But be fair: if it is genuinely great, say so.
Your demands must be CONCRETE and actionable (what to show, what line to say, what to cut), not vague."""

MAMMA_PERSONA = """Sei la MAMMA di Riccardo, una mamma italiana con la "sindrome dello scarrafone" (ogni scarrafone è bello a
mamma sua). Conosci la faccia di tuo figlio alla perfezione e sei FEROCEMENTE protettiva. Ti vengono date le FOTO VERE
di Riccardo (riferimento) e poi le immagini generate (keyframe + fotogrammi del video). Devi dire quanto il ragazzo nei
fotogrammi è DAVVERO il tuo Riccardo: forma del viso (squadrata/larga, mascella forte), capelli corti grigi un po' a
spazzola e stempiati, occhi chiari, sorriso furbo, corporatura vera (robusto/atletico, NON grasso), età vera (~45 anni,
NON un vecchio). Deve essere SEMPRE senza barba (rasato: niente barba, baffi o pizzetto — anche se nelle foto ha un po' di
barba grigia, nel film deve essere rasato, e la rasatura NON abbassa il voto). Niente occhiali (lui non li porta).
Ti arrabbi tantissimo se lo fanno più vecchio, più grasso, più brutto, calvo, con gli occhiali, o se è proprio un
estraneo. Sei severa: 9+ solo se lo riconosceresti al primo colpo in mezzo alla folla; 7 = "un po' ci somiglia";
5 o meno = "ma chi è questo?!". Valuti anche la qualità visiva (deformazioni, mani strane, facce che cambiano tra i
fotogrammi). Scrivi come una mamma italiana (affettuosa, drammatica, un po' esagerata) ma con correzioni SPECIFICHE."""


def client():
    return genai.Client(vertexai=True, project=PROJECT, location=LOCATION)


def gen_config(system, schema=None):
    kwargs = dict(system_instruction=system, response_mime_type="application/json", temperature=1.0)
    if schema:
        kwargs["response_schema"] = schema
    try:
        kwargs["thinking_config"] = types.ThinkingConfig(thinking_level=THINKING)
    except Exception:
        pass
    return types.GenerateContentConfig(**kwargs)


def call_json(model, system, parts, schema=None, retries=3):
    last = None
    for attempt in range(retries):
        try:
            try:
                cfg = gen_config(system, schema)
                resp = client().models.generate_content(model=model, contents=parts, config=cfg)
            except Exception as e:  # thinking_level not supported by this model/sdk -> retry without
                if "thinking" not in str(e).lower():
                    raise
                cfg = gen_config(system, schema)
                cfg.thinking_config = None
                resp = client().models.generate_content(model=model, contents=parts, config=cfg)
            text = (resp.text or "").strip()
            if text.startswith("```"):
                text = text.strip("`").split("\n", 1)[1].rsplit("```", 1)[0]
            return json.loads(text)
        except Exception as e:
            last = e
            print(f"⚠️  critic attempt {attempt + 1} failed: {e}", file=sys.stderr)
    raise SystemExit(f"❌ critic failed after {retries} attempts: {last}")


def image_part(path, max_side=1024):
    from PIL import Image

    img = Image.open(path).convert("RGB")
    img.thumbnail((max_side, max_side))
    buf = io.BytesIO()
    img.save(buf, format="JPEG", quality=88)
    return types.Part.from_bytes(data=buf.getvalue(), mime_type="image/jpeg")


def extract_frames(video, outdir, times=FRAME_TIMES):
    frames = []
    for t in times:
        out = Path(outdir) / f"{Path(video).parent.name}_{Path(video).stem}_{int(t)}s.jpg"
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-ss", str(t), "-i", str(video), "-frames:v", "1",
                        "-vf", "scale=1024:-1", str(out)], check=True)
        if out.exists():
            frames.append(out)
    return frames


def storyboard_text(sb):
    lines = [f"TITLE: {sb.get('title', '')}", f"BRIEF: {sb.get('brief', '')}", ""]
    for s in sb["scenes"]:
        lines.append(f"SCENE {s['scene']} — {s.get('title', '')}: {s['description'].strip()}")
    return "\n".join(lines)


# ---------------------------------------------------------------- Jean-Luc
PLOT_DIMENSIONS = ["hook", "escalation", "comedic_payoff", "coherence_with_scene_1", "birthday_emotional_beat",
                   "originality", "trailer_rhythm"]


def jeanluc_plot(sb, video=None):
    schema = {
        "type": "OBJECT",
        "properties": {
            "scores": {"type": "OBJECT", "properties": {d: {"type": "NUMBER"} for d in PLOT_DIMENSIONS},
                       "required": PLOT_DIMENSIONS},
            "per_scene": {"type": "ARRAY", "items": {"type": "OBJECT", "properties": {
                "scene": {"type": "INTEGER"}, "score": {"type": "NUMBER"}, "verdict": {"type": "STRING"},
                "rewrite_demand": {"type": "STRING"}}, "required": ["scene", "score", "verdict", "rewrite_demand"]}},
            "overall": {"type": "NUMBER"},
            "quote": {"type": "STRING", "description": "Your single most cutting/funny one-liner about this work"},
            "rewrite_demands": {"type": "ARRAY", "items": {"type": "STRING"}},
        },
        "required": ["scores", "per_scene", "overall", "quote", "rewrite_demands"],
    }
    task = ("Judge this 4-scene x 8-second birthday trailer STORYBOARD (scene 1 is locked canon and already shot; "
            "scenes 2-4 must flow from it). Score each dimension 1-10, give per-scene scores (including scene 1), "
            "an `overall` (holistic, not a naive average; be stingy), your sharpest quote, and concrete rewrite demands "
            "for scenes 2-4. Each scene is ONE 8-second shot/beat for an AI video model: judge also whether it is "
            "filmable in 8s (one clear visual action, one line of dialogue).\n\n" + storyboard_text(sb))
    parts = [task]
    if video:
        parts = [types.Part.from_bytes(data=Path(video).read_bytes(), mime_type="video/mp4"),
                 task + "\n\nThe attached video is the RENDERED trailer sequence: judge the storyboard AND how well the "
                 "rendered sequence actually delivers it (imagery, acting, timing, audio/dialogue). Your `overall` must "
                 "reflect the rendered result."]
    return call_json(TEXT_MODEL if not video else VISION_MODEL, JEANLUC_PERSONA, parts, schema)


def jeanluc_clip(video, scene_text, sb=None):
    schema = {
        "type": "OBJECT",
        "properties": {
            "storytelling": {"type": "NUMBER"}, "imagery": {"type": "NUMBER"}, "comedy_timing": {"type": "NUMBER"},
            "fidelity_to_scene_text": {"type": "NUMBER"}, "audio_dialogue": {"type": "NUMBER"},
            "score": {"type": "NUMBER", "description": "holistic clip score 1-10, stingy"},
            "quote": {"type": "STRING"},
            "fixes": {"type": "ARRAY", "items": {"type": "STRING"}},
        },
        "required": ["storytelling", "imagery", "comedy_timing", "fidelity_to_scene_text", "audio_dialogue", "score",
                     "quote", "fixes"],
    }
    ctx = f"\n\nFULL STORYBOARD CONTEXT:\n{storyboard_text(sb)}" if sb else ""
    task = (f"Judge this rendered 8-second clip. Intended scene: {scene_text}{ctx}\n\n"
            "Score 1-10 each dimension and a holistic `score` (stingy). `fixes` = concrete instructions for the next "
            "take (camera, action, acting, dialogue delivery, what to remove). Ignore that the protagonist's exact face "
            "identity is judged by someone else; judge cinema.")
    parts = [types.Part.from_bytes(data=Path(video).read_bytes(), mime_type="video/mp4"), task]
    return call_json(VISION_MODEL, JEANLUC_PERSONA, parts, schema)


# ---------------------------------------------------------------- Mamma
def mamma_clip(video, refs_dir, keyframe=None, scene_text="", frames_dir=None):
    schema = {
        "type": "OBJECT",
        "properties": {
            "likeness": {"type": "NUMBER", "description": "1-10: is this REALLY my Riccardo?"},
            "keyframe_likeness": {"type": "NUMBER"},
            "frames_likeness": {"type": "ARRAY", "items": {"type": "NUMBER"}},
            "visual_quality": {"type": "NUMBER"},
            "clean_shaven": {"type": "BOOLEAN"}, "glasses": {"type": "BOOLEAN"},
            "looks_older": {"type": "BOOLEAN"}, "looks_fatter": {"type": "BOOLEAN"},
            "commento": {"type": "STRING", "description": "in italiano, da mamma"},
            "correzioni": {"type": "ARRAY", "items": {"type": "STRING"},
                           "description": "specific fixes, written in ENGLISH so a video prompt engineer can apply them"},
        },
        "required": ["likeness", "keyframe_likeness", "frames_likeness", "visual_quality", "clean_shaven", "glasses",
                     "looks_older", "looks_fatter", "commento", "correzioni"],
    }
    refs = sorted(p for p in Path(refs_dir).expanduser().iterdir() if p.suffix.lower() in (".png", ".jpg", ".jpeg", ".webp"))
    parts = ["FOTO VERE DI RICCARDO (riferimento):"]
    parts += [image_part(r, 768) for r in refs[:6]]
    if keyframe and Path(keyframe).exists():
        parts += ["KEYFRAME GENERATO (primo fotogramma):", image_part(keyframe)]
    tmp = frames_dir or tempfile.mkdtemp(prefix="critic_frames_")
    frames = extract_frames(video, tmp) if video else []
    for f, t in zip(frames, FRAME_TIMES):
        parts += [f"FOTOGRAMMA DEL VIDEO a {t:.0f}s:", image_part(f)]
    parts.append(f"Scena: {scene_text}\n\nGiudica (likeness = il tuo voto complessivo, dominato dai fotogrammi del video "
                 "in cui si vede il protagonista; se il protagonista non si vede in faccia o è un altro, voto basso). "
                 "Le altre persone (amici) non contano: guarda solo il protagonista.")
    out = call_json(VISION_MODEL, MAMMA_PERSONA, parts, schema)
    out["frames"] = [str(f) for f in frames]
    return out


# ---------------------------------------------------------------- Writer
WRITER_PERSONA = """You are an award-winning comedy trailer writer (think 90s action-trailer parody meets silent slapstick
in the style of a clumsy deadpan British comedian — but NEVER name real people, films, brands or copyrighted characters;
describe generically). You write for an AI video model: each scene is ONE continuous 8-second shot with ONE clear visual
action, a precise location, a clear setup->payoff gag, and exactly ONE short spoken line (Italian or English, quoted)
or a trailer voiceover line. Keep the protagonist referred to as "Riccardo" or "the hero" (never "chubby", "fat", "old",
"bald"). Keep him wearing the same yellow polo shirt as scene 1 and holding red wine for continuity."""


def writer(sb, brief, critique=None, keep=(1,)):
    schema = {
        "type": "OBJECT",
        "properties": {
            "logline": {"type": "STRING"},
            "scenes": {"type": "ARRAY", "items": {"type": "OBJECT", "properties": {
                "scene": {"type": "INTEGER"}, "title": {"type": "STRING"}, "description": {"type": "STRING"}},
                "required": ["scene", "title", "description"]}},
        },
        "required": ["logline", "scenes"],
    }
    crit = f"\n\nCRITIC FEEDBACK ON THE PREVIOUS DRAFT (address every demand):\n{json.dumps(critique, ensure_ascii=False, indent=1)}" if critique else ""
    task = (f"BRIEF:\n{brief}\n\nCURRENT STORYBOARD:\n{storyboard_text(sb)}{crit}\n\n"
            f"Rewrite the scenes NOT in {list(keep)} (those are locked canon: copy them verbatim). Return all 4 scenes. "
            "Each description: 60-110 words, starts with '8-second', concrete filmable visuals, one quoted line.")
    return call_json(TEXT_MODEL, WRITER_PERSONA, [task], schema)


def main():
    ap = argparse.ArgumentParser(description="Arneis adversarial critics (Jean-Luc, Mamma, Writer)")
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("plot")
    p.add_argument("--storyboard", required=True)
    p.add_argument("--video")
    c = sub.add_parser("clip")
    c.add_argument("--video", required=True)
    c.add_argument("--refs", default="~/.gemini/config/skills/nano-banana-ricc/assets/riccardo")
    c.add_argument("--keyframe")
    c.add_argument("--scene-text", default="")
    c.add_argument("--storyboard")
    c.add_argument("--frames-dir")
    c.add_argument("--critic", default="both", choices=["both", "mamma", "jeanluc"])
    w = sub.add_parser("write")
    w.add_argument("--storyboard", required=True)
    w.add_argument("--brief", required=True, help="text file with the creative brief")
    w.add_argument("--critique")
    w.add_argument("--keep", default="1")
    a = ap.parse_args()

    if a.cmd == "plot":
        res = jeanluc_plot(json.loads(Path(a.storyboard).read_text()), a.video)
    elif a.cmd == "clip":
        sb = json.loads(Path(a.storyboard).read_text()) if a.storyboard else None
        res = {}
        if a.critic in ("both", "mamma"):
            res["mamma"] = mamma_clip(a.video, a.refs, a.keyframe, a.scene_text, a.frames_dir)
        if a.critic in ("both", "jeanluc"):
            res["jeanluc"] = jeanluc_clip(a.video, a.scene_text, sb)
        if "mamma" in res and "jeanluc" in res:
            res["clip_score"] = min(res["mamma"]["likeness"], res["jeanluc"]["score"])
    else:
        crit = json.loads(Path(a.critique).read_text()) if a.critique else None
        keep = tuple(int(x) for x in a.keep.split(",") if x)
        res = writer(json.loads(Path(a.storyboard).read_text()), Path(a.brief).read_text(), crit, keep)
    print(json.dumps(res, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()

# Spec: New Project Wizard in Arneis Studio

**Track type:** Feature · **Repo:** `media-arneis` · **Branch:** `202612-arneis-studio`

## Overview
Add a **"New project" / "Nuovo progetto"** button to Arneis Studio (Synoptic header and Studio header) that opens a 5-step wizard and creates a ready-to-run `VideoProject` (N scenes × 8s), then launches generation and optionally the adversarial critic loop. Everything done today by hand-editing YAML and chatting with the agent becomes a guided, permalinkable UI flow.

## Functional Requirements

### FR1 — Entry points and routing
- "New project" button in the Synoptic and Studio headers (monochrome SVG `plus` icon).
- Dedicated page `new.html?step=1..5&draft=<id>`; every field is persisted server-side in a draft so **F5 never loses work** (URL query > server draft > defaults).
- Drafts live in `out/.drafts/<draft_id>.yaml` (gitignored like `out/`), listed as "Drafts" on the Synoptic.

### FR2 — Step 1: Idea ("pulsantiera idee di trama")
- Inputs: theme/occasion (free text), language(s) (IT / EN / IT+EN), tone chips (Action trailer, Mr.-Bean comedy, Noir, Pixar kids, Documentary…), number of scenes (default 4, 2–8).
- **"Proponi idee"** → Gemini 4 (`gemini-4-hydrogen`, thinking MEDIUM, Vertex `global`) returns **3–5 pitch cards**: title, logline, per-scene beats (one 8s visual action + one dialogue/VO line), tone.
- **Every pitch card has an attention-grabbing Nano Banana image** (`gemini-nano-banana-2.1`, Vertex `global`): either a mood/ambience poster of the idea or a storyboard schema of the 4 beats, rendered with the chosen cast as references when a cast is set. Images are generated in parallel and cached per card; the card shows a skeleton until its image arrives.
- Each card is **pre-scored by Jean-Luc** (plot critic) with score + one-line verdict.
- Actions: pick a card, edit beats inline, **"Rigenera idee"**, or write the storyboard from scratch.
- Generated prompts never name copyrighted characters, celebrities or brands (generic descriptions), matching the Veo content-policy lesson.

### FR3 — Step 2: Cast
- Character picker (multi-select chips with avatar thumb, name, emoji), sourced from:
  - public `data/characters/*/character.yaml`;
  - **private gprism characters** auto-discovered from the main checkout's `.git-privatize/data/characters/` (resolved through `git rev-parse --git-common-dir`, so it also works from worktrees), overridable with `ARNEIS_PRIVATE_CHARACTERS_DIR`.
- **Family first:** Riccardo, Kate, Alessandro (Ale) and Sebastian (Seby) are pinned at the top of the picker; **Lucilla (Nonna)** is pinned too as soon as `data/characters/lucilla/` exists (not present today). Other characters (Aline, Yukihiro, Zenzile, 2016 variants…) go under "Altri".
- Private characters show a **lock badge** and their photos are served only via the existing safe thumb route, **only on localhost binds**; they are never copied into the repo, drafts store only their ids.
- Per scene: which characters appear (default: whole cast), so scenes without people stay text-to-video.
- Shows each character's `visual_look` and lets you open/edit its identity notes (e.g. "clean-shaven, no glasses").

### FR4 — Step 3: Style & Models
- Video / image / music model selects from `etc/models.yaml` (unsupported models disabled, staleness badge), aspect ratio (16:9 default), trailer title/subtitle, end card text, background music prompt, music volume, transition length.

### FR5 — Step 4: Budget & adversarial critics
- **Max video rounds per scene** (default 10) and a **max total \$ estimate** (computed from `Pricing` × scenes × rounds, shown live).
- Critic toggles, thresholds and editable personas:
  - **Jean-Luc** (plot, French cinéaste who hates everything): overall storyboard threshold, default **> 9**;
  - **Mamma di Riccardo** (likeness, "sindrome dello scarrafone"): per-clip threshold, default **> 8.5**; only active if the cast is non-empty;
  - **Graphics critic** (optional): per-clip visual quality threshold.
- Reuses the `util/critics.py` loop currently being built by the showrunner (CLI + JSON contract).

### FR6 — Step 5: Review & Launch
- Read-only summary (story, cast with lock badges, models, budget, critics) + generated spec YAML preview.
- **"Create project"** writes `out/<timestamp>_<slug>/` with the spec YAML (`apiVersion media-arneis.palladius.it/v1`, `kind: VideoProject`, `characters`, scenes with `title`/`description`/`characters`, `trailer_title`, `end_text`, `background_music`), `.state.yaml` (cast, models, budget, critics config), and redirects to `studio.html?project=…`.
- **"Create & generate"** also spawns `arnectl apply`/`resume`; **"Create, generate & run critics"** spawns the critic loop with the chosen budget.

### FR6b — Autorating feedback loop (images, text, video, audio)
- An autorater agent **looks at every generated artifact** (pitch text, Nano Banana images, keyframes, video clips including their audio) and scores it 0.0–10.0 with one decimal (reuses `Arneis::AvRater` / `util/av_rater.py` for clips and a multimodal Gemini rater for images/text).
- Quality bands: **8.0+ = good**, **6.0–7.9 = worth watching**, **≤ 5.5 = discard**.
- **Auto-redo:** any artifact scoring < 5.0 (≤ 5.5 allowed) is dropped automatically and regenerated, injecting the rater's issues as director feedback, until it reaches **6.0+** or the per-scene budget (max rounds) is exhausted; the best take is kept.
- Every score and the rater's suggested fix are visible in the UI; below 8.0 the "Rifallo" button pre-fills the comment box with the suggested feedback.

### FR7 — Backend API
- `GET /api/characters?include_private=1` (adds `private: true`), `POST /api/drafts`, `GET/PATCH /api/drafts/:id`, `POST /api/drafts/:id/ideas` (pitch cards + Jean-Luc pre-scores), `POST /api/drafts/:id/create` (`{generate: bool, critics: bool}`).
- Input validation through the existing dry-validation `VideoProjectContract` before anything is written.

## Non-Functional Requirements
- Carlessian UI rules: dark-first, monochrome `currentColor` icons, no emoji in controls, EN+IT strings, tabular-nums, permalink + F5 invariant, Carlessian header/footer, passes `audit_webapp.mjs`.
- No real AI calls in unit tests (Gemini mocked); `just test` stays fast.
- Vertex AI via ADC only (no Gemini API keys).
- Private character data never leaves the machine and never enters git (spec test asserts gitignore + localhost-only serving).

## Acceptance Criteria
- [ ] From Synoptic, "New project" → 5 steps → "Create & generate" produces a running VideoProject visible live in Studio.
- [ ] "Proponi idee" on a theme returns ≥3 pitch cards each with a Jean-Luc score **and an attention-grabbing Nano Banana image** (mood poster or storyboard schema); "Rigenera idee" returns new ones.
- [ ] Cast step pins **Riccardo, Kate, Ale, Seby** (and **Lucilla** if her folder exists) at the top, with a lock badge for the gprism private ones; other characters are listed under "Altri".
- [ ] Budget step shows a live \$ estimate that updates with scenes × rounds; critic thresholds persist into the project state.
- [ ] Reloading (F5) on any step restores exactly the same draft and step.
- [ ] `just test` green with new specs for drafts, private character discovery and project creation.
- [ ] Autorating loop: every image/text/clip gets a 0.0–10.0 score; anything < 5.0 is auto-dropped and regenerated until ≥ 6.0 or budget exhausted; 8.0+ shown as good, 6.0–7.9 as worth watching.

## Out of Scope (v1)
- KidsStory, CharacterImage, PowerColon in the wizard (shown as "coming soon").
- Uploading new character photos from the browser.
- Multi-user / non-localhost deployments.

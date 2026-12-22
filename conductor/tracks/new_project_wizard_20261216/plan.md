# Plan: New Project Wizard in Arneis Studio

Every task follows `conductor/workflow.md`: write the failing spec (Red), implement (Green), refactor, `just test` + `standardrb`, commit, git note.

## Phase 1: Characters (incl. gprism private) + Drafts backend [checkpoint: 243d9ca]
- [x] Task: Private character discovery `2f2e069`
    - [x] Write specs: `Character.all(include_private: true)` finds characters in a fake `.git-privatize/data/characters` dir, marks them `private?`, honours `ARNEIS_PRIVATE_CHARACTERS_DIR`, and resolves the main checkout via `git rev-parse --git-common-dir` from a worktree
    - [x] Implement `Character.private_dirs` + `private?` flag (no files copied into the repo)
- [x] Task: Characters API with private flag `9811bd1`
    - [x] Write specs: `GET /api/characters?include_private=1` returns `private: true` entries; thumb route serves private photos only for localhost hosts; ids, not paths, in all payloads
    - [x] Implement in `server.rb` / `project_store.rb`
- [x] Task: Draft store + API `daba63e`
    - [x] Write specs: `POST /api/drafts`, `GET`/`PATCH /api/drafts/:id` persist to `out/.drafts/<id>.yaml`; id validation (no traversal); drafts listed in `GET /api/projects` as `kind: Draft`
    - [x] Implement `Arneis::Web::DraftStore`
- [x] Task: Phase Verification & Checkpoint (Refer to workflow.md) `243d9ca`

## Phase 2: Idea generation ("pulsantiera idee di trama") [checkpoint: d9b2946]
- [x] Task: Pitch generator `96bd7bd`
    - [x] Write specs (Gemini mocked): `Arneis::PitchGenerator#generate(theme:, tone:, languages:, scenes:, cast:)` returns 3–5 cards `{title, logline, tone, beats: [{title, description, line}]}`; strips copyrighted names; robust JSON parsing
    - [x] Implement with `gemini-4-hydrogen` (thinking MEDIUM, Vertex `global`)
- [x] Task: Jean-Luc pre-score `8161037`
    - [x] Write specs: each card gets `{score, verdict}` from the plot critic adapter (reusing the `util/critics.py plot` JSON contract; adapter mocked in specs)
    - [x] Implement `Arneis::Critics` Ruby adapter around `util/critics.py`
- [x] Task: Pitch card Nano Banana image `833bfc2`
    - [x] Write specs (Imagen mocked): each card gets an attention-grabbing image (mood poster or 4-beat storyboard schema) generated in parallel with the cast as references, cached as `out/.drafts/<id>/pitch_<n>.png`, served via a safe route
    - [x] Implement in `PitchGenerator` / ideas endpoint (skeleton until ready)
- [x] Task: `POST /api/drafts/:id/ideas` endpoint (+ "Rigenera idee" replaces cards, keeps picked card) `e7adf24`
- [x] Task: Phase Verification & Checkpoint (Refer to workflow.md) `d9b2946`

## Phase 3: Project creation + launch
- [x] Task: Draft → VideoProject spec `3973813`
    - [x] Write specs: `ProjectFactory.build(draft)` produces YAML that passes `VideoProjectContract` (characters, scene titles/descriptions/characters, trailer_title, end_text, background_music, models) and a `.state.yaml` with cast, models, budget, critics config
    - [x] Implement `Arneis::ProjectFactory`
- [x] Task: `POST /api/drafts/:id/create {generate, critics}` `0fd8d29`
    - [x] Write specs: creates `out/<ts>_<slug>/`, returns studio URL, spawns `arnectl apply`/critic loop only when requested (JobRunner mocked)
    - [x] Implement; critic loop entry point `arnectl critics <dir> --max-rounds N` wrapping `util/critics.py`
- [x] Task: Budget estimator `0e28e74`
    - [x] Write specs: `$ = scenes × max_rounds × Pricing::COST_PER_VEO_GEN (+ keyframes + music)`, exposed on the draft
    - [x] Implement
- [ ] Task: Phase Verification & Checkpoint (Refer to workflow.md)

## Phase 4: Wizard UI (`new.html`)
- [ ] Task: Entry points + page shell
    - [ ] "New project" button in Synoptic + Studio headers; `new.html?step=N&draft=ID`, Carlessian header/footer, stepper, EN/IT
- [ ] Task: Step 1 Idea (theme, tone chips, languages, scene count, pitch cards with Jean-Luc score, pick/edit/regenerate)
- [ ] Task: Step 2 Cast (family pinned first: Riccardo, Kate, Ale, Seby, Lucilla when present; others under "Altri"; lock badge for private, per-scene cast toggles, identity notes preview)
    - [ ] If the cast changes after a pitch card was picked, warn ("the beats mention people no longer in the cast") and offer to rewrite the beats for the new cast (seen in Phase 3 verification: a family card reused on a yukihiro-only draft still mentioned "Sebastian" in scene 2)
- [ ] Task: Step 3 Style & Models (model selects from `etc/models.yaml`, title/end card, music prompt/volume, transitions)
- [ ] Task: Step 4 Budget & Critics (rounds/scene default 10, live $ estimate, Jean-Luc / Mamma / graphics toggles + thresholds + editable personas)
- [ ] Task: Step 5 Review & Launch (summary, YAML preview, Create / Create & generate / Create, generate & critics)
- [ ] Task: F5 + audit
    - [ ] Playwright/CDP reload test on every step; `audit_webapp.mjs` passes on `new.html`
- [ ] Task: Phase Verification & Checkpoint (Refer to workflow.md)

## Phase 5: Autorating feedback loop, integration, docs, release
- [ ] Task: Autorate everything
    - [ ] Write specs (raters mocked): pitch text, pitch images, keyframes and clips (video+audio via `Arneis::AvRater`) each get a 0.0-10.0 score with issues + suggested feedback
    - [ ] Implement image/text rater adapter alongside the AV rater
- [ ] Task: Auto-drop & regenerate loop
    - [ ] Write specs: score < 5.0 -> drop + regenerate with issues as feedback, repeat until >= 6.0 or max rounds; keep best take; bands 8.0+ good / 6.0-7.9 worth watching / <= 5.5 discard
    - [ ] Implement in the generation pipeline (respecting the per-scene budget)
- [ ] Task: End-to-end dry run (mocked generators) from wizard to Studio, then one real run on a 2-scene project with Riccardo
- [ ] Task: Docs: `docs/USER MANUAL.md` "New project wizard" section, `SKILL.md` update, `CHANGELOG.md`, `VERSION` bump to 0.4.0 (doc-version spec in sync)
- [ ] Task: Phase Verification & Checkpoint (Refer to workflow.md)

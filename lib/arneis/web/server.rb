# frozen_string_literal: true

require "sinatra/base"
require "json"
require "tempfile"
require_relative "job_runner"
require_relative "project_store"
require_relative "draft_store"
require_relative "../pitch_generator"
require_relative "../critics"
require_relative "../pitch_imager"
require_relative "../budget"
require_relative "../project_factory"
require_relative "rating_routes"

module Arneis
  module Web
    # Server-Sent Events body for one client. Puma calls #each in its request thread.
    class SseBody
      HEARTBEAT_SEC = 10
      POLL_SEC = 0.5
      MAX_LIFETIME_SEC = 30 * 60 # EventSource reconnects transparently

      def initialize(project_id, state_file, store, runner)
        @project_id = project_id
        @state_file = state_file
        @store = store
        @runner = runner
        @queue = Queue.new
      end

      def each
        @runner.subscribe(@project_id, @queue)
        last_sig = nil
        emit_state = lambda do
          snap = @store.get_project(@project_id)
          return unless snap

          snap[:job] = @runner.status(@project_id)
          sig = Server.state_signature(snap)
          return if sig == last_sig

          last_sig = sig
          yield "event: state\ndata: #{JSON.generate(snap)}\n\n"
        end

        yield "retry: 3000\n\n"
        emit_state.call
        last_mtime = file_mtime
        last_beat = started = Time.now

        loop do
          until @queue.empty?
            ev = @queue.pop(true)
            yield "event: #{ev[:type]}\ndata: #{JSON.generate(ev)}\n\n"
            emit_state.call if %w[job_started job_finished].include?(ev[:type])
          end

          cur = file_mtime
          if cur != last_mtime
            last_mtime = cur
            emit_state.call
          end

          now = Time.now
          if now - last_beat >= HEARTBEAT_SEC
            yield ": ping\n\n" # write fails fast when the browser tab is gone
            last_beat = now
          end
          break if now - started > MAX_LIFETIME_SEC

          sleep POLL_SEC
        end
      rescue => e # IOError, EPIPE, ECONNRESET, Puma::ConnectionError: client went away
        warn "[SSE] #{@project_id} stream closed: #{e.class}" if ENV["ARNEIS_SSE_DEBUG"]
      ensure
        @runner.unsubscribe(@project_id, @queue)
      end

      def close
        @runner.unsubscribe(@project_id, @queue)
      end

      private

      def file_mtime
        File.exist?(@state_file) ? File.mtime(@state_file).to_f : 0.0
      end
    end

    # Arneis Studio — Lightweight Sinatra + Puma + SSE web frontend piggybacking on arnectl.
    class Server < Sinatra::Base
      set :public_folder, File.expand_path("public", __dir__)
      set :out_dir, File.expand_path("../../../out", __dir__)
      set :server, :puma
      # Each open SSE stream holds a Puma thread: with the default 0:5 pool a couple of tabs
      # starve every other request (13s /api/projects, stuck Regenerate POSTs).
      set :server_settings, {Threads: "0:64"}
      # Static assets (studio.js / studio.css) must never be served stale after an upgrade.
      set :static_cache_control, [:no_store]
      set :logging, false
      set :protection, except: :json_csrf
      set :host_authorization, permitted_hosts: %w[localhost 127.0.0.1 ::1 example.org .local]
      register RatingRoutes # AV autorater endpoints (lib/arneis/web/rating_routes.rb)

      class << self
        def store
          @stores ||= {}
          @stores[settings.out_dir] ||= ProjectStore.new(settings.out_dir)
        end

        # Injectable AI collaborators (specs swap in fakes; never call Gemini from unit tests).
        attr_writer :pitch_generator_factory, :critics_factory, :pitch_imager_factory

        # nil under RSpec unless injected: specs must never reach Vertex.
        def pitch_imager_factory
          return @pitch_imager_factory if @pitch_imager_factory
          return nil if ENV["RSPEC_RUNNING"] == "true"

          ->(model) { Arneis::PitchImager.new(model: model) }
        end

        def pitch_generator_factory
          @pitch_generator_factory || ->(model) { Arneis::PitchGenerator.new(model: model) }
        end

        def critics_factory
          @critics_factory || -> { Arneis::Critics.new }
        end

        def drafts
          @draft_stores ||= {}
          @draft_stores[settings.out_dir] ||= DraftStore.new(settings.out_dir)
        end

        def job_runner
          @job_runner ||= JobRunner.new
        end

        def reset_state!
          @stores = {}
          @draft_stores = {}
          @job_runner = nil
          @characters = nil
        end

        # Character catalog (public, or public + gprism private), cached for 60s (yaml + image globs + git are not free).
        def characters(include_private: false)
          @characters ||= {}
          now = Time.now
          cached = @characters[include_private]
          if cached.nil? || now - cached[:at] > 60
            cached = @characters[include_private] = {at: now, list: Arneis::Character.all(include_private: include_private)}
          end
          cached[:list]
        end

        LOOPBACK_HOSTS = %w[localhost 127.0.0.1 ::1 [::1]].freeze
        LOOPBACK_IPS = %w[127.0.0.1 ::1 ::ffff:127.0.0.1].freeze

        # Private (family) data is only ever exposed to a loopback client addressing a loopback host.
        def local_request?(request)
          LOOPBACK_HOSTS.include?(request.host.to_s.downcase) && LOOPBACK_IPS.include?(request.ip.to_s)
        end

        # Minimal Carlessian page for new.html?draft=<id> (read-only draft summary, all values HTML-escaped).
        def wizard_placeholder_html(draft, requested_id)
          h = ->(v) { Rack::Utils.escape_html(v.to_s) }
          body = if draft
            rows = {
              "Title" => draft["title"], "Theme" => draft["theme"], "Scenes" => draft["scenes"],
              "Languages" => Array(draft["languages"]).join(", "), "Tone" => Array(draft["tone"]).join(", "),
              "Cast" => Array(draft["cast"]).join(", "), "Ideas" => Array(draft["ideas"]).size,
              "Updated" => draft["updated_at"]
            }.map { |k, v| "<tr><th>#{h[k]}</th><td>#{h[v]}</td></tr>" }.join
            "<h1>#{h[draft["title"].to_s.strip.empty? ? "Untitled draft" : draft["title"]]}</h1>" \
              "<p class=\"table-footnote\">Draft <code>#{h[draft["id"]]}</code></p><table class=\"data-table\">#{rows}</table>"
          elsif requested_id
            "<h1>Draft not found</h1><p>No draft with id <code>#{h[requested_id]}</code>.</p>"
          else
            "<h1>New project</h1>"
          end
          <<~HTML
            <!DOCTYPE html>
            <html lang="en" data-theme="dark">
            <head>
              <meta charset="UTF-8">
              <meta name="viewport" content="width=device-width, initial-scale=1.0">
              <title>Arneis Studio — New project</title>
              <link rel="stylesheet" href="/studio.css?v=#{h[asset_version]}">
            </head>
            <body data-page="new">
              <header class="carlessian-header">
                <a class="brand-link" href="/synoptic.html"><span class="brand-title">Arneis Studio</span></a>
              </header>
              <main class="container">
                #{body}
                <p><em>New project wizard coming soon (Phase 4) / Procedura guidata in arrivo.</em></p>
                <p><a href="/synoptic.html">&larr; Back to Synoptic</a></p>
              </main>
              <footer class="carlessian-footer">
                <div class="footer-left"><strong>Arneis Studio</strong> <span>v#{h[Arneis::VERSION]}</span></div>
                <div class="footer-links"><a href="https://github.com/palladius/media-arneis" target="_blank" rel="noopener">GH Repo</a></div>
              </footer>
            </body>
            </html>
          HTML
        end

        # Stable signature of a project snapshot, excluding volatile fields (mtime, job log buffer).
        def state_signature(snap)
          return "null" unless snap

          stable = snap.except(:updated_at)
          stable[:job] = stable[:job].except(:logs) if stable[:job].is_a?(Hash)
          JSON.generate(stable)
        end

        # Cache-buster for /studio.js + /studio.css: app version + latest asset mtime.
        def asset_version
          pub = settings.public_folder
          mtime = %w[studio.js studio.css].map { |f|
            path = File.join(pub, f)
            File.exist?(path) ? File.mtime(path).to_i : 0
          }.max
          "#{Arneis::VERSION}-#{mtime}"
        end
      end

      helpers do
        def json_body
          request.body.rewind
          raw = request.body.read
          return {} if raw.nil? || raw.strip.empty?

          JSON.parse(raw)
        rescue JSON::ParserError
          halt 400, json_response({error: "Invalid JSON body"})
        end

        def json_response(obj)
          content_type :json
          JSON.generate(obj)
        end

        # Serves an HTML page with no-store + versioned /studio.js and /studio.css URLs (defeats stale browser caches).
        def html_page(name)
          v = self.class.asset_version
          html = File.read(File.join(settings.public_folder, name))
            .gsub(%r{(src|href)="/studio\.(js|css)(\?v=[^"]*)?"}) { "#{$1}=\"/studio.#{$2}?v=#{v}\"" }
          cache_control :no_store
          content_type :html
          html
        end
      end

      # --- HTML Pages (Permalink-first) ---

      get "/" do
        html_page("synoptic.html")
      end

      get "/synoptic.html" do
        html_page("synoptic.html")
      end

      get "/studio.html" do
        html_page("studio.html")
      end

      # Placeholder until the Phase 4 wizard ships: shows a draft read-only so Synoptic draft rows never 404.
      get "/new.html" do
        cache_control :no_store
        content_type :html
        draft = params[:draft] ? self.class.drafts.get(params[:draft].to_s) : nil
        self.class.wizard_placeholder_html(draft, params[:draft])
      end

      # --- Operational Health ---

      get "/api/health" do
        json_response({
          status: "ok",
          version: Arneis::VERSION,
          env: ENV["RACK_ENV"] || "development",
          out_dir: settings.out_dir,
          repo_url: "https://github.com/palladius/media-arneis"
        })
      end

      # --- Model Catalog (etc/models.yaml) ---

      get "/api/models" do
        json_response(Arneis::ModelCatalog.to_api.merge(warning: Arneis::ModelCatalog.staleness_warning))
      end

      post "/api/projects/:id/models" do
        res = self.class.store.set_project_models(params[:id], json_body)
        halt((res[:status] == "not_found") ? 404 : 400, json_response(res)) unless res[:success]

        json_response(res)
      end

      # --- Characters (data/characters/*/character.yaml) ---

      get "/api/characters" do
        include_private = %w[1 true yes].include?(params[:include_private].to_s.downcase) && self.class.local_request?(request)
        chars = self.class.characters(include_private: include_private).map do |c|
          {
            id: c.id,
            name: c.name || c.id,
            full_name: c.full_name,
            emoji: c.emoji,
            private: c.private?,
            visual_look: c.visual_look,
            identity_notes: c.identity_notes,
            thumb_url: c.consistency_images.empty? ? nil : "/characters/#{c.id}/thumb"
          }
        end
        json_response({characters: chars})
      end

      # Only ever serves the first file returned by Character#consistency_images (no user-supplied paths).
      # Private characters: loopback clients only, never cached by shared caches.
      get "/characters/:id/thumb" do
        local = self.class.local_request?(request)
        char = self.class.characters(include_private: local).find { |c| c.id == params[:id] }
        char ||= self.class.characters(include_private: true).find { |c| c.id == params[:id] && c.private? } unless local
        halt 404, json_response({error: "Character not found"}) unless char
        halt 403, json_response({error: "Private character photos are only served on localhost"}) if char.private? && !local

        img = char.consistency_images.find { |f| File.file?(f) }
        halt 404, json_response({error: "No consistency image"}) unless img

        if char.private?
          cache_control :private, :no_store
        else
          cache_control :public, max_age: 3600
        end
        send_file img
      end

      post "/api/projects/:id/characters" do
        body = json_body
        known = self.class.characters(include_private: self.class.local_request?(request)).map(&:id)
        res = self.class.store.set_project_characters(params[:id], body.is_a?(Hash) ? body["characters"] : nil, known)
        halt((res[:status] == "not_found") ? 404 : 400, json_response(res)) unless res[:success]

        json_response(res)
      end

      # --- Timeline Trim (in_sec / out_sec per scene) ---

      post "/api/projects/:id/assets/:asset_id/trim" do
        res = self.class.store.trim_asset(params[:id], params[:asset_id], json_body)
        halt((res[:status] == "not_found") ? 404 : 400, json_response(res)) unless res[:success]

        json_response(res)
      end

      # --- Projects API ---

      get "/api/projects" do
        projects = self.class.store.list_projects.map do |p|
          p.merge(running: self.class.job_runner.running?(p[:id]), href: "studio.html?project=#{p[:id]}")
        end
        projects += self.class.drafts.list.map { |d| d.merge(running: false, href: "new.html?draft=#{d[:id]}") }
        json_response({projects: projects, version: Arneis::VERSION})
      end

      get "/api/projects/:id" do
        project = self.class.store.get_project(params[:id])
        unless project
          if self.class.drafts.get(params[:id])
            halt 404, json_response({error: "This is a draft, not a project yet", draft: true, href: "new.html?draft=#{params[:id]}"})
          end
          halt 404, json_response({error: "Project not found"})
        end

        project[:job] = self.class.job_runner.status(params[:id])
        json_response(project)
      end

      # --- New Project Wizard drafts (out/.drafts/<id>.yaml) ---

      post "/api/drafts" do
        body = json_body
        halt 400, json_response({error: "Body must be a JSON object"}) unless body.is_a?(Hash)

        known = body.key?("cast") ? self.class.characters(include_private: self.class.local_request?(request)).map(&:id) : nil
        draft = self.class.drafts.create(body, known_cast: known)
        status 201
        json_response({success: true, draft: draft, estimate: Arneis::Budget.for_draft(draft)})
      rescue ArgumentError => e
        halt 400, json_response({success: false, status: "invalid", error: e.message})
      end

      get "/api/drafts/:id" do
        draft = self.class.drafts.get(params[:id])
        halt 404, json_response({error: "Draft not found"}) unless draft

        json_response({draft: draft, estimate: Arneis::Budget.for_draft(draft)})
      end

      patch "/api/drafts/:id" do
        body = json_body
        known = (body.is_a?(Hash) && body.key?("cast")) ? self.class.characters(include_private: self.class.local_request?(request)).map(&:id) : nil
        res = self.class.drafts.update(params[:id], body, known_cast: known)
        halt((res[:status] == "not_found") ? 404 : 400, json_response(res)) unless res[:success]

        json_response(res.merge(estimate: Arneis::Budget.for_draft(res[:draft])))
      end

      # Pitch cards ("Proponi idee" / "Rigenera idee"): Gemini pitches + Jean-Luc pre-scores, stored in draft["ideas"].
      # Regeneration replaces the cards but keeps draft["picked_idea"] (if any) as the first card.
      post "/api/drafts/:id/ideas" do
        draft = self.class.drafts.get(params[:id])
        halt 404, json_response({error: "Draft not found"}) unless draft
        theme = draft["theme"].to_s.strip
        halt 400, json_response({error: "Set a theme/occasion on the draft first"}) if theme.empty?

        body = json_body
        body = {} unless body.is_a?(Hash)
        catalog = self.class.characters(include_private: self.class.local_request?(request)).to_h { |c| [c.id, c] }
        cast = Array(draft["cast"]).filter_map do |cid|
          c = catalog[cid]
          c && {id: c.id, name: c.name || c.id, visual_look: c.visual_look}
        end
        old_ideas = Array(draft["ideas"]).select { |i| i.is_a?(Hash) }
        picked = draft["picked_idea"].is_a?(Hash) ? draft["picked_idea"] : nil

        generator = self.class.pitch_generator_factory.call(draft.dig("models", "text"))
        cards = generator.generate(
          theme: theme, tone: Array(draft["tone"]), languages: Array(draft["languages"]),
          scenes: (draft["scenes"] || 4).to_i, cast: cast, count: (body["count"] || 4).to_i,
          avoid_titles: (old_ideas.map { |i| i["title"] } + [picked&.dig("title")]).compact.uniq
        )

        # Nano Banana images run concurrently with Jean-Luc (both are slow); merged back by card id.
        imager_factory = (body["images"] == false) ? nil : self.class.pitch_imager_factory
        image_thread = if imager_factory
          refs = Array(draft["cast"]).filter_map { |cid| catalog[cid] }.flat_map { |c| c.consistency_images(limit: 2) }
          imager = imager_factory.call(draft.dig("models", "image"))
          asset_dir = self.class.drafts.asset_dir(params[:id])
          Thread.new do
            imager.illustrate(cards, dir: asset_dir, url_prefix: "/drafts/#{params[:id]}/pitch", reference_images: refs)
          rescue => e
            warn "[ideas] pitch images failed: #{e.class}: #{e.message}"
            nil
          end
        end
        cards = self.class.critics_factory.call.prescore(cards, theme: theme) unless draft.dig("critics", "plot", "enabled") == false
        if image_thread && (illustrated = image_thread.value)
          by_id = illustrated.to_h { |c| [c[:id], c] }
          cards = cards.map { |c| c.merge(by_id.fetch(c[:id], {}).slice(:image_url, :image_error).compact) }
        end

        ideas = JSON.parse(JSON.generate(cards))
        ideas = [picked] + ideas.reject { |i| i["id"] == picked["id"] } if picked
        res = self.class.drafts.update(params[:id], {"ideas" => ideas})
        halt 500, json_response(res) unless res[:success]

        json_response({success: true, ideas: ideas, draft: res[:draft]})
      rescue Arneis::PitchGenerator::Error => e
        halt 502, json_response({success: false, error: "Idea generation failed: #{e.message}"})
      end

      # Draft -> VideoProject: writes out/<ts>_<slug>/ and optionally starts generation and/or the critic loop.
      # {critics: true} runs `arnectl critics <dir> --max-rounds N [--generate]` (the loop drives generation itself);
      # {generate: true} alone runs `arnectl resume <dir>`.
      post "/api/drafts/:id/create" do
        draft = self.class.drafts.get(params[:id])
        halt 404, json_response({error: "Draft not found"}) unless draft
        if draft["status"] == "created"
          halt 409, json_response({error: "Draft already created", project_id: draft["project_id"],
                                   studio_url: "studio.html?project=#{draft["project_id"]}"})
        end

        body = json_body
        body = {} unless body.is_a?(Hash)
        res = Arneis::ProjectFactory.create!(draft, out_dir: settings.out_dir)
        self.class.drafts.mark_created(params[:id], res[:project_id])

        pid = res[:project_id]
        dir = res[:dir]
        job = if body["critics"] == true
          rounds = (draft.dig("budget", "max_rounds_per_scene") || Arneis::Budget::DEFAULT_ROUNDS).to_i
          args = ["critics", dir, "--max-rounds", rounds.to_s]
          args << "--generate" if body["generate"] == true
          self.class.job_runner.spawn_arnectl(pid, *args)
        elsif body["generate"] == true
          self.class.job_runner.spawn_arnectl(pid, "resume", dir)
        end

        status 201
        json_response({success: true, project_id: pid, studio_url: "studio.html?project=#{pid}", job: job})
      rescue Arneis::ProjectFactory::Invalid, Arneis::Schema::ValidationError => e
        halt 422, json_response({success: false, error: e.message, errors: e.respond_to?(:errors) ? e.errors : {}})
      end

      # Cached pitch-card images (out/.drafts/<id>/pitch_<n>.png). Drafts with a private cast: localhost only.
      get "/drafts/:id/pitch/:file" do
        file = params[:file].to_s
        dir = self.class.drafts.asset_dir(params[:id])
        halt 404, json_response({error: "Image not found"}) unless dir && Arneis::PitchImager::FILE_RE.match?(file)
        path = File.join(dir, file)
        halt 404, json_response({error: "Image not found"}) unless File.file?(path)

        draft = self.class.drafts.get(params[:id]) || {}
        private_ids = self.class.characters(include_private: true).select(&:private?).map(&:id)
        has_private = !(Array(draft["cast"]) & private_ids).empty?
        if has_private && !self.class.local_request?(request)
          halt 403, json_response({error: "Pitch images with private characters are only served on localhost"})
        end

        cache_control(*(has_private ? [:private, :no_store] : [:no_cache]))
        send_file path
      end

      # --- Live SSE Stream ---

      get "/api/projects/:id/events" do
        project_id = params[:id]
        proj_dir = self.class.store.safe_project_dir(project_id)
        halt 404, json_response({error: "Project not found"}) unless proj_dir

        content_type "text/event-stream"
        headers "Cache-Control" => "no-cache", "Connection" => "keep-alive", "X-Accel-Buffering" => "no"

        state_file = File.join(proj_dir, ".state.yaml")
        # Plain Rack streaming body: runs inside the Puma request thread (no extra Thread per client),
        # sends a heartbeat so dead clients are detected, and exits on the first write error.
        # The previous Sinatra `stream(:keep_open)` + Thread.new loop leaked thousands of threads
        # (7920 after 6 min), saturating the GVL and making 5 MB video downloads take 24 s.
        SseBody.new(project_id, state_file, self.class.store, self.class.job_runner)
      end

      # --- Secure Media Serving (with Rack Range / 206 support for video seeking) ---

      get "/media/:id/*" do
        rel_path = params["splat"].first
        full_path = self.class.store.safe_media_path(params[:id], rel_path)
        halt 404, json_response({error: "Media not found"}) unless full_path

        cache_control :no_cache
        send_file full_path
      end

      # --- Feedback & Immediate Regeneration ---

      post "/api/projects/:id/feedback" do
        body = json_body
        prompt = body["prompt"].to_s.strip
        target_id = body["target_id"]
        force = !!body["force"]
        auto_resume = body.key?("auto_resume") ? !!body["auto_resume"] : true

        res = self.class.store.record_feedback(params[:id], prompt: prompt, target_id: target_id, force: force)
        unless res[:success]
          status_code = if res[:status] == "locked"
            409
          elsif res[:status] == "needs_confirmation"
            200
          else
            400
          end
          halt status_code, json_response(res)
        end

        job_res = nil
        if auto_resume && ENV["RSPEC_RUNNING"] != "true"
          proj_dir = self.class.store.safe_project_dir(params[:id])
          job_res = self.class.job_runner.spawn_arnectl(params[:id], "resume", proj_dir)
        end

        json_response(res.merge(job: job_res))
      end

      # --- Asset State (Approve / Lock / Poster Keyframe t_n) ---

      post "/api/projects/:id/assets/:asset_id/state" do
        body = json_body
        res = self.class.store.update_asset_state(params[:id], params[:asset_id], body)
        halt 404, json_response(res) unless res[:success]

        json_response(res)
      end

      # --- Rigenera: re-run generation for one asset (no new feedback) ---

      post "/api/projects/:id/assets/:asset_id/regenerate" do
        res = self.class.store.regenerate_asset(params[:id], params[:asset_id])
        unless res[:success]
          status_code = (res[:status] == "locked") ? 409 : 404
          halt status_code, json_response(res)
        end

        job_res = nil
        if ENV["RSPEC_RUNNING"] != "true"
          proj_dir = self.class.store.safe_project_dir(params[:id])
          job_res = self.class.job_runner.spawn_arnectl(params[:id], "resume", proj_dir)
        end

        json_response({success: true, asset_id: res[:asset_id], trashed: res[:trashed], job: job_res})
      end

      # --- Restore Previous Take from .trash/ ---

      post "/api/projects/:id/assets/:asset_id/restore" do
        body = json_body
        res = self.class.store.restore_take(params[:id], params[:asset_id], body["take_id"])
        halt 400, json_response(res) unless res[:success]

        json_response(res)
      end

      # --- Drag & Drop Reorder ---

      post "/api/projects/:id/reorder" do
        body = json_body
        res = self.class.store.reorder_assets(params[:id], body["ordered_ids"])
        halt 400, json_response(res) unless res[:success]

        json_response(res)
      end

      # --- Deterministic $0 Remux ---

      post "/api/projects/:id/remux" do
        proj_dir = self.class.store.safe_project_dir(params[:id])
        halt 404, json_response({error: "Project not found"}) unless proj_dir

        if ENV["RSPEC_RUNNING"] == "true"
          json_response({started: true, command: "arnectl remux #{proj_dir}"})
        else
          res = self.class.job_runner.spawn_arnectl(params[:id], "remux", proj_dir)
          json_response(res)
        end
      end

      # --- Push-to-Talk Voice Transcription (Gemini 2.5 Flash IT/EN) ---

      post "/api/transcribe" do
        upload = params[:audio]
        halt 400, json_response({error: "Missing audio file upload"}) unless upload && upload[:tempfile]

        ext = File.extname(upload[:filename].to_s)
        ext = ".webm" if ext.empty?

        tmp = Tempfile.new(["arneis_voice_", ext])
        begin
          tmp.binmode
          tmp.write(upload[:tempfile].read)
          tmp.flush

          text = transcribe_audio_file(tmp.path, upload[:type] || "audio/webm")
          json_response({text: text})
        rescue => e
          halt 500, json_response({error: "Transcription failed: #{e.message}"})
        ensure
          tmp.close!
        end
      end

      private

      # HTML pages go through html_page (no-store + versioned asset URLs) instead of the raw static handler.
      def static!(options = {})
        return if request.path_info.end_with?(".html")

        super
      end

      def transcribe_audio_file(audio_path, mime_type)
        if Arneis::Config.dryrun?
          return "rifallo senza pipistrelli"
        end

        gemini = Arneis::Generator::Gemini.new
        prompt = <<~PROMPT
          Transcribe this short director voice comment verbatim.
          The speaker may mix Italian and English (e.g. "video 2 rifallo without bats").
          Output ONLY the clean transcribed text, with no quotes, timestamps, or preamble.
        PROMPT
        # Reuse Gemini multimodal inline_data with audio mime type
        resp = gemini.generate(prompt, audio: [audio_path])
        resp[:content].to_s.strip
      end
    end
  end
end

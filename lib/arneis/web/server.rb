# frozen_string_literal: true

require "sinatra/base"
require "json"
require "tempfile"
require_relative "job_runner"
require_relative "project_store"

module Arneis
  module Web
    # Arneis Studio — Lightweight Sinatra + Puma + SSE web frontend piggybacking on arnectl.
    class Server < Sinatra::Base
      set :public_folder, File.expand_path("public", __dir__)
      set :out_dir, File.expand_path("../../../out", __dir__)
      set :server, :puma
      set :logging, false
      set :protection, except: :json_csrf
      set :host_authorization, permitted_hosts: %w[localhost 127.0.0.1 ::1 example.org .local]

      class << self
        def store
          @stores ||= {}
          @stores[settings.out_dir] ||= ProjectStore.new(settings.out_dir)
        end

        def job_runner
          @job_runner ||= JobRunner.new
        end

        def reset_state!
          @stores = {}
          @job_runner = nil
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
      end

      # --- HTML Pages (Permalink-first) ---

      get "/" do
        send_file File.join(settings.public_folder, "synoptic.html")
      end

      get "/synoptic.html" do
        send_file File.join(settings.public_folder, "synoptic.html")
      end

      get "/studio.html" do
        send_file File.join(settings.public_folder, "studio.html")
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

      # --- Projects API ---

      get "/api/projects" do
        projects = self.class.store.list_projects.map do |p|
          p.merge(running: self.class.job_runner.running?(p[:id]))
        end
        json_response({projects: projects, version: Arneis::VERSION})
      end

      get "/api/projects/:id" do
        project = self.class.store.get_project(params[:id])
        halt 404, json_response({error: "Project not found"}) unless project

        project[:job] = self.class.job_runner.status(params[:id])
        json_response(project)
      end

      # --- Live SSE Stream ---

      get "/api/projects/:id/events" do
        project_id = params[:id]
        proj_dir = self.class.store.safe_project_dir(project_id)
        halt 404, json_response({error: "Project not found"}) unless proj_dir

        content_type "text/event-stream"
        headers "Cache-Control" => "no-cache", "Connection" => "keep-alive", "X-Accel-Buffering" => "no"

        state_file = File.join(proj_dir, ".state.yaml")
        queue = Queue.new
        runner = self.class.job_runner
        store = self.class.store
        runner.subscribe(project_id, queue)

        stream(:keep_open) do |out|
          out.callback { runner.unsubscribe(project_id, queue) }
          out.errback { runner.unsubscribe(project_id, queue) }

          # Initial snapshot
          initial = store.get_project(project_id)
          initial[:job] = runner.status(project_id) if initial
          out << "event: state\ndata: #{JSON.generate(initial)}\n\n"

          last_mtime = File.exist?(state_file) ? File.mtime(state_file).to_f : 0.0

          Thread.new do
            loop do
              break if out.closed?

              # Drain queued job log/events
              until queue.empty?
                ev = queue.pop(true)
                out << "event: #{ev[:type]}\ndata: #{JSON.generate(ev)}\n\n"
                if %w[job_started job_finished].include?(ev[:type])
                  snap = store.get_project(project_id)
                  snap[:job] = runner.status(project_id) if snap
                  out << "event: state\ndata: #{JSON.generate(snap)}\n\n"
                end
              end

              # Detect .state.yaml updates on disk
              if File.exist?(state_file)
                cur_mtime = File.mtime(state_file).to_f
                if cur_mtime != last_mtime
                  last_mtime = cur_mtime
                  snap = store.get_project(project_id)
                  snap[:job] = runner.status(project_id) if snap
                  out << "event: state\ndata: #{JSON.generate(snap)}\n\n"
                end
              end

              sleep 0.5
            end
          rescue IOError, Errno::EPIPE
            # Client disconnected
          ensure
            runner.unsubscribe(project_id, queue)
            out.close unless out.closed?
          end
        end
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

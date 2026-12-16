# frozen_string_literal: true

# Arneis Studio rating endpoints (multimodal AV autorater, util/av_rater.py via Arneis::AvRater).
# Registered in Server with `register RatingRoutes`. Also decorates ProjectStore so GET /api/projects/:id
# exposes `rating` per asset plus the project-level `rating` and `rating_job` (no edits to project_store.rb).
#
#   POST /api/projects/:id/assets/:asset_id/rate  -> rate one scene clip (background thread)
#   POST /api/projects/:id/rate                   -> rate all clips + montage + project total (background thread)
#
# Job status lives in .state.yaml `rating_job` = {status: running|done|failed, scope, started_at, finished_at, error}.

require "json"
require "time"
require_relative "../av_rater"
require_relative "project_store"

module Arneis
  module Web
    # Prepended into ProjectStore: adds rating data to the project snapshot.
    module RatingStoreDecorator
      def get_project(project_id)
        snap = super
        return snap unless snap

        dir = safe_project_dir(project_id)
        state = begin
          YAML.load_file(File.join(dir, ".state.yaml")) || {}
        rescue
          {}
        end
        snap[:rating] = state["rating"]
        snap[:rating_job] = state["rating_job"]
        snap
      end

      private

      def build_asset_entry(project_id, dir, asset_id, order_pos, media_type, label, item, rel_path)
        entry = super
        entry[:rating] = item.is_a?(Hash) ? item["rating"] : nil
        entry
      end
    end
    ProjectStore.prepend(RatingStoreDecorator) unless ProjectStore.ancestors.include?(RatingStoreDecorator)

    module RatingRoutes
      SCENE_ID = /\Ascene_(\d+)\z/

      class << self
        # Factory for the rater (specs inject a fake). Default: real util/av_rater.py.
        attr_writer :rater_factory
        # When true, rating runs inline (specs); otherwise in a background thread.
        attr_accessor :synchronous

        def rater
          (@rater_factory || -> { Arneis::AvRater.new }).call
        end

        def running
          @running ||= {}
        end

        def mutex
          @mutex ||= Mutex.new
        end

        # Starts a rating job for project dir (scope: "scene_N" or "project"). Returns {started:, ...}.
        def start(project_id, dir, scope, &work)
          key = "#{project_id}:#{scope}"
          acquired = mutex.synchronize { running[key] ? false : (running[key] = true) }
          return {started: false, running: true, scope: scope, message: "Rating already running for #{scope}"} unless acquired

          set_job(dir, "status" => "running", "scope" => scope, "started_at" => Time.now.iso8601, "finished_at" => nil, "error" => nil)
          job = lambda do
            result = work.call
            set_job(dir, "status" => "done", "finished_at" => Time.now.iso8601)
            result
          rescue => e
            set_job(dir, "status" => "failed", "finished_at" => Time.now.iso8601, "error" => e.message.to_s[0, 500])
            warn "[AV RATER] #{project_id} #{scope} failed: #{e.message}"
            nil
          ensure
            mutex.synchronize { running.delete(key) }
          end
          if synchronous
            {started: true, scope: scope, result: job.call}
          else
            Thread.new(&job)
            {started: true, scope: scope}
          end
        end

        def set_job(dir, fields)
          Arneis::AvRater.with_state(dir) do |state|
            state["rating_job"] = (state["rating_job"].is_a?(Hash) ? state["rating_job"] : {}).merge(fields).compact
          end
        end
      end

      def self.registered(app)
        app.post "/api/projects/:id/assets/:asset_id/rate" do
          dir = self.class.store.safe_project_dir(params[:id])
          halt 404, json_response({error: "Project not found"}) unless dir
          m = SCENE_ID.match(params[:asset_id].to_s)
          halt 400, json_response({error: "Only scene clips (scene_N) can be rated"}) unless m

          num = m[1].to_i
          video = File.join(dir, "video", "scene_#{num}", "video.mp4")
          halt 409, json_response({error: "Scene #{num} has no real video yet"}) unless File.exist?(video) && !File.exist?("#{video}.mock")

          res = RatingRoutes.start(params[:id], dir, "scene_#{num}") { RatingRoutes.rater.rate_scene!(dir, num) }
          status(res[:started] ? 202 : 409)
          json_response(res.merge(asset_id: "scene_#{num}"))
        end

        app.post "/api/projects/:id/rate" do
          dir = self.class.store.safe_project_dir(params[:id])
          halt 404, json_response({error: "Project not found"}) unless dir

          res = RatingRoutes.start(params[:id], dir, "project") { RatingRoutes.rater.rate_project!(dir) }
          status(res[:started] ? 202 : 409)
          json_response(res)
        end
      end
    end
  end
end

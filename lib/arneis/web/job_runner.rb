# frozen_string_literal: true

require "open3"
require "time"

module Arneis
  module Web
    # Thread-safe background runner for arnectl CLI subcommands spawned from Arneis Studio.
    class JobRunner
      MAX_LOG_LINES = 200

      def initialize(bin_path: File.expand_path("../../../bin/arnectl", __dir__))
        @bin_path = bin_path
        @mutex = Mutex.new
        @jobs = {}
        @subscribers = Hash.new { |h, k| h[k] = [] }
      end

      def running?(project_id)
        @mutex.synchronize { @jobs.dig(project_id, :running) == true }
      end

      def status(project_id)
        @mutex.synchronize do
          job = @jobs[project_id]
          if job
            {
              running: job[:running],
              command: job[:command],
              started_at: job[:started_at],
              finished_at: job[:finished_at],
              exit_code: job[:exit_code],
              logs: job[:logs].dup
            }
          else
            {running: false, command: nil, started_at: nil, finished_at: nil, exit_code: nil, logs: []}
          end
        end
      end

      def subscribe(project_id, queue)
        @mutex.synchronize { @subscribers[project_id] << queue }
      end

      def unsubscribe(project_id, queue)
        @mutex.synchronize { @subscribers[project_id].delete(queue) }
      end

      def spawn_arnectl(project_id, *args)
        @mutex.synchronize do
          if @jobs.dig(project_id, :running)
            # Don't drop the request (e.g. Regenerate while another scene renders): re-run once the current job ends
            @jobs[project_id][:queued_args] = args
            return {started: false, queued: true, message: "Queued: will run after the current job for #{project_id} finishes"}
          end

          @jobs[project_id] = {
            running: true,
            command: "arnectl #{args.join(" ")}",
            started_at: Time.now.iso8601,
            finished_at: nil,
            exit_code: nil,
            logs: []
          }
        end

        notify(project_id, {type: "job_started", command: "arnectl #{args.join(" ")}"})

        Thread.new do
          cmd = ["bundle", "exec", "ruby", @bin_path, *args]
          exit_code = 1
          begin
            Open3.popen2e(*cmd) do |stdin, stdout_err, wait_thr|
              stdin.close
              stdout_err.each_line do |line|
                clean = line.gsub(/\e\[[0-9;]*m/, "").chomp
                append_log(project_id, clean)
              end
              exit_code = wait_thr.value.exitstatus
            end
          rescue => e
            append_log(project_id, "❌ Runner error: #{e.message}")
          ensure
            queued = nil
            @mutex.synchronize do
              job = @jobs[project_id]
              if job
                job[:running] = false
                job[:finished_at] = Time.now.iso8601
                job[:exit_code] = exit_code
                queued = job.delete(:queued_args)
              end
            end
            notify(project_id, {type: "job_finished", exit_code: exit_code})
            spawn_arnectl(project_id, *queued) if queued
          end
        end

        {started: true, command: "arnectl #{args.join(" ")}"}
      end

      private

      def append_log(project_id, line)
        @mutex.synchronize do
          job = @jobs[project_id]
          return unless job

          job[:logs] << line
          job[:logs].shift if job[:logs].size > MAX_LOG_LINES
        end
        notify(project_id, {type: "log", line: line})
      end

      def notify(project_id, payload)
        queues = @mutex.synchronize { @subscribers[project_id].dup }
        queues.each do |q|
          q << payload
        rescue
          # Ignore closed queues
        end
      end
    end
  end
end

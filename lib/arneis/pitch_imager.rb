# frozen_string_literal: true

# Arneis::PitchImager - one attention-grabbing Nano Banana image per wizard pitch card (mood poster or 4-beat
# storyboard schema), generated in parallel and cached as <dir>/pitch_<n>.png (n never reused, files never overwritten).

require "fileutils"
require_relative "model_catalog"

module Arneis
  class PitchImager
    DEFAULT_MODEL = ModelCatalog.default_id("image", "gemini-nano-banana-2.1")
    MAX_REFS = 6
    FILE_RE = /\Apitch_(\d{1,4})\.(png|jpe?g|webp)\z/

    def initialize(imagen: nil, model: nil, max_parallel: 4)
      @imagen = imagen
      @model = model || DEFAULT_MODEL
      @max_parallel = [max_parallel.to_i, 1].max
      @mutex = Mutex.new
    end

    # Returns cards with :image_url (or :image_error). Cards whose image_url file already exists are left untouched.
    def illustrate(cards, dir:, url_prefix:, reference_images: [])
      FileUtils.mkdir_p(dir)
      refs = Array(reference_images).first(MAX_REFS)
      results = cards.map { |c| c.transform_keys(&:to_sym) }
      todo = results.each_index.reject { |i| cached?(results[i], dir) }
      queue = Queue.new
      todo.each { |i| queue << [i, reserve_path(dir)] }
      Array.new([@max_parallel, todo.size].min) do
        Thread.new do
          loop do
            idx, path = begin
              queue.pop(true)
            rescue ThreadError
              break
            end
            results[idx] = results[idx].merge(render(results[idx], idx, path, url_prefix, refs))
          end
        end
      end.each(&:join)
      results
    end

    def prompt_for(card, index)
      beats = Array(card[:beats]).map { |b| b.transform_keys(&:to_sym) }
      if index.even?
        "Attention-grabbing cinematic movie mood poster for a short family video trailer titled \"#{card[:title]}\". " \
          "Premise: #{card[:logline]} Tone: #{card[:tone]}. Key visual: #{beats.first&.dig(:description)}. " \
          "Bold composition, dramatic lighting, rich color, the title as the only text. " \
          "No logos, no brands, no famous characters or celebrities."
      else
        panels = beats.first(4).each_with_index.map { |b, i| "Panel #{i + 1}: #{b[:description]}" }.join(" ")
        "Clean #{[beats.size, 4].min}-panel storyboard schema (comic-style grid, numbered panels, sketchy but readable) " \
          "for the short trailer \"#{card[:title]}\" (#{card[:tone]}). #{panels} " \
          "Consistent characters across panels, no logos, no brands, no famous characters."
      end
    end

    private

    def imagen
      @imagen ||= begin
        require_relative "../arneis" unless defined?(Arneis::Generator::Imagen)
        Arneis::Generator::Imagen.new
      end
    end

    def cached?(card, dir)
      url = card[:image_url].to_s
      name = File.basename(url)
      !url.empty? && FILE_RE.match?(name) && File.file?(File.join(dir, name))
    end

    # Next free pitch_<n>.png: n strictly above any existing file, so regenerated cards never clobber kept ones.
    def reserve_path(dir)
      @mutex.synchronize do
        @next_n ||= {}
        taken = Dir.children(dir).filter_map { |f| f[/\Apitch_(\d+)\./, 1]&.to_i }.max || 0
        n = [@next_n[dir].to_i, taken + 1].max
        @next_n[dir] = n + 1
        File.join(dir, "pitch_#{n}.png")
      end
    end

    def render(card, index, path, url_prefix, refs)
      imagen.generate(prompt_for(card, index), path, aspect_ratio: "16:9", reference_images: refs.empty? ? nil : refs,
        model: @model, vertex: true, asset_id: "pitch_#{File.basename(path, ".png")}")
      return {image_url: "#{url_prefix}/#{File.basename(path)}", image_error: nil} if File.file?(path)

      {image_url: nil, image_error: "Nano Banana produced no image"}
    rescue => e
      {image_url: nil, image_error: e.message[0, 300]}
    end
  end
end

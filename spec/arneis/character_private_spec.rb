require "spec_helper"
require "tmpdir"
require "fileutils"
require "open3"
require "arneis/character"

# Private (gprism / .git-privatize) character discovery. Never touches the real private dir:
# spec_helper points ARNEIS_PRIVATE_CHARACTERS_DIR at an empty tmpdir, and these examples use tmp repos.
RSpec.describe Arneis::Character, "private characters" do
  let(:tmp) { Dir.mktmpdir("arneis_private_chars") }

  after { FileUtils.rm_rf(tmp) }

  def write_char(base, id, name: id.capitalize, photo: true)
    dir = File.join(base, id)
    FileUtils.mkdir_p(File.join(dir, "piccine"))
    File.write(File.join(dir, "character.yaml"), {"name" => name, "consistency_images" => "."}.to_yaml)
    File.write(File.join(dir, "photo.jpg"), "JPEG") if photo
    File.write(File.join(dir, "piccine", "small.jpg"), "JPEG")
    dir
  end

  def git!(*args, chdir:)
    out, status = Open3.capture2e("git", *args, chdir: chdir)
    raise "git #{args.join(" ")} failed: #{out}" unless status.success?

    out
  end

  def with_env(key, value)
    old = ENV[key]
    value.nil? ? ENV.delete(key) : ENV[key] = value
    yield
  ensure
    old.nil? ? ENV.delete(key) : ENV[key] = old
  end

  describe ".all(include_private: true)" do
    it "finds characters in ARNEIS_PRIVATE_CHARACTERS_DIR and marks them private" do
      write_char(tmp, "alice")
      with_env(described_class::PRIVATE_DIR_ENV, tmp) do
        chars = described_class.all(include_private: true)
        alice = chars.find { |c| c.id == "alice" }
        expect(alice).not_to be_nil
        expect(alice).to be_private
        expect(chars.find { |c| c.id == "yukihiro" }).not_to be_private
      end
    end

    it "does not include private characters by default" do
      write_char(tmp, "alice")
      with_env(described_class::PRIVATE_DIR_ENV, tmp) do
        expect(described_class.all.map(&:id)).not_to include("alice")
      end
    end

    it "only uses top-level images as consistency photos (ignores subfolders like piccine/)" do
      write_char(tmp, "alice")
      with_env(described_class::PRIVATE_DIR_ENV, tmp) do
        alice = described_class.find("alice", include_private: true)
        expect(alice.consistency_images.map { |f| File.basename(f) }).to eq(["photo.jpg"])
      end
    end

    it "lets an explicitly configured private dir win over a colliding public id" do
      write_char(tmp, "yukihiro", name: "Secret Yuki")
      with_env(described_class::PRIVATE_DIR_ENV, tmp) do
        yuki = described_class.all(include_private: true).find { |c| c.id == "yukihiro" }
        expect(yuki.name).to eq("Secret Yuki")
        expect(yuki).to be_private
      end
    end

    it "keeps the public character on collision with an auto-discovered private dir (and warns)" do
      write_char(tmp, "yukihiro", name: "Secret Yuki")
      with_env(described_class::PRIVATE_DIR_ENV, nil) do
        allow(described_class).to receive(:private_dirs).and_return([tmp])
        allow(described_class).to receive(:untracked_public_ids).and_return([])
        expect {
          yuki = described_class.all(include_private: true).find { |c| c.id == "yukihiro" }
          expect(yuki.name).not_to eq("Secret Yuki")
          expect(yuki).not_to be_private
        }.to output(/yukihiro/).to_stderr
      end
    end

    it "never copies private files into the repo" do
      write_char(tmp, "alice")
      repo_chars = described_class::CHARACTERS_DIR
      with_env(described_class::PRIVATE_DIR_ENV, tmp) do
        described_class.all(include_private: true)
      end
      expect(Dir.exist?(File.join(repo_chars, "alice"))).to be false
    end
  end

  describe ".private_dirs / .main_checkout_dir" do
    let(:main) { File.join(tmp, "main") }
    let(:worktree) { File.join(tmp, "main", "worktree", "feature") }

    before do
      FileUtils.mkdir_p(File.join(main, "data", "characters"))
      git!("init", "-q", "-b", "main", chdir: main)
      git!("config", "user.email", "t@example.org", chdir: main)
      git!("config", "user.name", "T", chdir: main)
      write_char(File.join(main, "data", "characters"), "pubby")
      File.write(File.join(main, ".gitignore"), ".git-privatize\n/worktree/\n/data/characters/kiddo/\n")
      git!("add", ".", chdir: main)
      git!("commit", "-q", "-m", "init", chdir: main)
      write_char(File.join(main, ".git-privatize", "data", "characters"), "secretkid")
      write_char(File.join(main, "data", "characters"), "kiddo") # gitignored = private
      git!("worktree", "add", "-q", worktree, "-b", "feature", chdir: main)
    end

    it "resolves the main checkout from a worktree via git rev-parse --git-common-dir" do
      expect(File.realpath(described_class.main_checkout_dir(from: worktree))).to eq(File.realpath(main))
      expect(File.realpath(described_class.main_checkout_dir(from: main))).to eq(File.realpath(main))
    end

    it "returns nil outside a git repo" do
      outside = Dir.mktmpdir("arneis_nogit")
      expect(described_class.main_checkout_dir(from: outside)).to be_nil
    ensure
      FileUtils.rm_rf(outside)
    end

    it "discovers .git-privatize and main data/characters from a worktree when no override is set" do
      with_env(described_class::PRIVATE_DIR_ENV, nil) do
        dirs = described_class.private_dirs(from: worktree).map { |d| File.realpath(d) }
        expect(dirs).to include(File.realpath(File.join(main, ".git-privatize", "data", "characters")))
        expect(dirs).to include(File.realpath(File.join(main, "data", "characters")))
      end
    end

    it "honours ARNEIS_PRIVATE_CHARACTERS_DIR over auto-discovery" do
      with_env(described_class::PRIVATE_DIR_ENV, tmp) do
        expect(described_class.private_dirs(from: worktree)).to eq([File.expand_path(tmp)])
      end
    end

    it "loads only untracked (private) characters from the main data/characters" do
      with_env(described_class::PRIVATE_DIR_ENV, nil) do
        ids = described_class.private_characters(from: worktree).map(&:id)
        expect(ids).to include("secretkid", "kiddo")
        expect(ids).not_to include("pubby")
      end
    end
  end
end

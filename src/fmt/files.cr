# src/fmt/files.cr

require "./ignore"

# :nodoc:
#
# Collects the files to format from the files and folders that the user names.
class Fmt::Files
  # :nodoc:
  record Found, path : String, named : Bool

  # :nodoc:
  record Problem, path : String, message : String

  # A folder with its real path, the path to show and the path relative to the
  # current folder.
  private record Folder, real : String, shown : String, relative : String do
    def child(name : String) : Folder
      Folder.new(File.join(real, name), join(shown, name), join(relative, name))
    end

    private def join(folder : String, name : String) : String
      folder.empty? ? name : File.join(folder, name)
    end
  end

  private REPOSITORIES = {".git", ".hg", ".svn", ".jj"}

  # Rules that every ignore file can undo.
  private DEFAULTS = "node_modules/"

  getter found = [] of Found
  getter problems = [] of Problem

  # Leaves out what *excluded* matches, patterns in `.gitignore` syntax relative
  # to the current folder. Files in folders count only if the block accepts
  # their path.
  def initialize(excluded : Array(String), &@known : String -> Bool)
    @current = Dir.current
    @excluded = Ignore.parse(excluded.join('\n', &.lchop("./")))
    @seen = Set(String).new
  end

  # Adds the file *path*, or the files in the folder *path* and the folders
  # below it that no ignore file hides.
  def add(path : String) : Nil
    relative = Path[File.expand_path(path)].relative_to(@current).to_s
    relative = "" if relative == "."
    folder = File.directory?(path)
    return if excluded?(relative, folder)
    return keep(path, relative, named: true) unless folder

    shown = path.lchop("./")
    shown = "" if shown == "."
    guard(path) do
      real = File.realpath(path)
      walk(Folder.new(real, shown, relative), rules_for(real))
    end
  end

  private def keep(path : String, relative : String, named : Bool) : Nil
    @found << Found.new(path, named) if @seen.add?(relative)
  end

  private def guard(path : String, &) : Nil
    yield
  rescue problem : IO::Error
    @problems << Problem.new(path, problem.message.to_s)
  end

  private def walk(folder : Folder, rules : Array(Ignore)) : Nil
    names = Dir.children(folder.real).sort!
    shard = names.includes?("shard.yml")
    names.each do |name|
      child = folder.child(name)
      info = File.info?(child.real, follow_symlinks: false) || next
      if info.directory?
        next if REPOSITORIES.includes?(name) || (shard && name == "lib")
        next if ignored?(child, true, rules)
        guard(child.shown) { walk(child, enter(child.real, rules)) }
      elsif info.file?
        next if ignored?(child, false, rules) || !@known.call(child.real)
        keep(child.shown, child.relative, named: false)
      end
    end
  end

  private def ignored?(child : Folder, folder : Bool, rules : Array(Ignore)) : Bool
    excluded = @excluded.ignored?(child.relative, folder)
    excluded.nil? ? hidden?(child.real, folder, rules) : excluded
  end

  # Later rules win over earlier ones.
  private def hidden?(path : String, folder : Bool, rules : Array(Ignore)) : Bool
    rules.reverse_each do |ignore|
      ignored = ignore.ignored?(path, folder)
      return ignored unless ignored.nil?
    end
    false
  end

  private def excluded?(relative : String, folder : Bool) : Bool
    names = relative.split('/', remove_empty: true)
    (1..names.size).any? do |count|
      @excluded.ignored?(names.first(count).join('/'), folder || count < names.size)
    end
  end

  # Returns the rules in a folder that the user named. Naming it overrides the
  # rules that hide it.
  private def rules_for(folder : String) : Array(Ignore)
    folders = [folder]
    until repository?(folders.last) || folders.last == "/"
      folders << File.dirname(folders.last)
    end
    if repository?(folders.last)
      root = folders.pop
    else
      root = folder
      folders.clear
    end

    folders.reverse!
    rules = add_file(repository(root), root)
    hidden = false
    folders.each do |path|
      hidden ||= hidden?(path, true, rules)
      rules = add_file(rules, path)
    end
    # The rules at the root of a repository pick its files. They hide no folder.
    return rules if folders.empty? && repository?(root)
    rules.map(&.reveal(folder, folders, hidden))
  end

  private def enter(folder : String, rules : Array(Ignore)) : Array(Ignore)
    rules = repository(folder) if repository?(folder)
    add_file(rules, folder)
  end

  private def add_file(rules : Array(Ignore), folder : String) : Array(Ignore)
    file = File.join(folder, ".gitignore")
    File.file?(file) ? rules + [Ignore.parse(File.read(file), folder)] : rules
  end

  private def repository?(folder : String) : Bool
    File.exists?(File.join(folder, ".git"))
  end

  # Returns the rules for all of the repository at *root*, lowest priority first.
  private def repository(root : String) : Array(Ignore)
    files = {user_file(root), exclude_file(root)}
    texts = files.compact_map { |file| File.read(file) if file && File.file?(file) }
    [DEFAULTS, *texts].map { |text| Ignore.parse(text, root) }
  end

  # Returns the ignore file that the user has for all repositories.
  private def user_file(root : String) : String?
    if git = Process.find_executable("git")
      output = IO::Memory.new
      arguments = {"config", "--type=path", "--get", "core.excludesFile"}
      status = Process.run(git, arguments, chdir: root, output: output)
      return File.expand_path(output.to_s.chomp, root) if status.success?
    end
    config = ENV["XDG_CONFIG_HOME"]?.presence || ENV["HOME"]?.try { |home| File.join(home, ".config") }
    config.try { |folder| File.join(folder, "git", "ignore") }
  end

  # Returns the ignore file inside `.git`, which is a file in worktrees and
  # submodules.
  private def exclude_file(root : String) : String?
    git = File.join(root, ".git")
    if File.file?(git)
      link = File.read(git).lchop?("gitdir:") || return
      git = File.expand_path(link.strip, root)
      common = File.join(git, "commondir")
      git = File.expand_path(File.read(common).strip, git) if File.file?(common)
    end
    File.join(git, "info", "exclude")
  end
end

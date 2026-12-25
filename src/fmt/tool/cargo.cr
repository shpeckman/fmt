# src/fmt/tool/cargo.cr

require "json"

struct Fmt::Tool
  # :nodoc:
  #
  # Finds the Rust edition of a file, because `rustfmt` does not read it from `Cargo.toml`.
  module Cargo
    private MANIFEST = "Cargo.toml"

    # The part of the output of `cargo metadata` that is needed.
    private record Metadata, packages : Array(Package) do
      include ::JSON::Serializable
    end

    private record Package, manifest_path : String, edition : String do
      include ::JSON::Serializable
    end

    # Editions by manifest, because the files of a package are often formatted together.
    @@editions = Hash(String, String?).new

    # Returns the edition of the package that the file at the absolute *path* is in, or `nil` outside of a package.
    def self.edition(path : String) : String?
      manifest = Tool.above(path, MANIFEST) || return
      @@editions.fetch(manifest) { @@editions[manifest] = read(manifest) }
    end

    # Cargo resolves editions that are inherited from a workspace.
    private def self.read(manifest : String) : String?
      arguments = ["metadata", "--no-deps", "--offline", "--quiet", "--format-version", "1"]
      metadata = Metadata.from_json(Tool.run("cargo", arguments, File.dirname(manifest)))
      metadata.packages.find { |package| File.same?(package.manifest_path, manifest) }.try &.edition
    end
  end
end

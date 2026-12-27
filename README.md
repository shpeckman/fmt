# fmt

Formats Markdown, reStructuredText, AsciiDoc and man page files in place: tables, headings, lists, blank lines and
whitespace. The files render the same as before. Crystal files are formatted as `crystal tool format` does, and JSON files
get uniform whitespace. Rust, C, C++, fish, Python, Zig, Go, shell, JavaScript and TypeScript files are passed to the
formatter of their language, if it is installed.

## Install

On x86_64 Linux, this installs the latest release to `~/.local/bin/fmt`:

```sh
curl -fsSL https://github.com/shpeckman/fmt/releases/latest/download/install.sh | sh
```

To update, run it with `--force`, which replaces the installed version:

```sh
curl -fsSL https://github.com/shpeckman/fmt/releases/latest/download/install.sh | sh -s -- --force
```

To install elsewhere, add `--prefix /opt/fmt` after `sh -s --`, also when you update. The program needs glibc, PCRE2, the Boehm GC and `libgcc_s`; the script checks for them before it installs anything.

The installed `fmt` hides the `fmt` of GNU coreutils where its directory comes first in `PATH`.

### From source

Needs Crystal and shards.

```sh
make                         # builds bin/fmt
make install                 # installs ~/.local/bin/fmt
make install PREFIX=/opt/fmt # installs /opt/fmt/bin/fmt
make uninstall               # same PREFIX
```

`packager build` writes the release archives to `dist/`, made with [Packager](https://github.com/shpeckman/Packager).

## Usage

```sh
fmt                          # format all files in this folder and the folders below it
fmt README.md docs/usage.md  # format files in place, print the changed ones
fmt --check README.md        # change nothing, exit 1 if the file needs formatting
fmt --exclude 'spec/data'    # leave out what matches
fmt < draft.md               # format standard input to standard output
fmt --type rst < draft.rst   # the same for reStructuredText
```

| Option                            | Meaning                                                              |
|-----------------------------------|----------------------------------------------------------------------|
| `-c`, `--check`                   | List the files that need formatting instead of writing them          |
| `-e PATTERN`, `--exclude PATTERN` | Leave out the files and folders that match; can be repeated          |
| `-t TYPE`, `--type TYPE`          | Format as this file type, such as `rst`, instead of by the extension |
| `--version`                       | Print `fmt <version>`                                                |
| `-h`, `--help`                    | Help                                                                 |

| Status | Meaning                                       |
|--------|-----------------------------------------------|
| 0      | done; with `--check`, everything is formatted |
| 1      | with `--check`, something needs formatting    |
| 2      | a wrong flag, or a file that failed           |

Without a file or folder, `fmt` formats the current folder, as `fmt .` does. If a file or pipe is connected to standard input, or
with `--type`, it formats standard input instead. In scripts and CI, where standard input may be an empty pipe, write `fmt .`.
`fmt -` always reads standard input.

### Folders

In a folder, `fmt` formats every file with a known extension, also in the folders below it. It leaves out:

- what git ignores: `.gitignore` files, `.git/info/exclude` and your global ignore file, even for files that git tracks
- `node_modules`, `.git` and the folders of other version control systems, and `lib` next to a `shard.yml`
- symbolic links
- what `--exclude` matches. The patterns are written as in `.gitignore` and are relative to the current folder, so quote them: `-e '*.json' -e /docs/old`

What you name yourself is formatted even if `.gitignore` hides it: `fmt dist/notes.md`, or `fmt dist` for the whole folder. Other rules
still apply inside that folder. `--exclude` also leaves out what you name.

`fmt --check .` shows what would change. JSON files with comments, such as many a `tsconfig.json`, are reported as errors; leave them out with
`--exclude`. A program that is not installed is reported once, with the number of files that need it.

### Progress

In a terminal, a run that takes longer than half a second shows the current file on standard error, such as `[12/340] src/app.ts`. The
line disappears at the end. Rex, Ghostty, WezTerm, iTerm2, Windows Terminal and ConEmu also show the progress in their own progress bar.

### File types

Files must end in `.md`, `.markdown`, `.rst`, `.rest`, `.adoc`, `.asciidoc`, `.man`, `.mdoc`, `.cr`, `.json`, a manual section such as
`.1` or `.3p`, or an extension listed under [Other languages](#other-languages), unless `--type` is given. Standard input is Markdown by default.

## Markdown

Code, HTML blocks and front matter are kept as they are.

### Whitespace

- Spaces and tabs at line ends are removed. A hard break is written with two spaces.
- A file ends with one newline.

### Blank lines

- Several blank lines become one.
- Headings, lists and code blocks get a blank line before and after them. None is added in list items, where it
  would add space between the items, next to HTML, or in `$$` formulas.

### Lists

- Bullets are `-`. A list right after another one gets `*`, as they would become one list otherwise.
- Numbered items count up from the first number, and their content moves along if the number gets longer or shorter.
- A list is kept as it is where a change would affect how the file renders.

### Tables

```markdown
| Name | Size |
| --- | ---: |
| a | 1 |
| longer | 200 |
```

becomes

```markdown
| Name   | Size |
|--------|-----:|
| a      |    1 |
| longer |  200 |
```

- Tables are recognized as on GitHub, also in lists and block quotes.
- Wide characters, such as CJK and emoji, count as two columns.
- Rows with too few cells are filled up. Rows with more cells than the header, or without a `|`, are kept as they are.

## reStructuredText

- The lines of a heading get the length of its title, and at least three characters, or four with a line above the title.
- Headings get a blank line before and after them. Between other blocks, several blank lines become one.
- Spaces and tabs at line ends are removed. A file ends with one newline.
- The inside of lists, quotes and directives keeps its layout, as do tables and bullets.
- A heading right below a block that may continue into it is kept as it is.

## AsciiDoc

- Section titles get a blank line before and after them. Between other blocks, several blank lines become one.
- Spaces and tabs at line ends are removed. A file ends with one newline.
- The document header, underlined titles, tables and the inside of lists and delimited blocks keep their layout.
- Where AsciiDoc readers may disagree on where a block ends, such as after a term without a definition, the rest of the
  file keeps its blank lines and titles as they are.

## Man pages

- Pages written with the man(7) or mdoc(7) macros are formatted. Other roff files are kept as they are.
- Spaces at line ends are removed, except where they are output. A file ends with one newline.
- Blank lines right below a heading or a paragraph macro are removed. All others are kept, as they show in the page.
- A paragraph macro without effect, next to a heading or another paragraph macro, is removed.
- Macro definitions, tables, equations and everything below a request that changes the syntax are kept as they are.
- Compressed pages, such as `cat.1.gz`, are not read.

## Crystal

- The formatter of the Crystal compiler is built in, so `crystal` need not be installed.
- It knows the syntax of the Crystal version that built `fmt`.
- A file with a syntax error is reported and left as it is.

## JSON

```json
{"name":"fmt",
"size":[1,2],"empty":{ }}
```

becomes

```json
{
  "name": "fmt",
  "size": [1, 2],
  "empty": {}
}
```

- Only whitespace changes. Numbers, escapes, the order of keys and duplicate keys are kept as they are.
- An object or array written on one line stays on one line if it fits in 120 columns. All others get a line for each member.
- One blank line between members is kept, several become one.
- Comments and trailing commas are syntax errors. A file with a syntax error is reported and left as it is.

## Other languages

These need the program of the language to be installed. Without it, the file is reported and left as it is.

| Language               | Extensions                              | Program        |
|------------------------|-----------------------------------------|----------------|
| Rust                   | `.rs`                                   | `rustfmt`      |
| C, C++                 | `.c .h .cc .cpp .cxx .hh .hpp .hxx`     | `clang-format` |
| fish                   | `.fish`                                 | `fish_indent`  |
| Python                 | `.py .pyi`                              | `ruff`         |
| Zig                    | `.zig .zon`                             | `zig`          |
| Go                     | `.go`                                   | `gofmt`        |
| Shell                  | `.sh .bash .zsh .ksh .bats`             | `shfmt`        |
| JavaScript, TypeScript | `.js .jsx .mjs .cjs .ts .tsx .mts .cts` | `prettier`     |

- The settings of the program apply, such as a `.clang-format` or `rustfmt.toml` in a folder above the file. For standard
  input, those of the current folder apply.
- Rust files are formatted in the edition of their package, which `cargo` reads from `Cargo.toml`.
- A toolchain that a `rust-toolchain.toml` asks for must be installed. `fmt` never makes `rustup` install or update one.
- Without a `.clang-format`, `clang-format` uses the LLVM style.
- Shell scripts are indented with tabs unless an `.editorconfig` says otherwise. A script without an extension needs
  `--type sh`.
- A `prettier` in the `node_modules` of the project is preferred to the one in `PATH`. It runs in the nearest folder above
  the file with a `.prettierignore`, or else a `package.json`, so files that the project ignores are left as they are.

## Library

```crystal
require "fmt"

Fmt::Markdown.format("| a | b |\n|-|-|\n| long | c |\n")
Fmt::RestructuredText.format("Title\n========\nText\n")
Fmt::AsciiDoc.format("== Title\nText\n")
Fmt::Man.format(".TH CAT 1\n.SH NAME\n\ncat\n")
Fmt::Crystal.format("a  =  1\n")
Fmt::JSON.format(%({"a":1}))
Fmt::Tool.for(".rs").try &.format("fn  main(){}\n", "src/main.rs")
```

## License

[MIT](LICENSE)

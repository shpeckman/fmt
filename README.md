# fmt

Formats Markdown files in place: tables, lists, blank lines and whitespace. The files render the same as before.

## Install

On x86_64 Linux, this installs the latest release to `~/.local/bin/fmt`:

```sh
curl -fsSL https://github.com/shpeckman/fmt/releases/latest/download/install.sh | sh
```

Options go after `sh -s --`: `--prefix /opt/fmt` installs elsewhere, `--force` replaces an installed version. The program needs glibc, PCRE2, the Boehm GC and `libgcc_s`; the script checks for them before it installs anything.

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
fmt README.md docs/usage.md  # format files in place, print the changed ones
fmt --check README.md        # change nothing, exit 1 if the file needs formatting
fmt < draft.md               # format standard input to standard output
```

| Option          | Meaning                                                     |
|-----------------|-------------------------------------------------------------|
| `-c`, `--check` | List the files that need formatting instead of writing them |
| `--version`     | Print `fmt <version>`                                       |
| `-h`, `--help`  | Help                                                        |

| Status | Meaning                                       |
|--------|-----------------------------------------------|
| 0      | done; with `--check`, everything is formatted |
| 1      | with `--check`, something needs formatting    |
| 2      | a wrong flag, or a file that failed           |

Files must end in `.md` or `.markdown`.

Code, HTML blocks and front matter are kept as they are.

## Whitespace

- Spaces and tabs at line ends are removed. A hard break is written with two spaces.
- A file ends with one newline.

## Blank lines

- Several blank lines become one.
- Headings, lists and code blocks get a blank line before and after them. None is added in list items, where it
  would add space between the items, next to HTML, or in `$$` formulas.

## Lists

- Bullets are `-`. A list right after another one gets `*`, as they would become one list otherwise.
- Numbered items count up from the first number, and their content moves along if the number gets longer or shorter.
- A list is kept as it is where a change would affect how the file renders.

## Tables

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

## Library

```crystal
require "fmt"

Fmt::Markdown.format("| a | b |\n|-|-|\n| long | c |\n")
```

## License

[MIT](LICENSE)

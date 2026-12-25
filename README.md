# fmt

Formats Markdown files in place: aligns the columns of every table and leaves all other text as it is.

## Install

Needs Crystal and shards.

```sh
make                         # builds bin/fmt
make install                 # installs ~/.local/bin/fmt
make install PREFIX=/opt/fmt # installs /opt/fmt/bin/fmt
make uninstall               # same PREFIX
```

The installed `fmt` hides the `fmt` of GNU coreutils where its directory comes first in `PATH`.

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

- Tables are recognized as on GitHub, also in lists and block quotes. Code, HTML blocks and front matter are kept.
- Wide characters, such as CJK and emoji, count as two columns.
- Rows with too few cells are filled up. Rows with more cells than the header, or without a `|`, are kept as they are.

## Library

```crystal
require "fmt"

Fmt::Markdown.format("| a | b |\n|-|-|\n| long | c |\n")
```

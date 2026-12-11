# adoc-studio

**Write AsciiDoc in Helix, with a live preview, Mermaid diagrams, prose
checking, PDF export and a stack of Claude Code panes next to you in Zellij.**

adoc-studio is a small set of scripts and config that turns the
[Helix](https://helix-editor.com) editor into an AsciiDoc workbench you can run
from any directory. One command opens a writing workspace; one key opens a
browser preview that follows every save.

![Live preview of examples/showcase.adoc](docs/preview.png)

## What you get

- **AsciiDoc in Helix**: syntax highlighting (with code and diagram blocks
  highlighted in their own language), comment toggling, soft wrap.
- **Live preview**: `Space A p` opens the document in your browser. It
  re-renders on every save, keeps your scroll position, and also refreshes
  when an `include::`d file or an image changes. Warnings show in a bar at the
  top; a broken document shows the error instead of a blank page.
- **Mermaid diagrams** in the preview *and* in the PDF, from plain
  `[mermaid]` blocks. Works offline.
- **PDF export**: `Space A P`, with diagrams rendered as sharp figures.
- **Prose checking**: [Harper](https://writewithharper.com) spelling and grammar
  hints as you type, [Vale](https://vale.sh) style lint on demand.
- **The studio**: a [Zellij](https://zellij.dev) workspace with Helix, a
  terminal, and a *stack* of [Claude Code](https://claude.com/claude-code)
  panes you can grow from inside the editor.
- **Review rounds** with [eddie](https://github.com/Volland/eddie-doc): map an
  editor's annotated PDF back onto your source and work through the marks
  without leaving the studio.

## The studio

```
adoc studio book/chapter-01.adoc
```

```
┌─────────────────────────────────┬──────────────────────┐
│                                 │ ▸ claude 1           │
│   Helix                         │ ▸ claude 2           │
│   chapter-01.adoc               ├──────────────────────┤
│                                 │                      │
│                                 │   claude 3           │
│                                 │   (focused pane      │
├─────────────────────────────────┤    expands, others   │
│ terminal (shows `eddie status`) │    fold to a title)  │
└─────────────────────────────────┴──────────────────────┘
```

- The Claude column is a Zellij **stacked** pane group. Press `Space A c` in
  Helix (or run `adoc claude` in the terminal) to add another Claude Code
  session to the stack, whichever pane has focus. Move focus up or down to
  switch between them; a pane closes when its Claude session exits.
- `Space A f` opens Claude Code in a floating pane for a quick question.
- Each Claude session starts knowing it's in adoc-studio: which document you
  are writing, that the preview reloads on save, and which commands it can
  use (`adoc lint`, `adoc pdf`, `eddie list`, ...). Turn this off with
  `ADOC_CLAUDE_HINT=0`.
- Sessions are per folder (the git root of the file, or its folder), so
  running `adoc studio` again re-attaches. Inside Zellij it opens a new tab
  instead of nesting.

```
adoc studio [-c N] [-w PCT] [-t PCT] [-p] [-n] [file|dir]
  -c N    Claude panes in the stack (default 1)
  -w PCT  width of the Claude column (default 40)
  -t PCT  height of the terminal under Helix (default 25)
  -p      also open the live preview
  -n      start fresh (kill this folder's existing session first)
```

## Install

```sh
git clone https://github.com/Volland/adoc-studio.git
cd adoc-studio
./install.sh --deps     # --deps installs missing tools with Homebrew
```

Re-run `./install.sh` at any time; after a `git pull` it updates in place. It
prints what it found and what it changed.

**Requirements.** Helix, Asciidoctor (with asciidoctor-pdf), Python 3, git, a C
compiler (Xcode command line tools on macOS) and curl. Optional: Zellij (the
studio), Harper and Vale (prose checking), Node/npm (Mermaid in PDFs), Claude
Code, and eddie. With Homebrew:

```sh
brew install helix zellij asciidoctor vale harper node
npm install -g @eddie-doc/cli      # optional: review rounds
```

**What the installer touches**

| Where | What |
| --- | --- |
| `~/.local/bin/adoc`, `adoc-live` | symlinks into this checkout (`--copy` to copy instead) |
| `~/.local/share/adoc-live/` | the two Asciidoctor extensions, `mermaid.min.js`, the Mermaid CLI browser config |
| `~/.config/helix/languages.toml` | AsciiDoc language + Harper, between `# >>> adoc-studio >>>` markers |
| `~/.config/helix/config.toml` | the `Space A` keymap, between the same markers |
| `~/.config/helix/runtime/` | the AsciiDoc tree-sitter grammar, compiled from a pinned commit |
| Vale's global config | only if you don't have one |
| `npm -g` | `@mermaid-js/mermaid-cli`, reusing your installed Chrome when there is one |

Files it replaces are kept as `*.bak-<timestamp>`. If your Helix config
already defines `asciidoc` or `Space A` outside the markers, the installer
leaves it alone and tells you.

macOS is the tested platform. The scripts use XDG paths and `xdg-open` on
Linux and should work there, but that hasn't been tested yet; reports welcome.

## Everyday use

```sh
adoc notes/idea          # open (or create from a template) notes/idea.adoc in Helix
adoc new idea            # bare names go to $ADOC_HOME (default ~/Documents/notes)
adoc                     # a fresh timestamped note
adoc preview file.adoc   # live preview without the editor
adoc pdf file.adoc       # file.pdf next to the source
adoc lint file.adoc      # Vale
adoc stats file.adoc     # words and reading time
adoc help                # everything
```

### Helix keys

In normal mode press `Space`, then `A`:

| Key | Action |
| --- | --- |
| `p` | save, live HTML preview |
| `P` | save, export PDF and open it |
| `l` | save, Vale prose lint in a popup |
| `s` | word count and reading time |
| `c` | add a Claude Code pane to the studio stack |
| `f` | Claude Code in a floating pane |
| `e` | list eddie review marks for this file |
| `t` | eddie's review browser in a floating pane |

Harper's suggestions are ordinary diagnostics: put the cursor on one and press
`Space a` for fixes, including *add to dictionary*.

### Diagrams

```asciidoc
.Request flow
[mermaid]
----
graph TD; A[Start] --> B{OK?}; B -->|yes| C[Done]
----
```

- `----` and `....` blocks both work. Extra settings such as
  `[mermaid,flow,svg]` are accepted and ignored, so documents written for
  asciidoctor-diagram preview fine.
- Captions and anchors become numbered figures you can cross-reference.
- **Preview**: drawn in the browser by a local copy of mermaid.js. A syntax
  mistake shows Mermaid's message above the diagram's source.
- **PDF**: rendered to PNG by the Mermaid CLI and cached by content, so only new
  or changed diagrams cost time. Size follows the diagram; override it with
  `pdfwidth=100%`. A broken diagram prints its source with a note and a warning
  in Helix, without stopping the export.
- Theme: `:mermaid-theme:` in the document header, the same in the preview and
  the PDF. Default `neutral` (prints well in grey); also `default`, `dark`,
  `forest`. `:mermaid-scale:` sets PDF image sharpness (default 3).

## Review rounds with eddie

[eddie](https://github.com/Volland/eddie-doc) maps an editor's **annotated
PDF** (highlights, strikethroughs, sticky notes) back onto the exact lines of
your `.adoc` source, and tracks each mark through as many review rounds as the
book needs. adoc-studio builds on it:

1. **Send a draft**: `Space A P` writes `chapter.pdf`. Diagrams are included.
2. **Map the marked-up copy** when it comes back, in the studio terminal:

   ```sh
   eddie open chapter.adoc chapter.annotated.pdf
   ```

   A second editor's copy of the same pass joins the same round the same way.
   eddie writes invisible `// eddie:` anchor comments into the source so marks
   survive rewrites; `eddie strip` removes them.

3. **Work through the marks**:
   - the studio terminal opens with `eddie status`, so open counts are the
     first thing you see;
   - `Space A e` lists the marks on the file you are editing;
   - `Space A t` opens eddie's full-screen browser in a floating pane:
     resolve, reply, link, or apply a suggested edit;
   - ask a Claude pane: *"go through the open eddie marks in chapter.adoc and
     fix the typos"*. It already knows to use `eddie list`, `eddie show`,
     `eddie fix` and `eddie resolve`.
4. **Watch the result**: with the preview open, every applied fix shows up in
   the browser on save.
5. **Next round**: `eddie open chapter.adoc round2.pdf --new-round`. Resolved
   marks and replies carry over. `eddie report` writes a Markdown summary to
   send back.

See the [eddie CLI reference](https://github.com/Volland/eddie-doc/blob/main/packages/cli/README.md)
for every command.

## Configuration

| Variable | Default | Meaning |
| --- | --- | --- |
| `ADOC_HOME` | `~/Documents/notes` | where `adoc` and `adoc new NAME` put new notes |
| `ADOC_AUTHOR` | git `user.name` | `:author:` in new documents |
| `ADOC_EDITOR` | `hx` | editor command |
| `ADOC_CLAUDE` | `claude` | command for Claude panes |
| `ADOC_CLAUDE_HINT` | `1` | `0` starts Claude without the adoc-studio hint |
| `ADOC_LIVE_PORT` | `35729` | preview server port |

Per-project Helix settings go in the project's `.helix/languages.toml`, for
example a narrower `text-width` for a publisher's code-listing limit.

## How it works

- `adoc` is a Bash script (macOS's stock Bash 3.2 is enough).
- `adoc-live` is a stdlib-only Python server on `127.0.0.1`. Pages poll a change
  stamp built from the document, everything it includes, and every image it
  references (following `:imagesdir:` and attributes). Every URL carries a
  random token, so other web pages can't use the server. It exits after 30
  idle minutes.
- `mermaid_preview.rb` and `mermaid_pdf.rb` are small Asciidoctor extensions
  that turn `[mermaid]` blocks into browser-drawn diagrams or cached PNGs.
- The studio is a generated Zellij layout (in your cache folder), rewritten on
  each start.

## Uninstall

```sh
./uninstall.sh
```

It removes the scripts, support files, the marked blocks in your Helix config
and the grammar. It keeps your Vale config, caches and Homebrew packages.

## Credits

Built on [Helix](https://helix-editor.com), [Zellij](https://zellij.dev),
[Asciidoctor](https://asciidoctor.org),
[tree-sitter-asciidoc](https://github.com/cathaysia/tree-sitter-asciidoc)
(Apache-2.0, fetched at install time), [Mermaid](https://mermaid.js.org),
[Harper](https://writewithharper.com), [Vale](https://vale.sh) and
[eddie](https://github.com/Volland/eddie-doc).

## License

MIT, see [LICENSE](LICENSE).

#!/usr/bin/env bash
# adoc-studio installer. Safe to re-run: it updates what it installed and leaves
# the rest of your Helix / Vale config alone.
#
#   ./install.sh            check dependencies, install adoc-studio
#   ./install.sh --deps     also install missing dependencies with Homebrew
#   ./install.sh --copy     copy scripts instead of symlinking them to this checkout
#   ./install.sh --no-pdf-diagrams   skip the Mermaid CLI (PDF diagrams)
set -euo pipefail

REPO="$(cd "$(dirname "$0")" && pwd -P)"
BIN="${ADOC_BIN:-$HOME/.local/bin}"
SHARE="${ADOC_SHARE:-$HOME/.local/share/adoc-live}"
HX_CONFIG="${HELIX_CONFIG:-$HOME/.config/helix}"
GRAMMAR_REPO="https://github.com/cathaysia/tree-sitter-asciidoc"
GRAMMAR_REV="73132b90bcce1ff45b396906ab86672d59c1f022"
MERMAID_VERSION="11"
STAMP="$(date +%Y%m%d-%H%M%S)"
DEPS=0 COPY=0 PDF_DIAGRAMS=1

for a in "$@"; do
  case "$a" in
    --deps) DEPS=1 ;; --copy) COPY=1 ;; --no-pdf-diagrams) PDF_DIAGRAMS=0 ;;
    -h|--help) awk 'NR > 1 && !/^#/ { exit } NR > 1 { sub(/^# ?/, ""); print }' "$0"; exit 0 ;;
    *) echo "unknown option: $a" >&2; exit 2 ;;
  esac
done

if [[ -t 1 ]]; then B=$'\e[1m' G=$'\e[32m' Y=$'\e[33m' R=$'\e[31m' N=$'\e[0m'; else B='' G='' Y='' R='' N=''; fi
step() { printf '\n%s==> %s%s\n' "$B" "$*" "$N"; }
ok()   { printf '  %s✓%s %s\n' "$G" "$N" "$*"; }
warn() { printf '  %s!%s %s\n' "$Y" "$N" "$*"; }
fail() { printf '  %s✗%s %s\n' "$R" "$N" "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

# ------------------------------------------------------------ dependencies
step "Dependencies"
# command  brew-formula  required?  what for
DEP_TABLE="
hx              helix       yes  the editor
asciidoctor     asciidoctor yes  HTML preview
asciidoctor-pdf asciidoctor yes  PDF export
python3         python      yes  preview server
git             git         yes  fetching the grammar
cc              -           yes  compiling the grammar (Xcode command line tools)
curl            curl        yes  downloads, preview
zellij          zellij      no   the studio workspace
harper-ls       harper      no   spelling + grammar in Helix
vale            vale        no   prose lint
npm             node        no   Mermaid CLI for PDF diagrams
claude          -           no   Claude Code panes in the studio
eddie           -           no   PDF review marks (npm i -g @eddie-doc/cli)
"
missing_req=0 to_brew=()
while read -r cmd formula req what; do
  [[ -z "$cmd" ]] && continue
  if have "$cmd"; then ok "$cmd"; continue; fi
  if [[ "$DEPS" == 1 && "$formula" != "-" ]] && have brew; then to_brew+=("$formula"); continue; fi
  hint=""; [[ "$formula" != "-" ]] && hint=" (brew install $formula)"
  if [[ "$req" == yes ]]; then fail "$cmd missing: $what$hint"; missing_req=1
  else warn "$cmd not found: $what$hint"; fi
done <<<"$DEP_TABLE"

if ((${#to_brew[@]})); then
  # shellcheck disable=SC2207  # formula names have no spaces
  to_brew=($(printf '%s\n' "${to_brew[@]}" | sort -u))
  step "brew install ${to_brew[*]}"
  brew install "${to_brew[@]}"
  missing_req=0
  while read -r cmd _ req _; do
    [[ -n "$cmd" && "$req" == yes ]] && ! have "$cmd" && { fail "$cmd still missing"; missing_req=1; }
  done <<<"$DEP_TABLE"
fi
((missing_req)) && { echo; fail "install the required tools above (or re-run with --deps), then run this again"; exit 1; }

# ------------------------------------------------------------ scripts
place() {  # src dest
  local src="$1" dest="$2"
  mkdir -p "$(dirname "$dest")"
  if [[ -e "$dest" && ! -L "$dest" ]] && ! cmp -s "$src" "$dest"; then
    mv "$dest" "$dest.bak-$STAMP"; warn "kept your old $(basename "$dest") as $dest.bak-$STAMP"
  fi
  rm -f "$dest"
  if ((COPY)); then cp "$src" "$dest"; else ln -s "$src" "$dest"; fi
}

step "Scripts → $BIN"
for f in adoc adoc-live; do chmod +x "$REPO/bin/$f"; place "$REPO/bin/$f" "$BIN/$f"; ok "$f"; done
case ":$PATH:" in *":$BIN:"*) ;; *) warn "$BIN is not on your PATH; add it to your shell profile" ;; esac

step "Support files → $SHARE"
for f in mermaid_preview.rb mermaid_pdf.rb; do place "$REPO/share/$f" "$SHARE/$f"; ok "$f"; done
if [[ ! -s "$SHARE/mermaid.min.js" ]]; then
  curl -fsSL -o "$SHARE/mermaid.min.js.tmp" "https://cdn.jsdelivr.net/npm/mermaid@${MERMAID_VERSION}/dist/mermaid.min.js" \
    && mv "$SHARE/mermaid.min.js.tmp" "$SHARE/mermaid.min.js" && ok "mermaid.min.js (preview diagrams, served offline)" \
    || warn "could not download mermaid.js: diagrams will show as code in the preview"
else
  ok "mermaid.min.js already present"
fi

# A Chrome-family browser for the Mermaid CLI, so it needn't download its own.
find_chrome() {
  local c
  for c in \
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
    "/Applications/Chromium.app/Contents/MacOS/Chromium" \
    "/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge" \
    "/Applications/Brave Browser.app/Contents/MacOS/Brave Browser" \
    "$(command -v google-chrome 2>/dev/null)" "$(command -v chromium 2>/dev/null)" \
    "$(command -v chromium-browser 2>/dev/null)"; do
    [[ -n "$c" && -x "$c" ]] && { echo "$c"; return; }
  done
}

if ((PDF_DIAGRAMS)); then
  step "PDF diagrams (Mermaid CLI)"
  chrome="$(find_chrome || true)"
  if [[ -n "$chrome" ]]; then
    python3 - "$chrome" "$SHARE/puppeteer.json" <<'PY'
import json, sys
json.dump({"executablePath": sys.argv[1], "headless": "new",
           "args": ["--disable-gpu", "--no-first-run"]}, open(sys.argv[2], "w"), indent=2)
PY
    ok "using $(basename "$chrome") for rendering"
  else
    rm -f "$SHARE/puppeteer.json"
    warn "no Chrome/Chromium found: the Mermaid CLI will download its own browser"
  fi
  if have mmdc; then ok "mmdc $(mmdc --version 2>/dev/null)"
  elif have npm; then
    if [[ -n "$chrome" ]]; then PUPPETEER_SKIP_DOWNLOAD=1 npm install -g @mermaid-js/mermaid-cli >/dev/null 2>&1
    else npm install -g @mermaid-js/mermaid-cli >/dev/null 2>&1; fi
    have mmdc && ok "installed mmdc $(mmdc --version 2>/dev/null)" || warn "npm install of @mermaid-js/mermaid-cli failed"
  else
    warn "npm not found: PDFs will show Mermaid blocks as code"
  fi
fi

# ------------------------------------------------------------ helix
step "Helix: AsciiDoc grammar"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
git clone -q "$GRAMMAR_REPO" "$tmp/ts" && git -C "$tmp/ts" checkout -q "$GRAMMAR_REV"
mkdir -p "$HX_CONFIG/runtime/grammars"
for g in asciidoc asciidoc_inline; do
  src="$tmp/ts/tree-sitter-$g/src"
  cc -shared -fPIC -O2 -I"$src" "$src/parser.c" "$src/scanner.c" -o "$HX_CONFIG/runtime/grammars/$g.so"
  mkdir -p "$HX_CONFIG/runtime/queries/$g"
  cp "$tmp/ts/tree-sitter-$g/queries/"*.scm "$HX_CONFIG/runtime/queries/$g/"
  ok "$g (parser + queries, Apache-2.0, © tree-sitter-asciidoc authors)"
done

step "Helix: config"
mkdir -p "$HX_CONFIG"
# Put a snippet between "# >>> adoc-studio >>>" markers, replacing an older copy.
# Skips (and says so) when the same thing is already defined outside the markers.
upsert() {  # file snippet conflict-regex label
  python3 - "$@" <<'PY'
import os, re, sys, shutil, time
path, snippet, conflict, label = sys.argv[1:5]
begin, end = "# >>> adoc-studio >>>", "# <<< adoc-studio <<<"
text = open(path).read() if os.path.exists(path) else ""
block = f"{begin}\n# Managed by adoc-studio/install.sh: edits here are replaced on re-install.\n{open(snippet).read().rstrip()}\n{end}\n"
pat = re.compile(re.escape(begin) + r".*?" + re.escape(end) + r"\n?", re.S)
outside = pat.sub("", text)
if re.search(conflict, outside, re.M):
    print(f"SKIP {label}: already defined in {path} outside the adoc-studio markers; "
          f"compare it with {snippet}")
    sys.exit(0)
if text:
    shutil.copy(path, f"{path}.bak-{time.strftime('%Y%m%d-%H%M%S')}")
new = pat.sub(lambda _: block, text) if pat.search(text) else text.rstrip("\n") + ("\n\n" if text.strip() else "") + block
open(path, "w").write(new)
print(f"OK {label}")
PY
}
report() { while read -r st rest; do [[ "$st" == OK ]] && ok "$rest" || warn "${rest}"; done; }
upsert "$HX_CONFIG/languages.toml" "$REPO/helix/languages.toml" \
  '^name = "asciidoc"|^\[language-server\.harper-ls\]' "languages.toml: asciidoc + harper-ls" | report
upsert "$HX_CONFIG/config.toml" "$REPO/helix/keys.toml" \
  '^\[keys\.normal\.space\.A\]' "config.toml: Space A keymap" | report
health="$(hx --health asciidoc 2>&1 || true)"
grep -q 'Tree-sitter parser: .*✓' <<<"$health" && ok "hx --health asciidoc: parser found" || warn "hx --health asciidoc did not find the parser"

# ------------------------------------------------------------ vale
if have vale; then
  step "Vale: global prose-lint config"
  if [[ "$(uname -s)" == Darwin ]]; then vdir="$HOME/Library/Application Support/vale"
  else vdir="${XDG_CONFIG_HOME:-$HOME/.config}/vale"; fi
  if [[ -f "$vdir/.vale.ini" ]]; then
    ok "keeping your existing $vdir/.vale.ini"
  else
    mkdir -p "$vdir/styles/config/vocabularies/Writing"
    cp "$REPO/vale/.vale.ini" "$vdir/.vale.ini"
    touch "$vdir/styles/config/vocabularies/Writing/accept.txt"
    ok "wrote $vdir/.vale.ini"
  fi
  if vale --config "$vdir/.vale.ini" sync >/dev/null 2>&1; then ok "vale sync"; else warn "vale sync failed (offline?)"; fi
  # proselint's LexicalIllusions regex doesn't compile in some Vale 3.x builds.
  probe="$tmp/probe.adoc"; printf '= T\n\nHello world.\n' > "$probe"
  probe_out="$(vale --config "$vdir/.vale.ini" "$probe" 2>&1 || true)"
  if [[ "$probe_out" == *E201* && "$probe_out" == *LexicalIllusions* ]]; then
    rm -f "$vdir/styles/proselint/LexicalIllusions.yml"
    ok "removed proselint.LexicalIllusions (its regex breaks this Vale version)"
  fi
fi

step "Done"
cat <<EOF
  Try it:
    adoc studio examples/showcase.adoc     # workspace: Helix + terminal + Claude stack
    adoc preview examples/showcase.adoc    # live preview only
  In Helix press Space A for the AsciiDoc menu.  adoc help  lists every command.
EOF

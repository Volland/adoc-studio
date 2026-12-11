#!/usr/bin/env bash
# Remove what install.sh added: the scripts, support files, the managed blocks in
# the Helix config, and the AsciiDoc grammar. Your Vale config and caches stay
# (paths are printed at the end). Dependencies installed with brew stay too.
set -euo pipefail
BIN="${ADOC_BIN:-$HOME/.local/bin}"
SHARE="${ADOC_SHARE:-$HOME/.local/share/adoc-live}"
HX_CONFIG="${HELIX_CONFIG:-$HOME/.config/helix}"

# Stop a running preview server first.
for state in "$HOME/Library/Caches/adoc-preview/live.json" "${XDG_CACHE_HOME:-$HOME/.cache}/adoc-preview/live.json"; do
  [[ -f "$state" ]] && kill "$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["pid"])' "$state")" 2>/dev/null || true
done

rm -f "$BIN/adoc" "$BIN/adoc-live" && echo "removed adoc, adoc-live from $BIN"
rm -rf "$SHARE" && echo "removed $SHARE"
for f in languages.toml config.toml; do
  p="$HX_CONFIG/$f"; [[ -f "$p" ]] || continue
  python3 - "$p" <<'PY'
import re, sys, shutil, time
p = sys.argv[1]; s = open(p).read()
pat = re.compile(r"\n*# >>> adoc-studio >>>.*?# <<< adoc-studio <<<\n?", re.S)
if pat.search(s):
    shutil.copy(p, f"{p}.bak-{time.strftime('%Y%m%d-%H%M%S')}")
    open(p, "w").write(pat.sub("\n", s).rstrip("\n") + "\n")
    print(f"removed the adoc-studio block from {p}")
PY
done
rm -f "$HX_CONFIG/runtime/grammars/asciidoc.so" "$HX_CONFIG/runtime/grammars/asciidoc_inline.so"
rm -rf "$HX_CONFIG/runtime/queries/asciidoc" "$HX_CONFIG/runtime/queries/asciidoc_inline"
echo "removed the AsciiDoc grammar from $HX_CONFIG/runtime"
echo "kept: your Vale config, the Mermaid CLI (npm rm -g @mermaid-js/mermaid-cli), caches (adoc-preview, adoc-mermaid, adoc-studio)"

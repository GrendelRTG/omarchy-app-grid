#!/usr/bin/env bash
# Prints the id of each desktop entry whose OnlyShowIn/NotShowIn keeps it out
# of this desktop.   hidden-entries.sh "$XDG_CURRENT_DESKTOP"
set -euo pipefail

declare -A seen=()
IFS=: read -ra dirs <<< "${XDG_DATA_HOME:-$HOME/.local/share}:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
for dir in "${dirs[@]}"; do
  [[ -d $dir/applications ]] || continue
  while IFS= read -r -d '' file; do
    id=${file#"$dir/applications/"}; id=${id%.desktop}; id=${id//\//-}
    # The first directory wins, as when launching.
    [[ -n ${seen[$id]+set} ]] && continue
    seen[$id]=$file
  done < <(find -L "$dir/applications" -type f -name '*.desktop' -print0 2>/dev/null)
done

for id in "${!seen[@]}"; do printf '%s\t%s\n' "$id" "${seen[$id]}"; done |
  awk -F'\t' -v desktops="${1:-}" '
    BEGIN { n = split(desktops, d, ":"); for (i = 1; i <= n; i++) if (d[i] != "") here[d[i]] = 1 }
    function matches(list,   m, e, i) {
      m = split(list, e, ";")
      for (i = 1; i <= m; i++) if (e[i] != "" && (e[i] in here)) return 1
      return 0
    }
    {
      only = ""; not = ""; inside = 0
      while ((getline line < $2) > 0) {
        sub(/\r$/, "", line)
        if (line ~ /^\[/) inside = (line == "[Desktop Entry]")
        else if (inside && line ~ /^OnlyShowIn *=/) { only = line; sub(/^[^=]*= */, "", only) }
        else if (inside && line ~ /^NotShowIn *=/) { not = line; sub(/^[^=]*= */, "", not) }
      }
      close($2)
      if ((only != "" && !matches(only)) || (not != "" && matches(not))) print $1
    }'

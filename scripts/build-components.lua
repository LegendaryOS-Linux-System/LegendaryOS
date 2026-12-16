#!/usr/bin/env bash
# Buduje wszystkie komponenty z components.conf dla danej edycji i galezi.
#   build-components.sh <for-desktops|for-servers|for-phones> <classic|blue-environment> <DESTDIR>
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(dirname "$HERE")"
. "$HERE/lib.sh"

EDITION="${1:?edycja}"; BRANCH="${2:?galaz}"; DEST="${3:?DESTDIR}"
case "$EDITION" in for-desktops) E=d ;; for-servers) E=s ;; for-phones) E=p ;; *) die "nieznana edycja: $EDITION" ;; esac
ALLOW="${ALLOW_COMPONENT_FAILURE:-0}"
mkdir -p "$DEST/usr/share/legendaryos"
SKIPPED="$DEST/usr/share/legendaryos/skipped-components"; : > "$SKIPPED"

while IFS='|' read -r name url bin editions branches mode; do
    name="$(echo "$name" | xargs)"; url="$(echo "$url" | xargs)"; bin="$(echo "$bin" | xargs)"
    editions="$(echo "$editions" | xargs)"; branches="$(echo "$branches" | xargs)"; mode="$(echo "$mode" | xargs)"
    [[ "$editions" == *"$E"* ]] || continue
    [[ "$branches" == "*" || ",$branches," == *",$BRANCH,"* ]] || continue

    rc=0; "$HERE/build-component.sh" "$name" "$url" "$bin" "$DEST" || rc=$?
    if   [[ $rc -eq 0 ]]; then :
    elif [[ $rc -eq 10 && "$mode" == "optional" ]]; then echo "$name (pusty / niegotowy)" >> "$SKIPPED"
    elif [[ "$mode" == "optional" && "$ALLOW" == "1" ]]; then
        warn "[$name] budowa nie powiodla sie (kod $rc) - pomijam, bo ALLOW_COMPONENT_FAILURE=1"
        echo "$name (blad budowy, kod $rc)" >> "$SKIPPED"
    else
        die "[$name] komponent nie zbudowal sie (kod $rc)"
    fi
done < <(strip_list "$ROOT/components.conf")

log "pominiete komponenty:"; if [[ -s "$SKIPPED" ]]; then sed 's/^/    - /' "$SKIPPED"; else echo "    (brak)"; fi

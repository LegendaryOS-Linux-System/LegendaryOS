#!/usr/bin/env bash
# Instaluje pakiety RPM dla edycji/galezi z packages/*.txt.
#   install-packages.sh <for-desktops|for-servers|for-phones> <classic|blue-environment>
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/lib.sh"
EDITION="${1:?edycja}"; BRANCH="${2:?galaz}"
P="$(dirname "$HERE")/packages"

case "$EDITION" in
    for-desktops) lists=(common "desktop-$BRANCH") ;;
    for-servers)  lists=(common server) ;;
    for-phones)   lists=("phone-$BRANCH") ;;
    *) die "nieznana edycja: $EDITION" ;;
esac

req=(); opt=()
for l in "${lists[@]}"; do
    f="$P/$l.txt"
    [[ -f "$f" ]] || die "brak listy pakietow packages/$l.txt - galaz '$BRANCH' dla edycji '$EDITION' nie jest jeszcze skonfigurowana"
    while read -r pkg; do
        case "$pkg" in \?*) opt+=("${pkg#\?}") ;; *) req+=("$pkg") ;; esac
    done < <(strip_list "$f")
done

# Zastepowane przez aplikacje LegendaryOS - nie moga wpasc do obrazu nawet jako zaleznosc opcjonalna.
EXCLUDE="dolphin,konsole,kate,kwrite,plasma-systemmonitor,ksysguard,plasma-login-manager"
[[ "$EDITION" == "for-phones" ]] && EXCLUDE="$EXCLUDE,kernel,kernel-core,kernel-modules,kernel-modules-core,kernel-modules-extra"

log "pakiety wymagane (${#req[@]}): ${req[*]}"
dnf -y --exclude="$EXCLUDE" install "${req[@]}"
if ((${#opt[@]})); then
    log "pakiety opcjonalne (${#opt[@]}): ${opt[*]}"
    dnf -y --skip-unavailable --exclude="$EXCLUDE" install "${opt[@]}"
fi

# Telefon: bez plasma-mobile uzywamy zwyklego Plasma Desktop, zeby obraz mial jakas powloke.
if [[ "$EDITION" == "for-phones" ]] && ! rpm -q plasma-mobile >/dev/null 2>&1; then
    warn "plasma-mobile nie ma w repozytoriach - instaluje plasma-desktop jako powloke zastepcza"
    dnf -y --exclude="$EXCLUDE" install plasma-desktop plasma-workspace plasma-systemsettings
fi

# Obraz desktopowy: terminal to WezTerm (z Copr), konfiguracja przychodzi z LegendaryOS-Terminal.
[[ "$EDITION" == "for-desktops" ]] && "$HERE/install-wezterm.sh"

for p in ${EXCLUDE//,/ }; do
    rpm -q "$p" >/dev/null 2>&1 && warn "pakiet $p jest w obrazie (jako zaleznosc?) - sprawdz, co go wciaga: dnf repoquery --installed --whatrequires $p"
done
exit 0

#!/usr/bin/env bash
# WezTerm (terminal LegendaryOS) - Copr wezfurlong/wezterm-nightly; gdy brak chroota dla tej Fedory, probuje starszej / rawhide.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
VER="$(rpm -E %fedora)"
for rel in "$VER" "$((VER - 1))" rawhide; do
    url="https://copr.fedorainfracloud.org/coprs/wezfurlong/wezterm-nightly/repo/fedora-$rel/wezfurlong-wezterm-nightly-fedora-$rel.repo"
    if curl -fsSL --retry 3 -o /etc/yum.repos.d/wezterm-copr.repo "$url" && dnf -y install wezterm; then
        rm -f /etc/yum.repos.d/wezterm-copr.repo       # obraz nie ma zostawiac zewnetrznych repo
        log "WezTerm zainstalowany (Copr, chroot fedora-$rel): $(rpm -q wezterm)"
        exit 0
    fi
    warn "WezTerm: chroot fedora-$rel niedostepny, probuje nastepnego"
    rm -f /etc/yum.repos.d/wezterm-copr.repo
done
# ostatnia deska ratunku: ewentualny pakiet w samej Fedorze
dnf -y install wezterm && exit 0
die "nie udalo sie zainstalowac WezTerm - bez niego obraz nie ma terminala (LegendaryOS Terminal = konfiguracja WezTerm)"

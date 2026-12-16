#!/usr/bin/env bash
# Koncowa konfiguracja obrazu: tozsamosc systemu, uslugi, cache'e, sprzatanie.
#   finalize.sh <edycja> <galaz>        (BUILD_ID z ARG/ENV, opcjonalnie)
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/lib.sh"
EDITION="${1:?edycja}"; BRANCH="${2:?galaz}"; BUILD_ID="${BUILD_ID:-local}"

# --- tozsamosc (ID_LIKE=fedora zostaje, zeby bootc / bootc-image-builder rozpoznaly baze)
OSR=/usr/lib/os-release
[[ -f "$OSR" ]] || die "brak $OSR"
sed -i -e '/^NAME=/d' -e '/^PRETTY_NAME=/d' -e '/^ID=/d' -e '/^ID_LIKE=/d' -e '/^VARIANT=/d' -e '/^VARIANT_ID=/d' \
       -e '/^HOME_URL=/d' -e '/^BUILD_ID=/d' -e '/^LEGENDARYOS_/d' "$OSR"
FED_ID="$(. "$OSR"; echo "${VERSION_ID:-}")"
cat >> "$OSR" <<EOT
NAME="LegendaryOS"
PRETTY_NAME="LegendaryOS ($EDITION, $BRANCH)"
ID=legendaryos
ID_LIKE="fedora"
VARIANT="$EDITION"
VARIANT_ID="$EDITION-$BRANCH"
HOME_URL="https://github.com/LegendaryOS-Linux-System"
BUILD_ID="$BUILD_ID"
LEGENDARYOS_EDITION="$EDITION"
LEGENDARYOS_BRANCH="$BRANCH"
LEGENDARYOS_FEDORA_BASE="$FED_ID"
EOT
log "os-release: LegendaryOS ($EDITION, $BRANCH), baza Fedora $FED_ID"

# --- uslugi
enable() { systemctl enable "$@" || warn "nie udalo sie wlaczyc: $*"; }
enable legendaryos-firstboot.service
case "$EDITION" in
    for-desktops)
        enable NetworkManager.service firewalld.service chronyd.service sddm.service
        systemctl enable bluetooth.service 2>/dev/null || true
        systemctl set-default graphical.target
        ;;
    for-servers)
        enable NetworkManager.service firewalld.service chronyd.service sshd.service
        systemctl enable cockpit.socket 2>/dev/null || true
        systemctl set-default multi-user.target
        ;;
    for-phones)
        enable NetworkManager.service ModemManager.service chronyd.service sddm.service
        systemctl enable bluetooth.service 2>/dev/null || true
        systemctl set-default graphical.target
        # Telefon nie ma instalatora, ktory zapisalby firstboot.lua - dajemy konto startowe z haslem wygasajacym od razu.
        if ! id legendary >/dev/null 2>&1; then
            useradd -m -s /bin/bash -G wheel legendary
            echo 'legendary:legendary' | chpasswd
            chage -d 0 legendary
            log "konto startowe: legendary / legendary (system zazada zmiany hasla przy pierwszym logowaniu)"
        fi
        ;;
esac

# --- cache'e (tylko gdy dany komponent jest w obrazie)
[[ -d /usr/share/fonts/pxde ]] && fc-cache -f /usr/share/fonts >/dev/null 2>&1 || true
[[ -d /usr/share/icons/hicolor ]] && command -v gtk-update-icon-cache >/dev/null && gtk-update-icon-cache -f -t /usr/share/icons/hicolor >/dev/null 2>&1 || true
command -v update-desktop-database >/dev/null && update-desktop-database /usr/share/applications >/dev/null 2>&1 || true

# --- kontrole: to ma byc w obrazie / tego ma nie byc
if [[ "$EDITION" == "for-desktops" ]]; then
    command -v wezterm >/dev/null || die "brak wezterm w obrazie"
    [[ -d /usr/share/plasma/look-and-feel/org.legendaryos.pxde ]] || die "brak PxDE w obrazie (galaz $BRANCH)"
    [[ -d /usr/share/sddm/themes/PxDE ]] || warn "brak motywu SDDM PxDE"
fi
command -v lua5.5 >/dev/null || die "brak lua5.5 w obrazie"
lua5.5 -e 'assert(require("legendaryos"), "std-legendaryos")' || die "std-legendaryos nie laduje sie pod lua5.5"
for p in dolphin konsole; do rpm -q "$p" >/dev/null 2>&1 && warn "w obrazie jest $p (powinien byc zastapiony przez aplikacje LegendaryOS)"; done

# --- sprzatanie
dnf clean all || true
rm -rf /var/cache/* /var/log/* /var/tmp/* /tmp/* 2>/dev/null || true
log "finalize: gotowe"

#!/usr/bin/env bash
# Buduje/instaluje jeden komponent LegendaryOS do DESTDIR.
#   build-component.sh <nazwa> <adres-git> <binarka|-> <DESTDIR>
# Kody wyjscia: 0 = zainstalowano, 10 = repozytorium puste / nic do zbudowania (pominiete), inne = blad.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(dirname "$HERE")"
. "$HERE/lib.sh"

NAME="${1:?nazwa}"; URL="${2:?adres}"; BIN="${3:?binarka}"; DEST="${4:?DESTDIR}"
SRC="${WORKDIR:-/tmp/legendaryos-src}/$NAME"
ARCH="$(uname -m)"
EMPTY=10

rm -rf "$SRC"; mkdir -p "$(dirname "$SRC")" "$DEST"
log "[$NAME] klonuje $URL"
git clone --quiet --depth 1 "$URL" "$SRC" || die "[$NAME] nie mozna sklonowac $URL"
COMMIT="$(git -C "$SRC" rev-parse --short HEAD 2>/dev/null || echo unknown)"
cd "$SRC"

# --------------------------------------------------------------------------- pomocnicze

# Uruchamia instalator z repozytorium (install.sh albo install.lua - w repozytoriach LegendaryOS
# oba sa skryptami basha, wiec rozpoznajemy je po shebangu).
run_repo_installer() {
    local f s
    for f in install.sh install.lua; do
        [[ -f "$f" ]] || continue
        s="$(head -c 64 "$f" | head -n1)"
        if [[ "$s" == *lua* ]]; then
            command -v lua5.5 >/dev/null || die "[$NAME] $f jest w Lua, a brak lua5.5"
            DESTDIR="$DEST" lua5.5 "$f" "$@"
        else
            DESTDIR="$DEST" bash "$f" "$@"
        fi
        return 0
    done
    return 1
}

# Szuka zbudowanej binarki (plik wykonywalny, nie biblioteka) w podanych katalogach.
find_binary() {
    local d f
    for d in "$@"; do
        [[ -d "$d" ]] || continue
        while IFS= read -r f; do
            case "$f" in *.so|*.so.*|*.a|*.d|*.o|*.hlib) continue ;; esac
            echo "$f"; return 0
        done < <(find "$d" -maxdepth 1 -type f -perm -u+x 2>/dev/null | sort)
    done
    return 1
}

install_binary() {   # install_binary <sciezka>
    [[ "$BIN" != "-" ]] || die "[$NAME] brak nazwy binarki w components.conf"
    install -D -m 0755 "$1" "$DEST/usr/bin/$BIN"
    # wpis w menu (jesli mamy dla tej aplikacji)
    if [[ -f "$ROOT/branding/applications/$BIN.desktop" ]]; then
        install -D -m 0644 "$ROOT/branding/applications/$BIN.desktop" "$DEST/usr/share/applications/$BIN.desktop"
    fi
    log "[$NAME] zainstalowano /usr/bin/$BIN"
}

default_app() {      # default_app <mime> <plik.desktop> - domyslna aplikacja (KDE czyta oba pliki)
    local f
    for f in mimeapps.list kde-mimeapps.list; do
        install -d "$DEST/etc/xdg"
        grep -qs '^\[Default Applications\]' "$DEST/etc/xdg/$f" || printf '[Default Applications]\n' >> "$DEST/etc/xdg/$f"
        sed -i "/^\[Default Applications\]/a $1=$2" "$DEST/etc/xdg/$f"
    done
}

record() {
    install -d "$DEST/usr/share/legendaryos/components.d"
    printf 'name=%s\nurl=%s\ncommit=%s\nbinary=%s\n' "$NAME" "$URL" "$COMMIT" "$BIN" > "$DEST/usr/share/legendaryos/components.d/$NAME"
}

# --------------------------------------------------------------------------- handlery

build_std() {
    command -v cargo >/dev/null || die "[$NAME] brak cargo"
    log "[$NAME] cargo build --release (rdzen Lua/Rust)"
    cargo build --release
    local so=target/release/liblegendaryos_core.so
    [[ -f "$so" ]] || die "[$NAME] brak $so po budowie"
    install -d "$DEST/usr/share/lua/5.5/legendaryos" "$DEST/usr/lib/lua/5.5/legendaryos"
    cp -r lua/legendaryos/. "$DEST/usr/share/lua/5.5/legendaryos/"
    install -m 0755 "$so" "$DEST/usr/lib/lua/5.5/legendaryos/core.so"
    log "[$NAME] biblioteka w /usr/share/lua/5.5 + rdzen w /usr/lib/lua/5.5"
}

install_pxde() {
    log "[$NAME] instalacja systemowa (DESTDIR)"
    run_repo_installer --system || die "[$NAME] brak install.sh/install.lua w repozytorium PxDE"
    # Uklad panelu z PxDE przypina Dolphina i Konsole - w LegendaryOS zastepuja je wlasne aplikacje.
    local js="$DEST/usr/share/plasma/look-and-feel/org.legendaryos.pxde/contents/layouts/org.kde.plasma.desktop-layout.js"
    if [[ -f "$js" ]]; then
        sed -i -e 's/org\.kde\.dolphin\.desktop/legendaryos-files.desktop/g' \
               -e 's/org\.kde\.konsole\.desktop/legendaryos-terminal.desktop/g' "$js"
        log "[$NAME] panel: Dolphin -> LegendaryOS Files, Konsole -> LegendaryOS Terminal"
    else
        warn "[$NAME] nie znaleziono ukladu panelu ($js)"
    fi
}

install_terminal() {
    # Instalator terminala kopiuje etc/profile.d/legendaryos-terminal.sh; jesli w repo plik ma nazwe bez ".sh", dorob kopie.
    if [[ -f etc/profile.d/legendaryos-terminal && ! -f etc/profile.d/legendaryos-terminal.sh ]]; then
        cp etc/profile.d/legendaryos-terminal etc/profile.d/legendaryos-terminal.sh
    fi
    log "[$NAME] instalacja systemowa (konfiguracja WezTerm)"
    run_repo_installer --system || die "[$NAME] brak install.sh/install.lua w repozytorium terminala"
    default_app x-scheme-handler/terminal legendaryos-terminal.desktop
}

# `legendary` jest napisany w Z#: instalator potrzebuje zzc+gcc (binarka natywna) albo zsi (launcher).
# Narzedzi nie pobieramy sami - podaj ZZC_URL / ZSI_URL (patrz scripts/install-toolchain.sh). Bez nich komponent jest pomijany.
install_legendary() {
    if ! { command -v zzc >/dev/null && command -v gcc >/dev/null; } && ! command -v zsi >/dev/null; then
        warn "[$NAME] brak zzc/zsi (kompilator Z#) - pomijam. Ustaw ARG ZZC_URL lub ZSI_URL, zeby go zbudowac"
        return $EMPTY
    fi
    run_repo_installer || die "[$NAME] brak install.sh/install.lua"
}

has_hsharp_content() {
    [[ -s Bit.hk && "$(wc -c < Bit.hk)" -ge 20 ]] || return 1
    [[ -n "$(find . -path ./cache -prune -o -name '*.h#' -size +20c -print -quit 2>/dev/null)" ]]
}

build_hsharp() {
    if [[ "$ARCH" != "x86_64" ]]; then
        warn "[$NAME] toolchain H# jest wydawany tylko dla x86_64 (tu: $ARCH) - pomijam"
        return $EMPTY
    fi
    command -v bit >/dev/null || die "[$NAME] brak bit (toolchain H#)"
    local triple="x86_64-unknown-linux-gnu"
    log "[$NAME] bit install"
    bit install || warn "[$NAME] bit install zwrocil blad (kontynuuje)"
    log "[$NAME] bit build --release"
    if ! bit build --release; then
        if grep -qE '^[[:space:]]*->[[:space:]]*gui\b' Bit.hk; then
            warn "[$NAME] biblioteka gui: buduje fasade C-ABI recznie i ponawiam"
            bit install gui || true
            BIT_SEL_FFI=1 BIT_FFI_TARGET="$triple" bit hlib build gui
            bit build --release
        else
            return 1
        fi
    fi
    local out
    out="$(find_binary cache/build/release cache/build/debug)" || die "[$NAME] bit build nie zostawil binarki w cache/build"
    install_binary "$out"
}

build_cargo() {
    command -v cargo >/dev/null || die "[$NAME] brak cargo"
    log "[$NAME] cargo build --release"
    cargo build --release
    local out
    out="$(find_binary target/release)" || die "[$NAME] cargo nie zostawil binarki w target/release"
    install_binary "$out"
}

build_make() {
    log "[$NAME] make && make install"
    make -j"$(nproc)"
    make install DESTDIR="$DEST" PREFIX=/usr
}

build_app() {
    if [[ -f Bit.hk ]]; then
        has_hsharp_content || { warn "[$NAME] repozytorium puste (Bit.hk / zrodla .h#) - pomijam"; return $EMPTY; }
        build_hsharp
    elif [[ -f Cargo.toml ]]; then build_cargo
    elif [[ -f Makefile || -f makefile ]]; then build_make
    elif [[ -f install.sh || -f install.lua ]]; then run_repo_installer --system
    else
        warn "[$NAME] repozytorium bez kodu do zbudowania - pomijam"
        return $EMPTY
    fi
}

# --------------------------------------------------------------------------- start
# Handler leci w subshellu z wlaczonym `set -e`, a kod wyjscia czytamy z $? (zwykle `|| rc=$?` wylaczaloby set -e w srodku).
handler() {
    case "$NAME" in
        std-legendaryos)      build_std ;;
        PxDE)                 install_pxde ;;
        LegendaryOS-Terminal) install_terminal ;;
        legendary)            install_legendary ;;
        *)                    build_app ;;
    esac
}
set +e
( set -e; handler )
rc=$?
set -e
[[ $rc -eq 0 ]] || exit $rc

# domyslne aplikacje systemu (tylko gdy dany komponent faktycznie sie zbudowal)
case "$NAME" in
    LegendaryOS-Files)  default_app inode/directory legendaryos-files.desktop ;;
    LegendaryOS-Editior) default_app text/plain legendaryos-editor.desktop ;;
esac
record

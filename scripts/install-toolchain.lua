#!/usr/bin/env bash
# Instaluje toolchain H# (h#/hsharp, bit, hackerc) + biblioteke standardowa H#.
# Ten sam przeplyw co w workflow LegendaryOS-Builder. Uzywane tylko w etapie "toolchain" (nie trafia do obrazu).
set -euo pipefail
. "$(dirname "$0")/lib.sh"

GH=https://github.com/HackerOS-Linux-System
dl() { curl -fsSL --retry 3 --retry-delay 2 -o "$2" "$1" || die "nie udalo sie pobrac $1"; }

log "pobieram h#, bit, hackerc (releases/latest)"
dl "$GH/H-Sharp/releases/latest/download/hsharp"      /tmp/hsharp
dl "$GH/bit/releases/latest/download/bit"             /tmp/bit
dl "$GH/HackerScript/releases/latest/download/hackerc" /tmp/hackerc
install -m 0755 /tmp/hsharp  /usr/local/bin/hsharp
ln -sf /usr/local/bin/hsharp "/usr/local/bin/h#"
install -m 0755 /tmp/bit     /usr/local/bin/bit
install -m 0755 /tmp/hackerc /usr/local/bin/hackerc
rm -f /tmp/hsharp /tmp/bit /tmp/hackerc

log "biblioteka standardowa H# -> /usr/lib/HackerOS/H#/std"
git clone --depth 1 "$GH/H-Sharp.git" /tmp/H-Sharp
mkdir -p "/usr/lib/HackerOS/H#"
cp -a /tmp/H-Sharp/std "/usr/lib/HackerOS/H#/std"
rm -rf /tmp/H-Sharp

hsharp --version || true
bit --version    || true
hackerc --version || true

# Z# (potrzebny tylko dla `legendary`): adresy podaje wlasciciel repozytorium - nic nie pobieramy "z automatu".
if [[ -n "${ZZC_URL:-}" ]]; then dl "$ZZC_URL" /usr/local/bin/zzc && chmod 0755 /usr/local/bin/zzc && log "zzc zainstalowany"; fi
if [[ -n "${ZSI_URL:-}" ]]; then dl "$ZSI_URL" /usr/local/bin/zsi && chmod 0755 /usr/local/bin/zsi && log "zsi zainstalowany"; fi

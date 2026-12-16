#!/usr/bin/env bash
# Buduje interpreter Lua 5.5 jako /usr/bin/lua5.5 w DESTDIR.
# Dlaczego ze zrodel: std-legendaryos wymaga Lua 5.5 (shebang `#!/usr/bin/env lua5.5`, rdzen .so budowany pod 5.5),
# a nie kazde wydanie Fedory ma juz pakiet `lua` w wersji 5.5. Zostawiamy pakiet `lua` systemu w spokoju
# (nazwa binarki lua5.5), a LUA_ROOT=/usr/ daje sciezki /usr/share/lua/5.5 i /usr/lib/lua/5.5.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
DEST="${1:?uzycie: ensure-lua55.sh DESTDIR}"
TAG="${LUA_TAG:-v5.5.1}"

log "Lua $TAG -> $DEST/usr/bin/lua5.5"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
git clone --quiet --depth 1 --branch "$TAG" https://github.com/lua/lua.git "$W/lua" || die "nie mozna pobrac Lua $TAG"
cd "$W/lua"
# luaconf.h definiuje LUA_ROOT bez #ifndef, wiec zmieniamy go w pliku
sed -i 's|^#define LUA_ROOT\t"/usr/local/"|#define LUA_ROOT\t"/usr/"|' luaconf.h
grep -q '^#define LUA_ROOT.*"/usr/"' luaconf.h || die "nie udalo sie ustawic LUA_ROOT"
gcc -O2 -DMAKE_LUA -DLUA_USE_LINUX -DLUA_COMPAT_5_3 onelua.c -o lua5.5 -lm -ldl -Wl,-E
./lua5.5 -v
install -D -m 0755 lua5.5  "$DEST/usr/bin/lua5.5"
install -d "$DEST/usr/share/lua/5.5" "$DEST/usr/lib/lua/5.5"

#!/usr/bin/env lua
-- Bootstrap: buduje interpreter Lua 5.5 jako /usr/bin/lua5.5 w podanych DESTDIR-ach
-- i (opcjonalnie) instaluje std-legendaryos.
--
--   lua ensure-lua55.lua [--with-std] DESTDIR [DESTDIR...]
--
-- Ten jeden skrypt jest CELOWO czystym Lua bez std-legendaryos: uruchamia sie na Lua systemowej
-- (Fedora: pakiet `lua`, 5.4) albo na juz zbudowanym lua5.5, zanim biblioteka w ogole istnieje.
-- Nie uzywaj tu skladni specyficznej dla 5.5.
--
-- Dlaczego ze zrodel: std-legendaryos wymaga Lua 5.5 (rdzen .so budowany pod 5.5), a nie kazde wydanie
-- Fedory ma pakiet `lua` w tej wersji. Pakiet systemowy zostaje w spokoju (nazwa binarki lua5.5),
-- a LUA_ROOT=/usr/ daje sciezki /usr/share/lua/5.5 i /usr/lib/lua/5.5.
--
-- Wersje i adresy: config.yml -> toolchain.lua / toolchain.std (zmienne LUA_TAG, STD_URL, STD_REF nadpisuja).

local function q(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end
local function log(m) io.stdout:write("\27[38;2;155;77;255m[legendaryos]\27[0m ", m, "\n") end
local function die(m) io.stderr:write("\27[31m[legendaryos] BLAD:\27[0m ", m, "\n"); os.exit(1) end

local function run(cmd)
  local ok = os.execute(cmd)
  if ok ~= true then die("polecenie nie powiodlo sie: " .. cmd) end
end

local function capture(cmd)
  local p = assert(io.popen(cmd, "r"))
  local out = p:read("a")
  p:close()
  return (out:gsub("%s+$", ""))
end

-- --------------------------------------------------------------------------- config.yml (tylko skalary)
-- Minimalny odczyt klucza z zagniezdzonych map ("toolchain", "lua", "tag"); pelny parser zyje w std-legendaryos,
-- ktorego tu jeszcze nie ma.
local here = (arg and arg[0] or "."):match("^(.*)/[^/]*$") or "."

local function config_scalar(path, keys)
  local f = io.open(path, "r")
  if not f then return nil end
  local stack = {}      -- stack[i] = {indent, key}
  local found
  for line in f:lines() do
    local indent, key, val = line:match("^(%s*)([%w_%-]+):%s*(.-)%s*$")
    if key and not line:match("^%s*#") then
      indent = #indent
      while #stack > 0 and stack[#stack][1] >= indent do stack[#stack] = nil end
      stack[#stack + 1] = { indent, key }
      if #stack == #keys and val ~= "" then
        local match = true
        for i = 1, #keys do if stack[i][2] ~= keys[i] then match = false break end end
        if match then
          local quoted = val:match("^\"(.-)\"") or val:match("^'(.-)'")
          found = quoted or (val:gsub("%s+#.*$", ""))
          break
        end
      end
    end
  end
  f:close()
  return found
end

local CONFIG = os.getenv("LEGENDARYOS_CONFIG") or (here .. "/../config.yml")
local function cfg(...)
  local v = config_scalar(CONFIG, { ... })
  return (v ~= nil and v ~= "") and v or nil
end

-- --------------------------------------------------------------------------- argumenty
local with_std = false
local dests = {}
for _, a in ipairs(arg) do
  if a == "--with-std" then with_std = true
  elseif a == "-h" or a == "--help" then
    print("uzycie: lua ensure-lua55.lua [--with-std] DESTDIR [DESTDIR...]"); os.exit(0)
  else dests[#dests + 1] = a end
end
if #dests == 0 then die("uzycie: ensure-lua55.lua [--with-std] DESTDIR [DESTDIR...]") end

local TAG      = os.getenv("LUA_TAG")  or cfg("toolchain", "lua", "tag")  or "v5.5.1"
local LUA_URL  = cfg("toolchain", "lua", "url")  or "https://github.com/lua/lua.git"
local LUA_ROOT = cfg("toolchain", "lua", "root") or "/usr/"
local STD_URL  = os.getenv("STD_URL")  or cfg("toolchain", "std", "url")
local STD_REF  = os.getenv("STD_REF")  or cfg("toolchain", "std", "ref")

local work = capture("mktemp -d")
local function cleanup() os.execute("rm -rf " .. q(work)) end

-- --------------------------------------------------------------------------- Lua 5.5
log(("Lua %s -> %s/usr/bin/lua5.5"):format(TAG, table.concat(dests, ", ")))
if not os.execute(("git clone --quiet --depth 1 --branch %s %s %s/lua"):format(q(TAG), q(LUA_URL), q(work))) then
  cleanup(); die("nie mozna pobrac Lua " .. TAG)
end

-- luaconf.h definiuje LUA_ROOT bez #ifndef, wiec zmieniamy go w pliku
local conf = work .. "/lua/luaconf.h"
local fh = assert(io.open(conf, "rb")); local src = fh:read("a"); fh:close()
local patched, n = src:gsub('(#define LUA_ROOT%s+)"/usr/local/"', function(d) return d .. '"' .. LUA_ROOT .. '"' end)
if n ~= 1 then cleanup(); die("nie udalo sie ustawic LUA_ROOT w luaconf.h") end
fh = assert(io.open(conf, "wb")); fh:write(patched); fh:close()

run(("cd %s/lua && gcc -O2 -DMAKE_LUA -DLUA_USE_LINUX -DLUA_COMPAT_5_3 onelua.c -o lua5.5 -lm -ldl -Wl,-E"):format(q(work)))
log(capture(q(work .. "/lua/lua5.5") .. " -v"))

for _, d in ipairs(dests) do
  local root = d:gsub("/+$", "")
  run(("install -D -m 0755 %s %s"):format(q(work .. "/lua/lua5.5"), q(root .. "/usr/bin/lua5.5")))
  run(("install -d %s %s"):format(q(root .. "/usr/share/lua/5.5"), q(root .. "/usr/lib/lua/5.5")))
end

-- --------------------------------------------------------------------------- std-legendaryos (bootstrap)
if with_std then
  if not STD_URL then cleanup(); die("brak toolchain.std.url w config.yml") end
  log("std-legendaryos (bootstrap, cargo --from-source) -> " .. dests[1])
  local branch = (STD_REF and STD_REF ~= "") and (" --branch " .. q(STD_REF)) or ""
  if not os.execute(("git clone --quiet --depth 1%s %s %s/std"):format(branch, q(STD_URL), q(work))) then
    cleanup(); die("nie mozna pobrac " .. STD_URL)
  end
  -- install.lua z repozytorium std jest samodzielny (nie wymaga biblioteki)
  local root = dests[1]:gsub("/+$", "")
  local destdir = (root ~= "") and (" --destdir " .. q(root)) or ""
  local interp = q(root .. "/usr/bin/lua5.5")
  run(("cd %s/std && %s install.lua --from-source --prefix /usr --lua-version 5.5 --quiet%s"):format(q(work), interp, destdir))
  if root == "" then
    run(interp .. " -e " .. q('local L = require("legendaryos"); print("std-legendaryos " .. L._VERSION .. " / core " .. L.core.version)'))
  end
end

cleanup()
log("ensure-lua55: gotowe")

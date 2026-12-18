#!/usr/bin/env lua5.5
-- LegendaryOS - autologowanie po instalacji przez Anaconde.
--
-- Anaconda nie ma pola "autologowanie", ale ma pole "Wymagaj hasla do tego konta". Gdy je odznaczysz, konto powstaje
-- BEZ hasla (puste pole hasla w /etc/shadow) - i wlasnie takie konto dostaje autologowanie w SDDM:
--   haslo ustawione      -> ekran logowania pyta o haslo,
--   konto bez hasla      -> logowanie automatyczne.
-- Dziala raz (przy pierwszym starcie po instalacji). Pomija sie, gdy:
--   * jest juz konfiguracja autologinu albo skrypt byl uruchomiony (znacznik autologin.done),
--   * LegendaryOS Installer zostawil firstboot.lua (wtedy autologin ustawia legendaryos-firstboot),
--   * nie ma SDDM (edycja serwerowa albo galaz cosmic - cosmic-greeter ma wlasny mechanizm, tu go nie ruszamy).
-- Sesja: /usr/share/legendaryos/session (zapisuje finalize.lua: plasma dla classic, blue-environment dla blue).
-- Zmienne do testow:  LEGENDARY_ROOT=katalog  LEGENDARY_DRY_RUN=1

local ROOT = os.getenv("LEGENDARY_ROOT") or ""
local DRY  = os.getenv("LEGENDARY_DRY_RUN") == "1"

local function log(fmt, ...) io.stdout:write("legendaryos-autologin: ", string.format(fmt, ...), "\n") end
local function exists(path) local f = io.open(path, "r"); if f then f:close(); return true end; return false end

local CONF   = ROOT .. "/etc/sddm.conf.d/20-legendaryos-autologin.conf"
local DONE   = ROOT .. "/var/lib/legendaryos/autologin.done"
local PENDING = ROOT .. "/var/lib/legendaryos/firstboot.lua"

if exists(DONE) then log("juz wykonane"); os.exit(0) end
if exists(PENDING) then log("firstboot.lua czeka na wykonanie - autologin ustawi legendaryos-firstboot"); os.exit(0) end
if not exists(ROOT .. "/usr/share/sddm/themes") and not exists(ROOT .. "/usr/bin/sddm") then
  log("brak SDDM (serwer albo galaz cosmic z cosmic-greeter) - nic do zrobienia"); os.exit(0)
end

-- nazwa sesji graficznej galezi (wayland-sessions/<nazwa>.desktop); domyslnie plasma (obrazy sprzed galezi blue)
local function read_session()
  local f = io.open(ROOT .. "/usr/share/legendaryos/session", "r")
  if not f then return "plasma" end
  local name = (f:read("l") or ""):match("^%s*([%w._-]+)%s*$")
  f:close()
  return name or "plasma"
end

local function mark_done()
  if DRY then return end
  os.execute("mkdir -p '" .. ROOT .. "/var/lib/legendaryos'")
  local f = io.open(DONE, "w"); if f then f:write(os.date("!%Y-%m-%dT%H:%M:%SZ"), "\n"); f:close() end
end

if exists(CONF) then log("autologin jest juz skonfigurowany"); mark_done(); os.exit(0) end

-- /etc/shadow: nazwa -> pole hasla
local shadow = {}
local sf = io.open(ROOT .. "/etc/shadow", "r")
if not sf then log("nie moge odczytac /etc/shadow"); os.exit(1) end
for line in sf:lines() do
  local name, pw = line:match("^([^:]*):([^:]*):")
  if name then shadow[name] = pw end
end
sf:close()

-- zwykle konta: UID 1000..59999, prawdziwa powloka
local candidate
local pf = io.open(ROOT .. "/etc/passwd", "r")
if not pf then log("nie moge odczytac /etc/passwd"); os.exit(1) end
for line in pf:lines() do
  local name, uid, shell = line:match("^([^:]*):[^:]*:(%d+):[^:]*:[^:]*:[^:]*:([^:]*)$")
  uid = tonumber(uid)
  if name and uid and uid >= 1000 and uid < 60000 and not shell:match("nologin$") and not shell:match("/false$") then
    if shadow[name] == "" then candidate = candidate or name end      -- tylko KONTO BEZ HASLA (pusty hasz); "!" i "*" to konto zablokowane
  end
end
pf:close()

if not candidate then
  log("brak konta bez hasla - ekran logowania pozostaje z haslem")
  mark_done(); os.exit(0)
end

local content = "[Autologin]\nUser=" .. candidate .. "\nSession=" .. read_session() .. "\nRelogin=false\n"
if DRY then
  log("[dry-run] zapis %s:\n%s", CONF, content)
else
  os.execute("mkdir -p '" .. ROOT .. "/etc/sddm.conf.d'")
  local f, err = io.open(CONF, "w")
  if not f then io.stderr:write("legendaryos-autologin: BLAD: ", tostring(err), "\n"); os.exit(1) end
  f:write(content); f:close()
  os.execute("chmod 644 '" .. CONF .. "'")
  if os.execute("command -v restorecon >/dev/null 2>&1") == true then
    os.execute("restorecon -R '" .. ROOT .. "/etc/sddm.conf.d' >/dev/null 2>&1")
  end
  mark_done()
end
log("autologin wlaczony dla konta %s (konto bez hasla)", candidate)
os.exit(0)

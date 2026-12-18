#!/usr/bin/env lua5.5
-- LegendaryOS - konfiguracja pierwszego startu.
--
-- Czyta /var/lib/legendaryos/firstboot.lua (zapisany przez LegendaryOS Installer) i ustawia:
-- hostname, locale, uklad klawiatury, strefe czasowa, konto uzytkownika (haslo jako hasz), sudo, SSH, autologin.
-- Po sukcesie usuwa plik z haszem hasla.
--
-- Celowo czysty Lua (bez std-legendaryos): ma dzialac nawet gdyby biblioteka byla uszkodzona.
-- Zmienne do testow:  LEGENDARY_FIRSTBOOT=plik  LEGENDARY_ROOT=katalog  LEGENDARY_DRY_RUN=1

local CFG  = os.getenv("LEGENDARY_FIRSTBOOT") or "/var/lib/legendaryos/firstboot.lua"
local ROOT = os.getenv("LEGENDARY_ROOT") or ""
local DRY  = os.getenv("LEGENDARY_DRY_RUN") == "1"

local function log(fmt, ...) io.stdout:write("legendaryos-firstboot: ", string.format(fmt, ...), "\n") end
local function fail(fmt, ...) io.stderr:write("legendaryos-firstboot: BLAD: ", string.format(fmt, ...), "\n") end

-- Cytowanie argumentu dla /bin/sh. Wartosci i tak przechodza walidacje nizej - to drugi pas bezpieczenstwa.
local function q(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end

local function sh(cmd)
  if DRY then log("[dry-run] %s", cmd); return true end
  local ok = os.execute(cmd)
  return ok == true
end

local function have(cmd)
  return os.execute("command -v " .. q(cmd) .. " >/dev/null 2>&1") == true
end

local function mkdir_p(path) return sh("mkdir -p " .. q(path)) end

local function write_file(path, content, mode)
  local full = ROOT .. path
  local dir = full:match("^(.*)/[^/]*$")
  if dir and dir ~= "" then mkdir_p(dir) end
  if DRY then log("[dry-run] zapis %s:\n%s", full, content); return true end
  local f, err = io.open(full, "w")
  if not f then fail("nie moge zapisac %s: %s", full, tostring(err)); return false end
  f:write(content); f:close()
  if mode then sh("chmod " .. mode .. " " .. q(full)) end
  return true
end

local function restorecon(path)
  if not DRY and have("restorecon") then sh("restorecon -R " .. q(ROOT .. path) .. " >/dev/null 2>&1") end
end

-- ----------------------------------------------------------------------------- wczytanie ustawien

local chunk, err = loadfile(CFG, "t", {})          -- pusta tablica srodowiska: plik nie ma dostepu do zadnych funkcji
if not chunk then
  if err and err:find("No such file", 1, true) then log("brak %s - nic do zrobienia", CFG); os.exit(0) end
  fail("%s", tostring(err)); os.exit(1)
end
local okc, cfg = pcall(chunk)
if not okc or type(cfg) ~= "table" then fail("%s nie zwraca tabeli z ustawieniami", CFG); os.exit(1) end

-- ----------------------------------------------------------------------------- walidacja

local function opt_str(key, pattern, what)
  local v = cfg[key]
  if v == nil or v == "" then return nil end
  if type(v) ~= "string" or not v:match(pattern) then error(("niepoprawne pole %s (%s)"):format(key, what)) end
  return v
end

local okv, verr = pcall(function()
  cfg.user       = opt_str("user",     "^[a-z_][a-z0-9_-]*$", "nazwa uzytkownika")
  if cfg.user and #cfg.user > 32 then error("nazwa uzytkownika dluzsza niz 32 znaki") end
  cfg.hostname   = opt_str("hostname", "^[A-Za-z0-9][A-Za-z0-9.-]*$", "nazwa hosta")
  if cfg.hostname and #cfg.hostname > 63 then error("nazwa hosta dluzsza niz 63 znaki") end
  cfg.locale     = opt_str("locale",   "^[A-Za-z0-9_.@-]+$", "locale")
  cfg.keymap     = opt_str("keymap",   "^[A-Za-z0-9_.-]+$", "uklad klawiatury")
  cfg.timezone   = opt_str("timezone", "^[A-Za-z0-9_+/-]+$", "strefa czasowa")
  if cfg.timezone and cfg.timezone:find("..", 1, true) then error("niepoprawna strefa czasowa") end
  cfg.password_hash = opt_str("password_hash", "^%$6%$[%w%./%$]+$", "haslo (oczekiwany hasz SHA-512 crypt)")
end)
if not okv then
  fail("%s", tostring(verr))
  if not DRY then os.rename(CFG, CFG .. ".failed") end     -- bez petli przy kazdym starcie
  os.exit(1)
end

local errors = 0
local function step(name, fn)
  local ok, e = pcall(fn)
  if ok and e ~= false then log("ok: %s", name) else errors = errors + 1; fail("%s: %s", name, tostring(e)) end
end

-- ----------------------------------------------------------------------------- kroki

if cfg.hostname then step("hostname", function()
  local ok = write_file("/etc/hostname", cfg.hostname .. "\n", "644")
  if have("hostname") then sh("hostname " .. q(cfg.hostname)) end
  restorecon("/etc/hostname")
  return ok
end) end

if cfg.locale then step("locale", function()
  local ok = write_file("/etc/locale.conf", "LANG=" .. cfg.locale .. "\n", "644")
  restorecon("/etc/locale.conf")
  return ok
end) end

if cfg.keymap then step("klawiatura", function()
  local ok = write_file("/etc/vconsole.conf", "KEYMAP=" .. cfg.keymap .. "\n", "644")
  -- Plasma/SDDM biora uklad z konfiguracji X11 (tylko dla prostych nazw ukladow, np. "pl", "us", "de")
  if cfg.keymap:match("^%a%a%a?$") then
    ok = write_file("/etc/X11/xorg.conf.d/00-keyboard.conf",
      'Section "InputClass"\n  Identifier "system-keyboard"\n  MatchIsKeyboard "on"\n  Option "XkbLayout" "' .. cfg.keymap .. '"\nEndSection\n', "644") and ok
  end
  restorecon("/etc/vconsole.conf"); restorecon("/etc/X11")
  return ok
end) end

if cfg.timezone then step("strefa czasowa", function()
  local zone = "/usr/share/zoneinfo/" .. cfg.timezone
  if not DRY and os.execute("test -f " .. q(zone)) ~= true then error("nie ma " .. zone) end
  mkdir_p(ROOT .. "/etc")
  local ok = sh("ln -sf " .. q(zone) .. " " .. q(ROOT .. "/etc/localtime"))
  restorecon("/etc/localtime")
  return ok
end) end

if cfg.user then step("konto " .. cfg.user, function()
  local exists = (not DRY) and os.execute("id -u " .. q(cfg.user) .. " >/dev/null 2>&1") == true
  if not exists then
    local groups = cfg.admin and " -G wheel" or ""
    if not sh("useradd -m -s /bin/zsh" .. groups .. " " .. q(cfg.user)) then error("useradd nie powiodl sie") end
  elseif cfg.admin then
    sh("usermod -aG wheel " .. q(cfg.user))
  end
  if cfg.password_hash then
    -- Hasz idzie przez stdin do chpasswd -e: nie pojawia sie w argumentach procesu.
    if DRY then
      log("[dry-run] chpasswd -e <<< %s:<hasz>", cfg.user)
    else
      local p = io.popen("chpasswd -e", "w")
      if not p then error("nie moge uruchomic chpasswd") end
      p:write(cfg.user, ":", cfg.password_hash, "\n")
      if not p:close() then error("chpasswd nie powiodl sie") end
    end
  else
    log("brak password_hash - konto zostaje bez hasla (zablokowane)")
  end
  return true
end) end

-- SSH: true = wlacz, false = wylacz; nil = nie ruszaj
if cfg.ssh ~= nil then step("ssh", function()
  if cfg.ssh then
    sh("systemctl enable sshd.service")
    sh("systemctl --no-block start sshd.service")       -- --no-block: ta usluga dziala przed multi-user.target
  else
    sh("systemctl disable sshd.service")
  end
  return true
end) end

-- sesja graficzna galezi (zapisuje ja finalize.lua): plasma = classic, blue-environment = blue; domyslnie plasma
local function session_name()
  local f = io.open(ROOT .. "/usr/share/legendaryos/session", "r")
  if not f then return "plasma" end
  local name = (f:read("l") or ""):match("^%s*([%w._-]+)%s*$")
  f:close()
  return name or "plasma"
end

if cfg.autologin and cfg.user then step("autologin", function()
  local has_sddm = DRY or os.execute("test -d /usr/share/sddm") == true
  if not has_sddm then log("brak SDDM (serwer albo galaz cosmic z cosmic-greeter) - pomijam autologin"); return true end
  local ok = write_file("/etc/sddm.conf.d/20-legendaryos-autologin.conf",
    "[Autologin]\nUser=" .. cfg.user .. "\nSession=" .. session_name() .. "\nRelogin=false\n", "644")
  restorecon("/etc/sddm.conf.d")
  return ok
end) end

-- ----------------------------------------------------------------------------- sprzatanie

if errors == 0 then
  if not DRY then
    write_file("/var/lib/legendaryos/firstboot.done", os.date("!%Y-%m-%dT%H:%M:%SZ") .. "\n", "600")
    os.remove(CFG)                         -- razem z haszem hasla
  end
  log("gotowe")
  os.exit(0)
else
  fail("%d krokow nie powiodlo sie - zostawiam %s do ponownej proby", errors, CFG)
  os.exit(1)
end

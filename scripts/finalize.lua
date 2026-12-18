#!/usr/bin/env lua5.5
-- Koncowa konfiguracja obrazu: tozsamosc systemu, uslugi, cache'e, kontrole, sprzatanie.
-- Nazwa, wersja, wydanie, numeracja i uslugi pochodza z config.yml; wartosci edycji nadpisuje by_branch.<galaz>
-- (classic / blue / cosmic maja inne uslugi i kontrole), a menedzer logowania i sesja - sekcja branches.
--   finalize.lua <edycja> <galaz>        (BUILD_ID z ENV, opcjonalnie)
local HERE = arg[0]:match("^(.*)/[^/]*$") or "."
package.path = HERE .. "/?.lua;" .. package.path
local lib = require("lib")
local L, log, warn, die = lib.L, lib.log, lib.warn, lib.die

L.main(function(args)
  local EDITION, BRANCH = args[1], args[2]
  if not (EDITION and BRANCH) then die("uzycie: finalize.lua <edycja> <galaz>") end
  local BUILD_ID = L.env.get("BUILD_ID", "local")
  local cfg = lib.config()
  local sys, ed = cfg.system, lib.edition(cfg, EDITION, BRANCH)

  -- ------------------------------------------------------------------------- tozsamosc
  -- bootc-image-builder sklada nazwe dystrybucji z ID + VERSION_ID (np. "fedora-45") i szuka jej w swoich definicjach.
  -- Dlatego ID i VERSION_ID MUSZA zostac Fedory (system.id = fedora); tozsamosc LegendaryOS to NAME, PRETTY_NAME,
  -- VARIANT_ID i LEGENDARYOS_* (w tym LEGENDARYOS_VERSION). Gdy system.id jest inne niz fedora, dopisujemy ID_LIKE=fedora.
  local OSR = "/usr/lib/os-release"
  if not L.fs.is_file(OSR) then die("brak %s", OSR) end

  local drop = { "NAME", "PRETTY_NAME", "ID", "ID_LIKE", "VARIANT", "VARIANT_ID", "HOME_URL", "BUILD_ID", "VERSION_CODENAME" }
  local kept, fed_id = {}, ""
  for _, line in ipairs(L.fs.read_lines(OSR)) do
    local key, val = line:match("^([A-Z_]+)=(.*)$")
    local skip = false
    if key then
      if key == "VERSION_ID" then fed_id = val:gsub('^"(.*)"$', "%1") end
      if key:match("^LEGENDARYOS_") then skip = true end
      for _, d in ipairs(drop) do if key == d then skip = true end end
    end
    if not skip then kept[#kept + 1] = line end
  end

  local full = lib.fmt(sys.version_format or "{version}+{build}", {
    version = sys.version, release = sys.release, build = BUILD_ID,
  })
  local function v(s) return '"' .. tostring(s):gsub('(["\\$`])', "\\%1") .. '"' end
  -- Edycje bez srodowiska graficznego (for-servers: editions.<edycja>.branchless w config.yml) nie maja galezi:
  -- jeden obraz, bez galezi (classic / blue / cosmic) w os-release.
  local branchless = lib.branchless(ed)
  local binfo = branchless and {} or lib.branch_info(cfg, BRANCH)
  local pretty = branchless and ("%s %s - %s"):format(sys.name, sys.version, EDITION)
                             or ("%s %s - %s, %s"):format(sys.name, sys.version, EDITION, BRANCH)
  local add = {
    "NAME=" .. v(sys.name),
    "PRETTY_NAME=" .. v(pretty),
    "ID=" .. sys.id,
    "VARIANT=" .. v(EDITION),
    "VARIANT_ID=" .. v(branchless and EDITION or (EDITION .. "-" .. BRANCH)),
    "HOME_URL=" .. v(sys.home_url),
    "BUILD_ID=" .. v(BUILD_ID),
    "LEGENDARYOS_VERSION=" .. v(sys.version),
    "LEGENDARYOS_FULL_VERSION=" .. v(full),
    "LEGENDARYOS_RELEASE=" .. v(sys.release),
    "LEGENDARYOS_NUMBERING=" .. v(sys.numbering),
    "LEGENDARYOS_EDITION=" .. v(EDITION),
    "LEGENDARYOS_BRANCH=" .. v(branchless and "none" or BRANCH),
    "LEGENDARYOS_DESKTOP=" .. v(branchless and "none" or (binfo.title or BRANCH)),
    "LEGENDARYOS_FEDORA_BASE=" .. v(fed_id),
  }
  if sys.id ~= "fedora" then
    warn("system.id=%s: bootc-image-builder zna tylko fedora/centos/rhel i nie zbuduje ISO z takim ID", sys.id)
    table.insert(add, 3, 'ID_LIKE="fedora"')
  end
  for _, l in ipairs(add) do kept[#kept + 1] = l end
  L.fs.write(OSR, table.concat(kept, "\n") .. "\n")
  log("os-release: %s %s (%s), %s/%s, baza Fedora %s", sys.name, sys.version, sys.release, EDITION, branchless and "-" or BRANCH, fed_id)

  -- ------------------------------------------------------------------------- domyslny motyw Plasmy (PxDE)
  -- Plasma NIE czyta /etc/xdg/kdedefaults (tam instaluje sie PxDE): startplasma generuje ~/.config/kdedefaults
  -- z motywu wskazanego przez [KDE] LookAndFeelPackage w kdeglobals. Fedora wskazuje tam wlasny motyw
  -- (/usr/share/kde-settings/.../kdeglobals, przed /etc/xdg), wiec ustawiamy PxDE w obu miejscach.
  local LNF = "org.legendaryos.pxde"
  if L.fs.is_dir("/usr/share/plasma/look-and-feel/" .. LNF) then
    local function ini_set(path, group, key, value)
      local lines = L.fs.is_file(path) and L.fs.read_lines(path) or {}
      local out, inside, done = {}, false, false
      for _, line in ipairs(lines) do
        local g = line:match("^%[(.*)%]%s*$")
        if g then
          if inside and not done then out[#out + 1] = key .. "=" .. value; done = true end
          inside = (g == group)
        end
        local k = line:match("^([^=%[]+)")
        if inside and not g and k and L.text.trim(k) == key then
          if not done then out[#out + 1] = key .. "=" .. value; done = true end
        else
          out[#out + 1] = line
        end
      end
      if not done then
        if not inside then out[#out + 1] = "[" .. group .. "]" end
        out[#out + 1] = key .. "=" .. value
      end
      lib.write(path, table.concat(out, "\n") .. "\n", "644")
    end

    local targets = { "/etc/xdg/kdeglobals" }
    if L.fs.is_dir("/usr/share/kde-settings") then
      local found = L.capture({ "find", "-L", "/usr/share/kde-settings", "-name", "kdeglobals", "-type", "f" }, { check = false })
      for p in tostring(found):gmatch("[^\n]+") do targets[#targets + 1] = p end
    end
    for _, p in ipairs(targets) do
      ini_set(p, "KDE", "LookAndFeelPackage", LNF)
      if lib.have("wezterm") then
        ini_set(p, "General", "TerminalApplication", "legendaryos-terminal")
        ini_set(p, "General", "TerminalService", "legendaryos-terminal.desktop")
      end
      log("PxDE jako domyslny motyw: %s", p)
    end
  end

  -- sesja graficzna galezi (dla autologin.lua / firstboot.lua: SDDM potrzebuje nazwy pliku sesji, nie tylko "plasma")
  if not branchless and binfo.session then
    lib.write("/usr/share/legendaryos/session", binfo.session .. "\n", "644")
    log("sesja galezi %s: %s (menedzer logowania: %s)", BRANCH, binfo.session, tostring(binfo.display_manager))
  end

  -- bity wykonywalne gina np. przy wgrywaniu plikow przez strone GitHuba - ustawiamy je jawnie
  for _, f in ipairs({ "/usr/libexec/legendaryos/hackeros-tool", "/usr/libexec/legendaryos/apply-pxde",
                       "/usr/libexec/legendaryos/motd", "/usr/bin/legendaryos-login" }) do
    if L.fs.is_file(f) then L.fs.chmod(f, "755") end
  end

  -- Telefony nie maja narzedzi HackerOS (/usr/share/HackerOS): rootfs/common jest wspolny, wiec sprzatamy tu.
  local with_tools = EDITION ~= "for-phones"
  if not with_tools then
    for _, f in ipairs({ "/usr/libexec/legendaryos/hackeros-tool",
                         "/usr/lib/systemd/system/run-hackeros-tools.mount",
                         "/usr/lib/systemd/system/run-hackeros-tools.automount" }) do
      L.fs.rm_f(f)
    end
    L.fs.rm_rf("/usr/share/HackerOS")
    L.fs.rm_rf("/usr/lib/HackerOS")
  end

  -- ------------------------------------------------------------------------- uslugi
  local function enable(...)
    local cmd = { "systemctl", "enable", ... }
    if not lib.try_run(cmd) then warn("nie udalo sie wlaczyc: %s", table.concat({ ... }, " ")) end
  end
  enable("legendaryos-firstboot.service")
  if with_tools then enable("run-hackeros-tools.automount") end   -- narzedzia HackerOS (desktop, serwer)
  enable("legendaryos-autologin.service")       -- autologin dla konta bez hasla z Anacondy (sam sie pomija bez SDDM)
  for _, unit in ipairs(ed.services.enable or {}) do enable(unit) end
  for _, unit in ipairs(ed.services.try_enable or {}) do
    lib.try_run({ "systemctl", "enable", unit }, { quiet = true })
  end
  if ed.services.default_target then L.run({ "systemctl", "set-default", ed.services.default_target }) end

  local bu = ed.bootstrap_user
  if bu and not lib.try_run({ "id", bu.name }, { quiet = true }) then
    L.run({ "useradd", "-m", "-s", bu.shell or "/bin/zsh", "-G", bu.groups or "wheel", bu.name })
    L.run({ "chpasswd" }, { input = bu.name .. ":" .. bu.password .. "\n" })      -- haslo przez stdin, nie przez argv
    L.run({ "chage", "-d", "0", bu.name })
    log("konto startowe: %s / %s (system zazada zmiany hasla przy pierwszym logowaniu)", bu.name, bu.password)
  end

  -- ------------------------------------------------------------------------- cache'e (tylko gdy dany komponent jest w obrazie)
  if L.fs.is_dir("/usr/share/fonts/pxde") then lib.try_run({ "fc-cache", "-f", "/usr/share/fonts" }, { quiet = true }) end
  if L.fs.is_dir("/usr/share/icons/hicolor") and lib.have("gtk-update-icon-cache") then
    lib.try_run({ "gtk-update-icon-cache", "-f", "-t", "/usr/share/icons/hicolor" }, { quiet = true })
  end
  if lib.have("update-desktop-database") then
    lib.try_run({ "update-desktop-database", "/usr/share/applications" }, { quiet = true })
  end

  -- ------------------------------------------------------------------------- kontrole: to ma byc w obrazie / tego ma nie byc
  for _, cmd in ipairs(ed.require_commands or {}) do
    if not lib.have(cmd) then die("brak %s w obrazie", cmd) end
  end
  -- pakiety wymagane w obrazie (np. cosmic: cosmic-session, cosmic-greeter...) i menedzer logowania galezi
  for _, pkg in ipairs(ed.require_packages or {}) do
    if not lib.rpm_installed(pkg) then die("brak pakietu %s w obrazie (edycja %s, galaz %s)", pkg, EDITION, BRANCH) end
  end
  if not branchless and binfo.display_manager and ed.services and ed.services.default_target == "graphical.target"
     and not lib.rpm_installed(binfo.display_manager) then
    die("brak menedzera logowania %s w obrazie (galaz %s)", binfo.display_manager, BRANCH)
  end
  for _, p in ipairs(ed.require_paths or {}) do
    if not L.fs.exists(p) then die("brak %s w obrazie (edycja %s, galaz %s)", p, EDITION, BRANCH) end
  end
  for _, p in ipairs(ed.warn_paths or {}) do
    if not L.fs.exists(p) then warn("brak %s", p) end
  end
  if not lib.have("lua5.5") then die("brak lua5.5 w obrazie") end
  if EDITION ~= "for-phones" and not L.fs.is_file("/usr/share/HackerOS/hackeros-tools.squashfs") then
    die("brak obrazu narzedzi HackerOS w /usr/share/HackerOS")
  end
  if EDITION == "for-phones" and L.fs.exists("/usr/share/HackerOS") then die("telefon nie moze miec /usr/share/HackerOS") end
  log("std-legendaryos %s laduje sie pod %s", L._VERSION, _VERSION)
  for _, p in ipairs({ "dolphin", "konsole" }) do
    if lib.rpm_installed(p) then warn("w obrazie jest %s (powinien byc zastapiony przez aplikacje LegendaryOS)", p) end
  end

  -- ------------------------------------------------------------------------- sprzatanie
  lib.try_run({ "dnf", "clean", "all" })
  -- /run musi byc pusty w obrazie (bootc container lint: nonempty-run-tmp)
  for _, dir in ipairs({ "/var/cache", "/var/log", "/var/tmp", "/tmp", "/run" }) do
    if L.fs.is_dir(dir) then
      for _, p in ipairs(L.fs.ls(dir, { all = true, full = true })) do pcall(L.fs.rm_rf, p) end
    end
  end
  log("finalize: gotowe")
  return 0
end)

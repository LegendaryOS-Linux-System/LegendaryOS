#!/usr/bin/env lua5.5
-- Instaluje pakiety RPM dla edycji/galezi z packages/*.txt. Listy, wykluczenia i powloka zastepcza: config.yml
-- (wartosci edycji nadpisuje editions.<edycja>.by_branch.<galaz>). Linia "@grupa" = grupa dnf (np. @cosmic-desktop-environment).
--   install-packages.lua <for-desktops|for-servers|for-phones> <classic|blue|cosmic|none>
local HERE = arg[0]:match("^(.*)/[^/]*$") or "."
package.path = HERE .. "/?.lua;" .. package.path
local lib = require("lib")
local L, log, warn, die = lib.L, lib.log, lib.warn, lib.die

L.main(function(args)
  local EDITION, BRANCH = args[1], args[2]
  if not (EDITION and BRANCH) then die("uzycie: install-packages.lua <edycja> <galaz>") end
  local cfg = lib.config()
  local ed = lib.edition(cfg, EDITION, BRANCH)
  local pkgdir = lib.ROOT .. "/packages"

  local req, opt = {}, {}
  for _, tmpl in ipairs(ed.package_lists or {}) do
    local name = lib.fmt(tmpl, { branch = BRANCH })
    local f = ("%s/%s.txt"):format(pkgdir, name)
    if not L.fs.is_file(f) then
      die("brak listy pakietow packages/%s.txt - galaz '%s' dla edycji '%s' nie jest jeszcze skonfigurowana", name, BRANCH, EDITION)
    end
    for _, pkg in ipairs(lib.strip_list(f)) do
      if pkg:sub(1, 1) == "?" then opt[#opt + 1] = pkg:sub(2) else req[#req + 1] = pkg end
    end
  end

  -- Zastepowane przez aplikacje LegendaryOS - nie moga wpasc do obrazu nawet jako zaleznosc opcjonalna.
  local exclude = {}
  for _, p in ipairs(cfg.packages.exclude or {}) do exclude[#exclude + 1] = p end
  for _, p in ipairs(ed.extra_exclude or {}) do exclude[#exclude + 1] = p end
  local excl = "--exclude=" .. table.concat(exclude, ",")

  local function dnf_install(list, skip_unavailable)
    -- dnf5: --skip-unavailable to opcja polecenia "install", musi stac PO nim (przed nim: "Unknown argument").
    local cmd = { "dnf", "-y", excl, "install" }
    if skip_unavailable then cmd[#cmd + 1] = "--skip-unavailable" end
    for _, p in ipairs(list) do cmd[#cmd + 1] = p end
    L.run(cmd)
  end

  log("pakiety wymagane (%d): %s", #req, table.concat(req, " "))
  dnf_install(req, false)
  if #opt > 0 then
    log("pakiety opcjonalne (%d): %s", #opt, table.concat(opt, " "))
    dnf_install(opt, true)
  end

  -- Telefon (galaz classic): bez plasma-mobile uzywamy zwyklego Plasma Desktop, zeby obraz mial jakas powloke.
  -- Galaz blue ma wlasny interfejs dotykowy Blue Environment i powloki KDE nie potrzebuje (phone_fallback_shell: false).
  if EDITION == "for-phones" and lib.truthy(ed.phone_fallback_shell, true) and not lib.rpm_installed("plasma-mobile") then
    warn("plasma-mobile nie ma w repozytoriach - instaluje plasma-desktop jako powloke zastepcza")
    dnf_install(cfg.packages.phone_fallback_shell, false)
  end

  -- Obraz desktopowy: terminal to WezTerm (z Copr), konfiguracja przychodzi z LegendaryOS-Terminal.
  -- Galaz cosmic go nie instaluje (install_wezterm: false) - ma wlasny cosmic-term.
  if EDITION == "for-desktops" and lib.truthy(ed.install_wezterm, true) then
    L.run({ arg[-1] or "lua5.5", HERE .. "/install-wezterm.lua" })
  end

  for _, p in ipairs(exclude) do
    if lib.rpm_installed(p) then
      warn("pakiet %s jest w obrazie (jako zaleznosc?) - sprawdz, co go wciaga: dnf repoquery --installed --whatrequires %s", p, p)
    end
  end
  return 0
end)

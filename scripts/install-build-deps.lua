#!/usr/bin/env lua5.5
-- Instaluje pakiety potrzebne TYLKO do zbudowania komponentow wybranej edycji/galezi (etap "components" w Containerfile;
-- do obrazu koncowego nie trafiaja). Lista: pole build_deps / build_deps_optional komponentu w config.yml.
--   install-build-deps.lua <for-desktops|for-servers|for-phones> <classic|blue|cosmic|none>
-- Dzieki temu np. Node.js i biblioteki WebKitGTK (Blue Environment) nie wydluzaja budowy galezi classic / cosmic / serwera.
local HERE = arg[0]:match("^(.*)/[^/]*$") or "."
package.path = HERE .. "/?.lua;" .. package.path
local lib = require("lib")
local L, log, warn, die = lib.L, lib.log, lib.warn, lib.die

L.main(function(args)
  local EDITION, BRANCH = args[1], args[2]
  if not (EDITION and BRANCH) then die("uzycie: install-build-deps.lua <edycja> <galaz>") end
  local cfg = lib.config()
  lib.edition(cfg, EDITION, BRANCH)

  local req, opt, seen = {}, {}, {}
  local function add(list, pkg)
    if not seen[pkg] then
      seen[pkg] = true
      list[#list + 1] = pkg
    end
  end
  for _, c in ipairs(cfg.components) do
    if lib.matches(c.editions, EDITION) and lib.matches(c.branches, BRANCH) then
      for _, p in ipairs(c.build_deps or {}) do add(req, p) end
      for _, p in ipairs(c.build_deps_optional or {}) do add(opt, p) end
    end
  end

  if #req == 0 and #opt == 0 then
    log("zaleznosci budowy: brak dodatkowych dla %s / %s", EDITION, BRANCH)
    return 0
  end

  local function dnf_install(list, skip_unavailable)
    local cmd = { "dnf", "-y", "install" }
    if skip_unavailable then cmd[#cmd + 1] = "--skip-unavailable" end
    for _, p in ipairs(list) do cmd[#cmd + 1] = p end
    L.run(cmd)
  end

  if #req > 0 then
    log("zaleznosci budowy (%d): %s", #req, table.concat(req, " "))
    dnf_install(req, false)
  end
  if #opt > 0 then
    log("zaleznosci budowy opcjonalne (%d): %s", #opt, table.concat(opt, " "))
    dnf_install(opt, true)
  end
  lib.try_run({ "dnf", "clean", "all" }, { quiet = true })
  return 0
end)

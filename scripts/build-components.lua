#!/usr/bin/env lua5.5
-- Buduje wszystkie komponenty z config.yml dla danej edycji i galezi.
--   build-components.lua <for-desktops|for-servers|for-phones> <classic|blue|cosmic|none> <DESTDIR>
-- Zmienne: ALLOW_COMPONENT_FAILURE=1 (opcjonalny komponent z kodem, ktory sie nie buduje, jest pomijany).
local HERE = arg[0]:match("^(.*)/[^/]*$") or "."
package.path = HERE .. "/?.lua;" .. package.path
local lib = require("lib")
local L, log, warn, die = lib.L, lib.log, lib.warn, lib.die

local EMPTY = 10

L.main(function(args)
  local EDITION, BRANCH, DEST = args[1], args[2], args[3]
  if not (EDITION and BRANCH and DEST) then
    die("uzycie: build-components.lua <edycja> <galaz> <DESTDIR>")
  end
  local cfg = lib.config()
  lib.edition(cfg, EDITION, BRANCH)      -- sprawdza tez, czy edycja ma taka galaz
  local allow = L.env.get("ALLOW_COMPONENT_FAILURE", "0") == "1"

  local share = DEST .. "/usr/share/legendaryos"
  L.fs.mkdir_p(share)
  local skipped_file = share .. "/skipped-components"
  L.fs.write(skipped_file, "")
  local skipped = {}

  local interp = arg[-1] or "lua5.5"
  for _, c in ipairs(cfg.components) do
    if lib.matches(c.editions, EDITION) and lib.matches(c.branches, BRANCH) then
      local r = L.run({ interp, HERE .. "/build-component.lua", c.name, DEST, EDITION, BRANCH }, { check = false })
      local optional = c.mode == "optional"
      if r.code == 0 then
        -- ok
      elseif r.code == EMPTY and optional then
        skipped[#skipped + 1] = c.name .. " (pusty / niegotowy)"
      elseif optional and allow then
        warn("[%s] budowa nie powiodla sie (kod %d) - pomijam, bo ALLOW_COMPONENT_FAILURE=1", c.name, r.code)
        skipped[#skipped + 1] = ("%s (blad budowy, kod %d)"):format(c.name, r.code)
      else
        die("[%s] komponent nie zbudowal sie (kod %d)", c.name, r.code)
      end
    end
  end

  L.fs.write(skipped_file, #skipped > 0 and (table.concat(skipped, "\n") .. "\n") or "")
  -- konfiguracja budowy trafia do obrazu (/usr/share/legendaryos/config.yml)
  lib.install(cfg._path, share .. "/config.yml", "644")

  log("pominiete komponenty:")
  if #skipped > 0 then
    for _, s in ipairs(skipped) do print("    - " .. s) end
  else
    print("    (brak)")
  end
end)

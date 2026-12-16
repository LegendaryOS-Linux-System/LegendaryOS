#!/usr/bin/env lua5.5
-- Instaluje toolchain H# (h#/hsharp, bit, hackerc) + biblioteke standardowa H#. Lista narzedzi i wersje: config.yml (toolchain).
-- Ten sam przeplyw co w workflow LegendaryOS-Builder. Uzywane tylko w etapie "toolchain" (nie trafia do obrazu).
-- Z# (potrzebny tylko dla `legendary`): adresy podaje wlasciciel repozytorium w ZZC_URL / ZSI_URL.
local HERE = arg[0]:match("^(.*)/[^/]*$") or "."
package.path = HERE .. "/?.lua;" .. package.path
local lib = require("lib")
local L, log, warn, die = lib.L, lib.log, lib.warn, lib.die

L.main(function()
  local cfg = lib.config()
  local tc = cfg.toolchain
  local org = tc.hackeros_org

  local function dl(url, dest)
    local ok, err = pcall(L.http.download, url, dest, { retries = 3, retry_delay = 2 })
    if not ok then die("nie udalo sie pobrac %s: %s", url, L.errors.format(err)) end
  end

  log("pobieram %s", (function()
    local names = {}
    for _, t in ipairs(tc.tools) do names[#names + 1] = ("%s (%s)"):format(t.name, t.version or "latest") end
    return table.concat(names, ", ")
  end)())

  L.fs.with_tempdir(function(tmp)
    for _, t in ipairs(tc.tools) do
      local v = t.version or "latest"
      local url = v == "latest"
        and ("%s/%s/releases/latest/download/%s"):format(org, t.repo, t.asset)
        or  ("%s/%s/releases/download/%s/%s"):format(org, t.repo, v, t.asset)
      local tmpfile = tmp .. "/" .. t.asset
      dl(url, tmpfile)
      lib.install(tmpfile, "/usr/local/bin/" .. t.install_as, "755")
      for _, alias in ipairs(t.aliases or {}) do
        local link = "/usr/local/bin/" .. alias
        L.fs.rm_f(link)
        L.fs.symlink("/usr/local/bin/" .. t.install_as, link)
      end
    end

    local hs = tc.hsharp_std
    log("biblioteka standardowa H# -> %s", hs.target)
    L.run({ "git", "clone", "--quiet", "--depth", "1", ("%s/%s.git"):format(org, hs.repo), tmp .. "/H-Sharp" })
    L.fs.mkdir_p(L.path.dirname(hs.target))
    L.fs.rm_rf(hs.target)
    L.fs.cp_r(tmp .. "/H-Sharp/" .. hs.dir, hs.target)
  end)

  for _, t in ipairs(tc.tools) do
    lib.try_run({ t.install_as, "--version" })        -- tylko informacyjnie
  end

  if L.env.get("ZZC_URL", "") ~= "" then
    dl(L.env.get("ZZC_URL"), "/usr/local/bin/zzc"); L.fs.chmod("/usr/local/bin/zzc", "755"); log("zzc zainstalowany")
  end
  if L.env.get("ZSI_URL", "") ~= "" then
    dl(L.env.get("ZSI_URL"), "/usr/local/bin/zsi"); L.fs.chmod("/usr/local/bin/zsi", "755"); log("zsi zainstalowany")
  end
  return 0
end)

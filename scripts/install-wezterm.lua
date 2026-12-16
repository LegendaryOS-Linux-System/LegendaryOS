#!/usr/bin/env lua5.5
-- WezTerm (terminal LegendaryOS) - Copr z config.yml (packages.wezterm.copr); gdy brak chroota dla tej Fedory,
-- probuje starszej / rawhide.
local HERE = arg[0]:match("^(.*)/[^/]*$") or "."
package.path = HERE .. "/?.lua;" .. package.path
local lib = require("lib")
local L, log, warn, die = lib.L, lib.log, lib.warn, lib.die

L.main(function()
  local cfg = lib.config()
  local copr = cfg.packages.wezterm.copr            -- np. wezfurlong/wezterm-nightly
  local owner, project = copr:match("^([^/]+)/(.+)$")
  if not owner then die("config.yml: packages.wezterm.copr ma miec postac wlasciciel/projekt") end
  local repo_file = "/etc/yum.repos.d/wezterm-copr.repo"

  -- L.capture zwraca wiele wartosci - nawias ucina je do pierwszej (inaczej druga trafia do tonumber jako podstawa)
  local ver = tonumber((tostring((L.capture({ "rpm", "-E", "%fedora" }))):match("%d+")))
  if not ver then die("nie moge ustalic wersji Fedory (rpm -E %%fedora)") end
  local candidates = { tostring(ver), tostring(ver - 1), "rawhide" }
  for _, rel in ipairs(candidates) do
    local url = ("https://copr.fedorainfracloud.org/coprs/%s/%s/repo/fedora-%s/%s-%s-fedora-%s.repo")
      :format(owner, project, rel, owner, project, rel)
    local ok = lib.try_run({ "curl", "-fsSL", "--retry", "3", "-o", repo_file, url })
      and lib.try_run({ "dnf", "-y", "install", "wezterm" })
    L.fs.rm_f(repo_file)                              -- obraz nie ma zostawiac zewnetrznych repo
    if ok then
      log("WezTerm zainstalowany (Copr, chroot fedora-%s): %s", rel, (L.capture({ "rpm", "-q", "wezterm" })))
      return 0
    end
    warn("WezTerm: chroot fedora-%s niedostepny, probuje nastepnego", rel)
  end
  -- ostatnia deska ratunku: ewentualny pakiet w samej Fedorze
  if lib.try_run({ "dnf", "-y", "install", "wezterm" }) then return 0 end
  die("nie udalo sie zainstalowac WezTerm - bez niego obraz nie ma terminala (LegendaryOS Terminal = konfiguracja WezTerm)")
end)

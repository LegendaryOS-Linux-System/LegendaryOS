#!/usr/bin/env lua5.5
-- zsh + Oh My Zsh jako jedyna powloka uzytkownika (konfiguracja identyczna jak w HackerOS:
-- ~/.zshrc i ~/.p10k.zsh z rootfs/common/etc/skel, motyw powerlevel10k, wtyczki git /
-- zsh-autosuggestions / zsh-syntax-highlighting).
--   install-zsh.lua            (uruchamiane w obrazie po skopiowaniu rootfs, przed finalize.lua)
-- bash zostaje w systemie WYLACZNIE jako /bin/sh (rpm, dnf, systemd i dracut tego wymagaja) - nie jest
-- powloka logowania, nie ma plikow ~/.bash*, ani bash-completion.
local HERE = arg[0]:match("^(.*)/[^/]*$") or "."
package.path = HERE .. "/?.lua;" .. package.path
local lib = require("lib")
local L, log, warn, die = lib.L, lib.log, lib.warn, lib.die

local SKEL = "/etc/skel"
local OMZ = SKEL .. "/.oh-my-zsh"
local CUSTOM = OMZ .. "/custom"

local function clone(url, dest)
  if L.fs.is_dir(dest) then L.fs.rm_rf(dest) end
  if not lib.try_run({ "git", "clone", "--depth", "1", "--quiet", url, dest }) then
    die("nie mozna sklonowac %s", url)
  end
  L.fs.rm_rf(dest .. "/.git")          -- w /etc/skel nie potrzebujemy historii (i nie mnozymy .git per uzytkownik)
end

L.main(function()
  if not lib.have("zsh") then die("brak zsh w obrazie (packages/common.txt)") end
  if not L.fs.is_file(SKEL .. "/.zshrc") then die("brak %s/.zshrc (rootfs/common/etc/skel)", SKEL) end

  clone("https://github.com/ohmyzsh/ohmyzsh.git", OMZ)
  clone("https://github.com/romkatv/powerlevel10k.git", CUSTOM .. "/themes/powerlevel10k")
  clone("https://github.com/zsh-users/zsh-autosuggestions.git", CUSTOM .. "/plugins/zsh-autosuggestions")
  clone("https://github.com/zsh-users/zsh-syntax-highlighting.git", CUSTOM .. "/plugins/zsh-syntax-highlighting")
  log("Oh My Zsh + powerlevel10k + wtyczki -> %s", OMZ)

  -- gitstatusd (szybki status git w prompcie) pobieramy teraz do katalogu motywu - inaczej powerlevel10k
  -- sciaga go przy pierwszym otwarciu terminala kazdego uzytkownika (a bez sieci robi to w kolko).
  local gs = CUSTOM .. "/themes/powerlevel10k/gitstatus"
  if not lib.try_run({ "sh", gs .. "/install", "-f" }, { env = { GITSTATUS_CACHE_DIR = gs .. "/usrbin" } }) then
    warn("nie udalo sie pobrac gitstatusd - powerlevel10k sprobuje przy pierwszym uruchomieniu")
  end

  -- domyslna powloka nowych kont (useradd, instalator, firstboot) = zsh
  local f = "/etc/default/useradd"
  local txt = L.fs.is_file(f) and L.fs.read(f) or ""
  local n
  txt, n = txt:gsub("(^SHELL=)[^\n]*", "%1/bin/zsh")
  if n == 0 then txt, n = txt:gsub("(\nSHELL=)[^\n]*", "%1/bin/zsh") end
  if n == 0 then
    if txt ~= "" and txt:sub(-1) ~= "\n" then txt = txt .. "\n" end
    txt = txt .. "SHELL=/bin/zsh\n"
  end
  L.fs.write(f, txt)

  -- root tez na zsh
  lib.try_run({ "usermod", "-s", "/bin/zsh", "root" })

  -- bez plikow bash w szkielecie konta
  for _, n in ipairs({ ".bashrc", ".bash_profile", ".bash_logout" }) do
    lib.try_run({ "rm", "-f", SKEL .. "/" .. n }, { quiet = true })
  end
  log("zsh ustawiony jako domyslna powloka (nowe konta + root), pliki ~/.bash* usuniete ze szkieletu")
  return 0
end)

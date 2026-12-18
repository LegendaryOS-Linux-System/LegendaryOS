#!/usr/bin/env lua5.5
-- Pakuje narzedzia HackerOS do <DESTDIR>/usr/share/HackerOS/hackeros-tools.squashfs i tworzy wrappery w /usr/bin.
--   build-hackeros-tools.lua <DESTDIR>
-- Lista narzedzi: config.yml (hackeros_tools). Wersje: manifest.hk z repozytorium HackerOS.
local HERE = arg[0]:match("^(.*)/[^/]*$") or "."
package.path = HERE .. "/?.lua;" .. package.path
local lib = require("lib")
local L, log, warn, die = lib.L, lib.log, lib.warn, lib.die

local IMAGE = "/usr/share/HackerOS/hackeros-tools.squashfs"
local ARCH = "x86_64"                                   -- wydania HackerOS sa tylko dla x86_64

local function fetch(url, dest)
  return lib.try_run({ "curl", "-fsSL", "--retry", "3", "--retry-delay", "2", "-o", dest, url })
end

-- linie `-> klucz => wartosc` (manifest.hk, Bytes.hk, Bit.hk); klucz moze byc w cudzyslowie
local function parse_hk(path)
  local res = {}
  for _, line in ipairs(L.fs.read_lines(path)) do
    local k, v = line:match('^%->%s*(.-)%s*=>%s*(.-)%s*$')
    if k and v ~= "" then
      k = k:gsub('^"(.*)"$', "%1")
      if res[k] == nil then res[k] = (v:gsub('^"(.*)"$', "%1")) end
    end
  end
  return res
end

-- Tagi wydan bywaja skrocone (wersja 0.1.0 -> tag v0.1): sprawdzamy kolejne warianty.
local function tag_candidates(version)
  local res, seen = {}, {}
  local v = version:gsub("^v", "")
  while true do
    for _, tag in ipairs({ "v" .. v, v }) do
      if not seen[tag] then seen[tag] = true; res[#res + 1] = tag end
    end
    local shorter = v:match("^(.*%..*)%.0$")          -- 0.1.0 -> 0.1 (ale nie 1.0 -> 1)
    if not shorter then break end
    v = shorter
  end
  if not version:match("^v?%d") then res = { version } end   -- np. snapshot-2026-08-07
  return res
end

L.main(function(args)
  local DEST = args[1]
  if not DEST then die("uzycie: build-hackeros-tools.lua <DESTDIR>") end
  local cfg = lib.config()
  local hk = cfg.hackeros_tools
  if type(hk) ~= "table" then die("config.yml: brak sekcji hackeros_tools") end
  local org = cfg.toolchain.hackeros_org
  if not lib.have("mksquashfs") then die("brak mksquashfs (pakiet squashfs-tools)") end

  L.fs.with_tempdir(function(tmp)
    local root = tmp .. "/root"
    L.fs.mkdir_p(root .. "/bin")

    local manifest_file = tmp .. "/manifest.hk"
    if not fetch(hk.manifest_url, manifest_file) then die("nie moge pobrac %s", hk.manifest_url) end
    local manifest = parse_hk(manifest_file)

    local versions, wrappers, tags = {}, {}, {}
    for i, t in ipairs(hk.tools) do
      -- 1. wersja: manifest.hk, a gdy narzedzia tam nie ma - plik projektu (version_url)
      local version, source = t.manifest_key and manifest[t.manifest_key], "manifest.hk"
      if not version then
        if not t.version_url then die("[%s] brak '%s' w manifest.hk", t.name, tostring(t.manifest_key)) end
        local f = ("%s/version-%d.hk"):format(tmp, i)
        if not fetch(t.version_url, f) then die("[%s] nie moge pobrac %s", t.name, t.version_url) end
        version, source = parse_hk(f).version, t.version_url
        if not version then die("[%s] brak pola version w %s", t.name, t.version_url) end
      end

      -- 2. pobranie binarki z wydania
      local out, tag = root .. "/bin/" .. t.name, nil
      for _, c in ipairs(tag_candidates(version)) do
        if fetch(("%s/%s/releases/download/%s/%s"):format(org, t.repo, c, t.asset or t.name), out) then tag = c; break end
      end
      if not tag then
        -- wersja z pliku projektu moze wyprzedzac wydania; wersja z manifestu musi istniec
        if source == "manifest.hk" then die("[%s] nie ma wydania %s (z manifest.hk)", t.name, version) end
        if not fetch(("%s/%s/releases/latest/download/%s"):format(org, t.repo, t.asset or t.name), out) then
          die("[%s] nie ma wydania %s ani zadnego 'latest'", t.name, version)
        end
        tag = "latest"
        warn("[%s] brak wydania %s (%s) - biore NAJNOWSZE wydanie", t.name, version, source)
      end
      if L.fs.read(out):sub(1, 4) ~= "\127ELF" then die("[%s] pobrany plik nie jest binarka ELF", t.name) end
      L.fs.chmod(out, "755")
      log("[%s] %s (wydanie %s)", t.name, version, tag)
      versions[#versions + 1] = ("%s %s %s"):format(t.name, version, tag)
      tags[t.name] = tag
      for _, cmd in ipairs(t.commands or { t.name }) do wrappers[cmd] = t.name end
    end

    -- 3. biblioteka standardowa H# z tego samego tagu co h#
    local std = hk.hsharp_std
    local clone = { "git", "-c", "advice.detachedHead=false", "clone", "--quiet", "--depth", "1" }
    if tags[std.tool] ~= "latest" then clone[#clone + 1] = "--branch"; clone[#clone + 1] = tags[std.tool] end
    clone[#clone + 1] = ("%s/%s.git"):format(org, std.repo)
    clone[#clone + 1] = tmp .. "/std-src"
    L.run(clone)
    L.fs.mkdir_p(root .. "/lib/H#")
    L.fs.cp_r(tmp .. "/std-src/" .. std.dir, root .. "/lib/H#/std")

    L.fs.write(root .. "/VERSIONS", table.concat(versions, "\n") .. "\n")
    L.fs.write(root .. "/ARCH", ARCH .. "\n")

    -- 4. obraz
    local image = DEST .. IMAGE
    L.fs.mkdir_p(L.path.dirname(image))
    L.fs.rm_f(image)
    L.run({ "mksquashfs", root, image, "-noappend", "-all-root", "-no-xattrs", "-comp", "zstd", "-quiet", "-no-progress" })
    L.fs.chmod(image, "644")
    local id = L.capture({ "sha256sum", image }):match("^(%x+)")
    lib.write(DEST .. "/usr/libexec/legendaryos/hackeros-tools.id", id:sub(1, 16) .. "\n", "644")

    -- 5. wrappery w /usr/bin (tylko one - binarki sa w obrazie)
    for cmd, bin in pairs(wrappers) do
      lib.write(DEST .. "/usr/bin/" .. cmd,
        ('#!/bin/sh\nexec /usr/libexec/legendaryos/hackeros-tool %s "$@"\n'):format(bin), "755")
    end

    -- h# / bytes szukaja biblioteki tez pod stala sciezka
    lib.try_run({ "mkdir", "-p", DEST .. "/usr/lib/HackerOS/H#" })
    L.fs.rm_rf(DEST .. "/usr/lib/HackerOS/H#/std")
    L.fs.symlink("/run/hackeros/tools/lib/H#/std", DEST .. "/usr/lib/HackerOS/H#/std")
    log("obraz narzedzi: %s", IMAGE)
  end)
  return 0
end)

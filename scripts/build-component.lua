#!/usr/bin/env lua5.5
-- Buduje/instaluje jeden komponent LegendaryOS do DESTDIR. Parametry komponentu (adres, ref, binarka,
-- wersja, domyslne aplikacje...) pochodza z config.yml.
--
--   build-component.lua <nazwa-komponentu> <DESTDIR> [<edycja> <galaz>]
--   (edycja i galaz wybieraja m.in. wariant interfejsu Blue Environment i domyslne aplikacje danej galezi)
--
-- Kody wyjscia: 0 = zainstalowano, 10 = repozytorium puste / nic do zbudowania (pominiete), inne = blad.
-- Zmienne: WORKDIR (domyslnie /tmp/legendaryos-src), LEGENDARYOS_CONFIG.
local HERE = arg[0]:match("^(.*)/[^/]*$") or "."
package.path = HERE .. "/?.lua;" .. package.path
local lib = require("lib")
local L, log, warn, die = lib.L, lib.log, lib.warn, lib.die

local EMPTY = 10

L.main(function(args)
  local NAME, DEST, EDITION, BRANCH = args[1], args[2], args[3] or "", args[4] or ""
  if not NAME or not DEST then
    die("uzycie: build-component.lua <nazwa> <DESTDIR> [<edycja> <galaz>]")
  end
  local cfg = lib.config()
  local comp
  for _, c in ipairs(cfg.components) do
    if c.name == NAME then comp = c end
  end
  if not comp then die("[%s] brak komponentu w %s", NAME, cfg._path) end
  if not comp.url or comp.url == "" then die("[%s] brak pola url w config.yml", NAME) end

  local BIN = (comp.binary and comp.binary ~= "") and comp.binary or nil
  local ARCH = L.sys.uname().machine
  local ROOT = lib.ROOT
  local SRC = (L.env.get("WORKDIR") or "/tmp/legendaryos-src") .. "/" .. NAME

  L.fs.rm_rf(SRC)
  L.fs.mkdir_p(L.path.dirname(SRC))
  L.fs.mkdir_p(DEST)

  -- ------------------------------------------------------------------------- klonowanie
  local ref = comp.ref
  if ref == "" then ref = nil end
  -- ref to galaz/tag/commit; adres (np. do pliku z wydania) nie nadaje sie do `git clone --branch`
  if ref and ref:match("^%a[%w+.-]*://") then
    warn("[%s] ref w config.yml wyglada na adres URL (%s) - ignoruje, klonuje domyslna galaz", NAME, ref)
    ref = nil
  end
  log("[%s] klonuje %s%s", NAME, comp.url, ref and (" @ " .. ref) or "")
  local by_hash = ref and ref:match("^%x+$") and #ref >= 7
  local clone = { "git", "clone", "--quiet" }
  if not by_hash then
    table.insert(clone, "--depth"); table.insert(clone, "1")
    if ref then table.insert(clone, "--branch"); table.insert(clone, ref) end
  end
  table.insert(clone, comp.url); table.insert(clone, SRC)
  if not lib.try_run(clone) then die("[%s] nie mozna sklonowac %s", NAME, comp.url) end
  if by_hash and not lib.try_run({ "git", "-C", SRC, "checkout", "--quiet", ref }) then
    die("[%s] nie ma commita %s", NAME, ref)
  end
  local commit = L.capture({ "git", "-C", SRC, "rev-parse", "--short", "HEAD" }, { check = false, stderr = "null" })
  if commit == "" then commit = "unknown" end
  L.fs.chdir(SRC)

  -- ------------------------------------------------------------------------- pomocnicze

  -- Uruchamia instalator z repozytorium (install.sh albo install.lua - w repozytoriach LegendaryOS
  -- oba bywaja skryptami basha, wiec rozpoznajemy je po shebangu).
  local function run_repo_installer(...)
    for _, f in ipairs({ "install.sh", "install.lua" }) do
      if L.fs.is_file(f) then
        local first = (L.fs.read(f):match("^[^\n]*")) or ""
        local cmd
        if first:find("lua", 1, true) then
          if not lib.have("lua5.5") then die("[%s] %s jest w Lua, a brak lua5.5", NAME, f) end
          cmd = { "lua5.5", f, ... }
        else
          cmd = { "bash", f, ... }
        end
        L.run(cmd, { env = { DESTDIR = DEST } })
        return true
      end
    end
    return false
  end

  -- Szuka zbudowanej binarki (plik wykonywalny, nie biblioteka) w podanych katalogach.
  local function find_binary(dirs)
    for _, d in ipairs(dirs) do
      if L.fs.is_dir(d) then
        for _, e in ipairs(L.fs.entries(d)) do
          local skip = e.name:match("%.so$") or e.name:match("%.so%.") or e.name:match("%.a$")
            or e.name:match("%.d$") or e.name:match("%.o$") or e.name:match("%.hlib$")
          if e.type == "file" and not skip and (L.fs.stat(e.path).mode & 64) ~= 0 then
            return e.path
          end
        end
      end
    end
    return nil
  end

  local function install_binary(path)
    if not BIN then die("[%s] brak nazwy binarki (pole binary) w config.yml", NAME) end
    lib.install(path, DEST .. "/usr/bin/" .. BIN, "755")
    -- wpis w menu (jesli mamy dla tej aplikacji)
    local desktop = ROOT .. "/branding/applications/" .. BIN .. ".desktop"
    if L.fs.is_file(desktop) then
      lib.install(desktop, DEST .. "/usr/share/applications/" .. BIN .. ".desktop", "644")
    end
    log("[%s] zainstalowano /usr/bin/%s", NAME, BIN)
  end

  -- Czy wpis (default_apps) dotyczy tej galezi: bez pola branches - wszystkie; bez podanej galezi - wszystkie.
  local function for_branch(spec)
    return BRANCH == "" or spec == nil or lib.matches(spec, BRANCH)
  end

  -- Domyslna aplikacja dla typu MIME (KDE czyta oba pliki).
  local function default_app(mime, desktop)
    for _, f in ipairs({ "mimeapps.list", "kde-mimeapps.list" }) do
      local path = DEST .. "/etc/xdg/" .. f
      local lines = L.fs.is_file(path) and L.fs.read_lines(path) or {}
      local out, header, key = {}, false, mime .. "="
      for _, line in ipairs(lines) do
        if line:sub(1, #key) ~= key then out[#out + 1] = line end
      end
      for i, line in ipairs(out) do
        if line == "[Default Applications]" then header = true; table.insert(out, i + 1, key .. desktop); break end
      end
      if not header then
        out[#out + 1] = "[Default Applications]"
        out[#out + 1] = key .. desktop
      end
      lib.write(path, table.concat(out, "\n") .. "\n", "644")
    end
  end

  local function record()
    local d = DEST .. "/usr/share/legendaryos/components.d/" .. NAME
    local fields = {
      { "name", NAME }, { "title", comp.title or NAME }, { "version", comp.version },
      { "release", comp.release }, { "numbering", comp.numbering },
      { "url", comp.url }, { "ref", comp.ref }, { "commit", commit }, { "binary", BIN },
    }
    local buf = {}
    for _, kv in ipairs(fields) do buf[#buf + 1] = kv[1] .. "=" .. lib.shq(kv[2]) end
    lib.write(d, table.concat(buf, "\n") .. "\n", "644")
  end

  -- ------------------------------------------------------------------------- handlery
  -- Kazdy zwraca nil (sukces) albo EMPTY (nic do zbudowania). Bledy rzuca wyjatkiem.

  local handlers = {}

  function handlers.std()
    if not lib.have("cargo") then die("[%s] brak cargo", NAME) end
    log("[%s] cargo build --release (rdzen Lua/Rust)", NAME)
    L.run({ "cargo", "build", "--release" })
    local so = "target/release/liblegendaryos_core.so"
    if not L.fs.is_file(so) then die("[%s] brak %s po budowie", NAME, so) end
    local lua_dst = DEST .. "/usr/share/lua/5.5/legendaryos"
    L.fs.rm_rf(lua_dst)
    L.fs.mkdir_p(L.path.dirname(lua_dst))
    L.fs.cp_r("lua/legendaryos", lua_dst)
    lib.install(so, DEST .. "/usr/lib/lua/5.5/legendaryos/core.so", "755")
    log("[%s] biblioteka w /usr/share/lua/5.5 + rdzen w /usr/lib/lua/5.5", NAME)
    -- wersja zadeklarowana w config.yml kontra faktyczna z Cargo.toml
    local actual = L.fs.read("Cargo.toml"):match('\nversion%s*=%s*"([^"]+)"')
    if actual and comp.version and actual ~= comp.version then
      warn("[%s] config.yml deklaruje wersje %s, a Cargo.toml ma %s", NAME, comp.version, actual)
    end
  end

  function handlers.pxde()
    log("[%s] instalacja systemowa (DESTDIR)", NAME)
    if not run_repo_installer("--system") then
      die("[%s] brak install.sh/install.lua w repozytorium PxDE", NAME)
    end
    -- Uklad panelu z PxDE przypina Dolphina i Konsole - w LegendaryOS zastepuja je wlasne aplikacje.
    local js = DEST .. "/usr/share/plasma/look-and-feel/org.legendaryos.pxde/contents/layouts/org.kde.plasma.desktop-layout.js"
    if L.fs.is_file(js) then
      local s = L.fs.read(js)
      s = s:gsub("org%.kde%.dolphin%.desktop", "legendaryos-files.desktop")
      s = s:gsub("org%.kde%.konsole%.desktop", "legendaryos-terminal.desktop")
      L.fs.write(js, s)
      log("[%s] panel: Dolphin -> LegendaryOS Files, Konsole -> LegendaryOS Terminal", NAME)
    else
      warn("[%s] nie znaleziono ukladu panelu (%s)", NAME, js)
    end
  end

  function handlers.terminal()
    -- Instalator terminala kopiuje etc/profile.d/legendaryos-terminal.sh; jesli w repo plik ma nazwe bez ".sh", dorob kopie.
    if L.fs.is_file("etc/profile.d/legendaryos-terminal") and not L.fs.is_file("etc/profile.d/legendaryos-terminal.sh") then
      L.fs.cp("etc/profile.d/legendaryos-terminal", "etc/profile.d/legendaryos-terminal.sh")
    end
    log("[%s] instalacja systemowa (konfiguracja WezTerm)", NAME)
    if not run_repo_installer("--system") then
      die("[%s] brak install.sh/install.lua w repozytorium terminala", NAME)
    end
    -- Wpis z repozytorium terminala ma `wezterm start --cwd %U`: z menu %U jest puste i wezterm konczy sie bledem
    -- "a value is required for '--cwd'". Podmieniamy go na wlasny, z launcherem obslugujacym brak argumentu.
    lib.install(ROOT .. "/branding/bin/legendaryos-terminal", DEST .. "/usr/bin/legendaryos-terminal", "755")
    lib.install(ROOT .. "/branding/applications/legendaryos-terminal.desktop",
      DEST .. "/usr/share/applications/legendaryos-terminal.desktop", "644")
    default_app("x-scheme-handler/terminal", "legendaryos-terminal.desktop")
  end

  -- `legendary` jest napisany w Z#: instalator potrzebuje zzc+gcc (binarka natywna) albo zsi (launcher).
  -- Narzedzi nie pobieramy sami - podaj ZZC_URL / ZSI_URL (patrz install-toolchain.lua). Bez nich komponent jest pomijany.
  function handlers.legendary()
    if not ((lib.have("zzc") and lib.have("gcc")) or lib.have("zsi")) then
      warn("[%s] brak zzc/zsi (kompilator Z#) - pomijam. Ustaw ARG ZZC_URL lub ZSI_URL, zeby go zbudowac", NAME)
      return EMPTY
    end
    if not run_repo_installer() then die("[%s] brak install.sh/install.lua", NAME) end
  end

  -- motd (H#): binarka statyczna z `h# compile`; instalacje (binarka, wiadomosci w 8 jezykach, motd.conf, haki
  -- /etc/profile.d/motd.sh i fish) robi scripts/install.lua z repozytorium motd (DESTDIR + PREFIX=/usr).
  function handlers.motd()
    if ARCH ~= "x86_64" then
      warn("[%s] toolchain H# jest wydawany tylko dla x86_64 (tu: %s) - pomijam", NAME, ARCH)
      return EMPTY
    end
    local hs = lib.have("hsharp") and "hsharp" or (lib.have("h#") and "h#" or nil)
    if not hs then die("[%s] brak h# (hsharp) - toolchain H# nie jest zainstalowany", NAME) end
    if not L.fs.is_file("src/main.h#") or not L.fs.is_file("scripts/install.lua") then
      warn("[%s] repozytorium bez src/main.h# lub scripts/install.lua - pomijam", NAME)
      return EMPTY
    end
    L.fs.mkdir_p("dist")
    log("[%s] h# compile --release", NAME)
    -- bezposrednio h# (to samo robi scripts/build.lua), zeby nie zalezec od interpretera Lua w repozytorium
    if not lib.try_run({ hs, "compile", "src/main.h#", "--release", "-o", "dist/motd" }) then
      die("[%s] h# compile nie powiodl sie", NAME)
    end
    if not L.fs.is_file("dist/motd") then die("[%s] h# nie zostawil dist/motd", NAME) end
    log("[%s] scripts/install.lua (DESTDIR)", NAME)
    L.run({ "lua5.5", "scripts/install.lua" }, { env = { DESTDIR = DEST, PREFIX = "/usr" } })
    if not L.fs.is_file(DEST .. "/usr/bin/motd") then die("[%s] install.lua nie zainstalowal /usr/bin/motd", NAME) end
  end

  -- Blue Environment (HackerOS): Tauri 2 + Svelte. Wariant interfejsu wybiera pole ui w config.yml
  -- (desktop: default -> `npm run build:tauri`, telefon: phones -> `npm run build:tauri:phones`).
  -- Poza binarka instalujemy sesje Wayland dla SDDM i domyslny config.hk (kompozytor z pola compositor).
  function handlers.blue()
    local ui = type(comp.ui) == "table" and comp.ui[EDITION] or "default"
    if not lib.have("npm") or not lib.have("cargo") then
      die("[%s] brak npm / cargo - sprawdz build_deps komponentu w config.yml (install-build-deps.lua)", NAME)
    end
    local script = (ui == "default") and "build:tauri" or ("build:tauri:" .. ui)
    local pkg = L.fs.is_file("package.json") and L.fs.read("package.json") or ""
    if not pkg:find('"' .. script .. '"', 1, true) then
      die("[%s] package.json nie ma skryptu '%s' (wariant interfejsu: %s)", NAME, script, ui)
    end
    log("[%s] npm %s (interfejs: %s)", NAME, L.fs.is_file("package-lock.json") and "ci" or "install", ui)
    L.run({ "npm", L.fs.is_file("package-lock.json") and "ci" or "install" })
    log("[%s] npm run %s -- --no-bundle", NAME, script)
    L.run({ "npm", "run", script, "--", "--no-bundle" })     -- bez pakietow deb/rpm/AppImage: potrzebna tylko binarka
    local out
    for _, cand in ipairs({ "src-tauri/target/release/" .. BIN, "target/release/" .. BIN }) do
      if L.fs.is_file(cand) then out = cand; break end
    end
    if not out then die("[%s] tauri build nie zostawil binarki %s (src-tauri/target/release, target/release)", NAME, BIN) end
    install_binary(out)

    local session = "[Desktop Entry]\nName=Blue Environment\nComment=Blue Environment (HackerOS) - powloka graficzna Wayland\n"
      .. "Exec=/usr/bin/" .. BIN .. "\nTryExec=/usr/bin/" .. BIN .. "\nType=Application\nDesktopNames=Blue\n"
    lib.write(DEST .. "/usr/share/wayland-sessions/blue-environment.desktop", session, "644")

    -- Domyslna konfiguracja (uzytkownik nadpisuje ja w ~/.config/Blue-Environment/config.hk).
    -- Bez HackerOS-Comp (domyslny backend Blue) kompozytorem jest wlroots: labwc / sway / wayfire.
    local comp_name = comp.compositor or "labwc"
    local hk = "! LegendaryOS: domyslna konfiguracja Blue Environment\n! Uzytkownik nadpisuje ja w ~/.config/Blue-Environment/config.hk\n"
      .. "[backend]\n-> compositor => " .. comp_name .. "\n-> generate_" .. comp_name .. "_config => true\n"
    lib.write(DEST .. "/etc/xdg/Blue-Environment/config.hk", hk, "644")
    log("[%s] sesja Wayland + /etc/xdg/Blue-Environment/config.hk (kompozytor: %s)", NAME, comp_name)
  end

  local function has_hsharp_content()
    local st = L.fs.try_stat("Bit.hk")
    if not st or st.size < 20 then return false end
    local found = L.capture({ "find", ".", "-path", "./cache", "-prune", "-o", "-name", "*.h#", "-size", "+20c", "-print", "-quit" },
      { check = false, stderr = "null" })
    return found ~= ""
  end

  local function build_hsharp()
    if ARCH ~= "x86_64" then
      warn("[%s] toolchain H# jest wydawany tylko dla x86_64 (tu: %s) - pomijam", NAME, ARCH)
      return EMPTY
    end
    if not lib.have("bit") then die("[%s] brak bit (toolchain H#)", NAME) end
    local triple = "x86_64-unknown-linux-gnu"
    log("[%s] bit install", NAME)
    if not lib.try_run({ "bit", "install" }) then warn("[%s] bit install zwrocil blad (kontynuuje)", NAME) end
    log("[%s] bit build --release", NAME)
    if not lib.try_run({ "bit", "build", "--release" }) then
      local uses_gui = false
      for line in L.fs.read("Bit.hk"):gmatch("[^\n]+") do
        if line:match("^%s*%->%s*gui%f[^%w_]") then uses_gui = true end
      end
      if not uses_gui then die("[%s] bit build nie powiodl sie", NAME) end
      warn("[%s] biblioteka gui: buduje fasade C-ABI recznie i ponawiam", NAME)
      lib.try_run({ "bit", "install", "gui" })
      L.run({ "bit", "hlib", "build", "gui" }, { env = { BIT_SEL_FFI = "1", BIT_FFI_TARGET = triple } })
      L.run({ "bit", "build", "--release" })
    end
    local out = find_binary({ "cache/build/release", "cache/build/debug" })
    if not out then die("[%s] bit build nie zostawil binarki w cache/build", NAME) end
    install_binary(out)
  end

  local function build_cargo()
    if not lib.have("cargo") then die("[%s] brak cargo", NAME) end
    log("[%s] cargo build --release", NAME)
    L.run({ "cargo", "build", "--release" })
    local out = find_binary({ "target/release" })
    if not out then die("[%s] cargo nie zostawil binarki w target/release", NAME) end
    install_binary(out)
  end

  local function build_make()
    log("[%s] make && make install", NAME)
    L.run({ "make", "-j" .. L.sys.cpu_count() })
    L.run({ "make", "install", "DESTDIR=" .. DEST, "PREFIX=/usr" })
  end

  function handlers.auto()
    if L.fs.is_file("Bit.hk") then
      if not has_hsharp_content() then
        warn("[%s] repozytorium puste (Bit.hk / zrodla .h#) - pomijam", NAME)
        return EMPTY
      end
      return build_hsharp()
    elseif L.fs.is_file("Cargo.toml") then return build_cargo()
    elseif L.fs.is_file("Makefile") or L.fs.is_file("makefile") then return build_make()
    elseif L.fs.is_file("install.sh") or L.fs.is_file("install.lua") then run_repo_installer("--system")
    else
      warn("[%s] repozytorium bez kodu do zbudowania - pomijam", NAME)
      return EMPTY
    end
  end

  -- ------------------------------------------------------------------------- start
  local handler = handlers[comp.handler or "auto"]
  if not handler then die("[%s] nieznany handler: %s", NAME, tostring(comp.handler)) end

  local ok, res = pcall(handler)
  if not ok then
    if not L.errors.is(res, "exit") then
      io.stderr:write(L.errors.format(res), "\n")
    end
    return 1
  end
  if res == EMPTY then return EMPTY end

  -- domyslne aplikacje systemu (tylko gdy dany komponent faktycznie sie zbudowal)
  for _, app in ipairs(comp.default_apps or {}) do
    if for_branch(app.branches) then
      default_app(app.mime, app.desktop)
    end
  end
  record()
  return 0
end)

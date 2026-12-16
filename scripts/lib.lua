-- Wspolne funkcje skryptow budowy LegendaryOS (std-legendaryos, Lua 5.5).
--
-- Uzycie na poczatku skryptu:
--   local HERE = arg[0]:match("^(.*)/[^/]*$") or "."
--   package.path = HERE .. "/?.lua;" .. package.path
--   local lib = require("lib")
local L = require("legendaryos")

local M = { L = L }

-- ----------------------------------------------------------------------------- sciezki

local script = arg and arg[0] or "."
M.HERE = L.path.dirname(L.fs.realpath(script))
M.ROOT = L.path.dirname(M.HERE)

-- ----------------------------------------------------------------------------- komunikaty

local function out(stream, prefix, fmt, ...)
  local msg = select("#", ...) > 0 and string.format(fmt, ...) or tostring(fmt)
  stream:write(prefix, " ", msg, "\n")
end

function M.log(fmt, ...)
  out(io.stdout, "\27[38;2;155;77;255m[legendaryos]\27[0m", fmt, ...)
end

function M.warn(fmt, ...)
  out(io.stderr, "\27[33m[legendaryos] UWAGA:\27[0m", fmt, ...)
end

--- die(...): komunikat bledu i wyjscie z kodem 1 (po sprzataniu, przez L.exit).
function M.die(fmt, ...)
  out(io.stderr, "\27[31m[legendaryos] BLAD:\27[0m", fmt, ...)
  L.exit(1)
end

-- ----------------------------------------------------------------------------- pliki i listy

--- Linie pliku bez komentarzy (#...) i pustych linii.
function M.strip_list(path)
  local res = {}
  for _, line in ipairs(L.fs.read_lines(path)) do
    line = L.text.trim((line:gsub("#.*", "")))
    if line ~= "" then
      res[#res + 1] = line
    end
  end
  return res
end

--- install -D -m MODE src dst  (mode jako napis osemkowy, domyslnie "755")
function M.install(src, dst, mode)
  L.fs.mkdir_p(L.path.dirname(dst))
  L.fs.cp(src, dst)
  L.fs.chmod(dst, mode or "755")
  return dst
end

--- Zapis pliku z utworzeniem katalogu nadrzednego.
function M.write(path, data, mode)
  L.fs.mkdir_p(L.path.dirname(path))
  L.fs.write(path, data)
  if mode then
    L.fs.chmod(path, mode)
  end
  return path
end

--- Dopisuje do pliku (tworzac go i katalog, jesli trzeba).
function M.append(path, data)
  L.fs.mkdir_p(L.path.dirname(path))
  L.fs.append(path, data)
end

--- Czy polecenie istnieje w PATH.
function M.have(cmd)
  return L.which(cmd) ~= nil
end

--- Czy pakiet RPM jest zainstalowany.
function M.rpm_installed(pkg)
  return L.run({ "rpm", "-q", pkg }, { check = false, quiet = true }).ok
end

--- Uruchamia polecenie, nie rzucajac bledu; zwraca true/false.
function M.try_run(cmd, opts)
  opts = opts or {}
  opts.check = false
  return L.run(cmd, opts).ok
end

-- ----------------------------------------------------------------------------- konfiguracja (config.yml)

local function resolve_refs(node, cfg)
  -- "@sekcja.klucz" w polu url oznacza: wez url i ref z tej sekcji
  if type(node) ~= "table" then
    return
  end
  for k, v in pairs(node) do
    if k == "url" and type(v) == "string" and v:sub(1, 1) == "@" then
      local target = cfg
      for part in v:sub(2):gmatch("[^.]+") do
        target = type(target) == "table" and target[part] or nil
      end
      if type(target) ~= "table" or not target.url then
        M.die("config.yml: nie moge rozwiazac %s", v)
      end
      node.url = target.url
      if node.ref == nil or node.ref == "" then
        node.ref = target.ref
      end
    elseif type(v) == "table" then
      resolve_refs(v, cfg)
    end
  end
end

--- Wczytuje config.yml (domyslnie z korzenia repozytorium; mozna nadpisac LEGENDARYOS_CONFIG).
function M.config(path)
  path = path or L.env.get("LEGENDARYOS_CONFIG") or (M.ROOT .. "/config.yml")
  if not L.fs.is_file(path) then
    M.die("brak pliku konfiguracji: %s", path)
  end
  local cfg = L.yaml.load(path, { null_as_nil = true })
  for _, key in ipairs({ "system", "editions", "components", "packages", "toolchain" }) do
    if type(cfg[key]) ~= "table" then
      M.die("config.yml: brak sekcji '%s'", key)
    end
  end
  resolve_refs(cfg, cfg)
  cfg._path = path
  return cfg
end

--- Edycja z config.yml albo blad ze wskazaniem dostepnych.
function M.edition(cfg, name)
  local e = cfg.editions[name]
  if not e then
    local names = {}
    for n in pairs(cfg.editions) do
      names[#names + 1] = n
    end
    table.sort(names)
    M.die("nieznana edycja: %s (dostepne: %s)", tostring(name), table.concat(names, ", "))
  end
  return e
end

--- Czy wartosc ("*" albo lista) obejmuje element.
function M.matches(spec, item)
  if spec == nil or spec == "*" then
    return true
  end
  if type(spec) == "string" then
    return spec == item
  end
  for _, v in ipairs(spec) do
    if v == item or v == "*" then
      return true
    end
  end
  return false
end

--- Podstawia {klucz} w napisie wartosciami z tabeli.
function M.fmt(template, vars)
  return (template:gsub("{(%w+)}", function(k)
    return vars[k] ~= nil and tostring(vars[k]) or "{" .. k .. "}"
  end))
end

-- ----------------------------------------------------------------------------- rekordy komponentow

--- Wartosc w cudzyslowie, bezpieczna dla `. plik` w shellu (workflow czyta components.d tak wlasnie).
function M.shq(v)
  return "'" .. tostring(v == nil and "" or v):gsub("'", "'\\''") .. "'"
end

return M

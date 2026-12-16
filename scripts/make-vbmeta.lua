#!/usr/bin/env lua5.5
-- Pusty vbmeta.img z wylaczona weryfikacja (flags=2) - odpowiednik:
--   avbtool make_vbmeta_image --flags 2 --padding_size 4096 --output vbmeta.img
-- Naglowek AvbVBMetaImageHeader (libavb, big-endian, 256 B), algorytm NONE, bez bloku autoryzacji i deskryptorow.
--
--   make-vbmeta.lua [vbmeta.img]
--
-- Wymaga tylko string.pack (Lua >= 5.3), wiec dziala tez na zwyklym lua5.4 z apt na runnerze CI.
-- std-legendaryos jest uzyty, gdy jest dostepny (zapis atomowy + kody wyjscia); bez niego wraca do io.open.
local ok_std, L = pcall(require, "legendaryos")

local FLAGS_VERIFICATION_DISABLED = 2

-- Uklad pol (libavb): magic[4], required_libavb_version_major/minor (u32), authentication_data_block_size,
-- auxiliary_data_block_size (u64), algorithm_type (u32), 10 x u64 (hash/signature/public_key/pk_metadata/descriptors:
-- offset+size), rollback_index (u64), flags, rollback_index_location (u32), release_string[48], reserved[80].
local function build_header()
  local parts = {
    "AVB0",
    string.pack(">I4I4", 1, 0),
    string.pack(">I8I8", 0, 0),
    string.pack(">I4", 0),
    string.rep(string.pack(">I8", 0), 10),
    string.pack(">I8", 0),
    string.pack(">I4I4", FLAGS_VERIFICATION_DISABLED, 0),
    string.pack("c48", "avbtool 1.2.0"),
    string.rep("\0", 80),
  }
  local hdr = table.concat(parts)
  assert(#hdr == 256, "naglowek ma " .. #hdr .. " B, oczekiwano 256")
  return hdr
end

local function write_image(out)
  local data = build_header()
  data = data .. string.rep("\0", 4096 - #data)
  if ok_std then
    L.fs.write_atomic(out, data, "644")
  else
    local f = assert(io.open(out, "wb"))
    assert(f:write(data))
    assert(f:close())
  end
  print(("%s: %d B, flags=%d"):format(out, #data, FLAGS_VERIFICATION_DISABLED))
end

local out = arg[1] or "vbmeta.img"
if ok_std then
  L.main(function() write_image(out) end)
else
  write_image(out)
end

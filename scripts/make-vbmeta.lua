#!/usr/bin/env python3
"""Pusty vbmeta.img z wylaczona weryfikacja (flags=2) - odpowiednik:
   avbtool make_vbmeta_image --flags 2 --padding_size 4096 --output vbmeta.img
Naglowek AvbVBMetaImageHeader (libavb, big-endian, 256 B), algorytm NONE, bez bloku autoryzacji i deskryptorow."""
import struct, sys

FLAGS_VERIFICATION_DISABLED = 2
hdr = struct.pack(
    ">4s2I2QI10QQ2I48s80s",
    b"AVB0",
    1, 0,            # required_libavb_version major.minor
    0, 0,            # authentication_data_block_size, auxiliary_data_block_size
    0,               # algorithm_type = NONE
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0,   # hash/signature/public_key/pk_metadata/descriptors: offset+size
    0,               # rollback_index
    FLAGS_VERIFICATION_DISABLED, 0,  # flags, rollback_index_location
    b"avbtool 1.2.0",
    b"\0" * 80,
)
assert len(hdr) == 256, len(hdr)
out = sys.argv[1] if len(sys.argv) > 1 else "vbmeta.img"
with open(out, "wb") as f:
    f.write(hdr.ljust(4096, b"\0"))
print(f"{out}: 4096 B, flags={FLAGS_VERIFICATION_DISABLED}")

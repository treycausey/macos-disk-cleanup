#!/usr/bin/env python3
"""Show how much space deleting a file or folder would free. Read-only, macOS APFS.

du counts every APFS clone in full, although clones share their storage. This prints
the allocated size next to the private size: the bytes no other file shares.
Two limits: clones that share only with each other free more when all of them go, and
a snapshot can hold the space until it expires.
"""
import ctypes
import os
import stat
import struct
import sys

SF_DATALESS = 0x40000000  # iCloud placeholder: listing such a folder can start a download
NOFOLLOW_EXTENDED = 0x21  # FSOPT_NOFOLLOW | FSOPT_ATTR_CMN_EXTENDED


class AttrList(ctypes.Structure):
    _fields_ = [
        ("bitmapcount", ctypes.c_ushort),
        ("reserved", ctypes.c_uint16),
        ("commonattr", ctypes.c_uint32),
        ("volattr", ctypes.c_uint32),
        ("dirattr", ctypes.c_uint32),
        ("fileattr", ctypes.c_uint32),
        ("forkattr", ctypes.c_uint32),
    ]


LIBC = ctypes.CDLL(None, use_errno=True)
REQUEST = AttrList(5, 0, 0, 0, 0, 0, 0x8)  # ATTR_CMNEXT_PRIVATESIZE
BUFFER = ctypes.create_string_buffer(64)


def private_bytes(path):
    result = LIBC.getattrlist(
        os.fsencode(path),
        ctypes.byref(REQUEST),
        BUFFER,
        ctypes.c_size_t(64),
        ctypes.c_ulong(NOFOLLOW_EXTENDED),
    )
    if result != 0:
        raise OSError(ctypes.get_errno(), "getattrlist failed", path)
    return struct.unpack_from("<q", BUFFER.raw, 4)[0]


def measure(root):
    """Return allocated bytes, private bytes and unreadable entries, on one volume."""
    allocated = private = errors = 0
    device = os.lstat(root).st_dev
    seen = set()
    pending = [root]
    while pending:
        path = pending.pop()
        try:
            info = os.lstat(path)
            if info.st_dev != device or info.st_flags & SF_DATALESS:
                continue
            if stat.S_ISDIR(info.st_mode):
                pending.extend(entry.path for entry in os.scandir(path))
            elif stat.S_ISREG(info.st_mode) and info.st_ino not in seen:
                if info.st_nlink > 1:
                    seen.add(info.st_ino)
                allocated += info.st_blocks * 512
                private += private_bytes(path)
        except OSError:
            errors += 1
    return allocated, private, errors


def main():
    if len(sys.argv) < 2 or sys.argv[1] in ("-h", "--help"):
        print("Usage: private_size.py PATH...\n")
        print(__doc__.strip())
        return 0 if len(sys.argv) > 1 else 2
    status = 0
    print(f"{'allocated':>12} {'private':>12}  path")
    for root in sys.argv[1:]:
        try:
            allocated, private, errors = measure(root)
        except OSError as error:
            print(f"{root}: {error.strerror}", file=sys.stderr)
            status = 1
            continue
        note = f"  ({errors} unreadable, partial)" if errors else ""
        print(f"{allocated / 2**30:10.2f}Gi {private / 2**30:10.2f}Gi  {root}{note}")
    return status


if __name__ == "__main__":
    sys.exit(main())

"""Narrow macOS packaging helpers for third-party OpenVINO binaries."""

from __future__ import annotations

import struct
from pathlib import Path

LC_CODE_SIGNATURE = 0x1D
LC_SEGMENT_64 = 0x19
MH_MAGIC_64 = 0xFEEDFACF
MACH_HEADER_64_SIZE = 32


def remove_embedded_code_signature(path: str | Path) -> bool:
    """Remove a terminal signature so current macOS codesign can replace it.

    OpenVINO's macOS wheels contain binaries whose embedded upstream signature
    cannot be removed by the macOS 26 code-signing tools. This performs the
    same narrow Mach-O operation before PyInstaller applies an ad-hoc or release
    signature. Only thin, little-endian 64-bit files with a terminal signature
    are changed; every structural assumption is validated first.
    """

    binary_path = Path(path)
    contents = bytearray(binary_path.read_bytes())
    if len(contents) < MACH_HEADER_64_SIZE:
        return False

    magic, _, _, _, command_count, command_bytes, _, _ = struct.unpack_from(
        "<IiiIIIII", contents
    )
    if magic != MH_MAGIC_64:
        return False

    command_offset = MACH_HEADER_64_SIZE
    commands_end = command_offset + command_bytes
    signature_command_offset: int | None = None
    signature_offset = 0
    signature_size = 0
    linkedit_command_offset: int | None = None

    for _ in range(command_count):
        if command_offset + 8 > commands_end:
            raise ValueError(f"Malformed Mach-O load commands: {binary_path}")
        command, command_size = struct.unpack_from("<II", contents, command_offset)
        if command_size < 8 or command_offset + command_size > commands_end:
            raise ValueError(f"Malformed Mach-O load command: {binary_path}")

        if command == LC_CODE_SIGNATURE:
            if command_size != 16 or signature_command_offset is not None:
                raise ValueError(f"Unexpected Mach-O signature command: {binary_path}")
            signature_command_offset = command_offset
            signature_offset, signature_size = struct.unpack_from(
                "<II", contents, command_offset + 8
            )
        elif command == LC_SEGMENT_64:
            segment_name = bytes(contents[command_offset + 8 : command_offset + 24])
            if segment_name.rstrip(b"\0") == b"__LINKEDIT":
                linkedit_command_offset = command_offset

        command_offset += command_size

    if signature_command_offset is None:
        return False
    signature_end = signature_offset + signature_size
    trailing_bytes = contents[signature_end:]
    if signature_end > len(contents) or any(trailing_bytes):
        raise ValueError(f"Mach-O signature is not terminal: {binary_path}")
    if linkedit_command_offset is None:
        raise ValueError(f"Mach-O has no __LINKEDIT segment: {binary_path}")

    linkedit_file_offset = struct.unpack_from(
        "<Q", contents, linkedit_command_offset + 40
    )[0]
    if signature_offset < linkedit_file_offset:
        raise ValueError(f"Mach-O signature precedes __LINKEDIT: {binary_path}")

    # Remove the load command and close the command-table gap.
    contents[signature_command_offset : commands_end - 16] = contents[
        signature_command_offset + 16 : commands_end
    ]
    contents[commands_end - 16 : commands_end] = b"\0" * 16
    struct.pack_into("<II", contents, 16, command_count - 1, command_bytes - 16)

    # The code signature occupied the tail of __LINKEDIT. codesign will extend
    # the segment and add a fresh LC_CODE_SIGNATURE command.
    unsigned_linkedit_size = signature_offset - linkedit_file_offset
    struct.pack_into("<Q", contents, linkedit_command_offset + 48, unsigned_linkedit_size)
    del contents[signature_offset:]
    binary_path.write_bytes(contents)
    return True

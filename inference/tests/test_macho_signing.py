from __future__ import annotations

import struct
from pathlib import Path

import pytest

from scam_triage_inference.macho_signing import (
    LC_CODE_SIGNATURE,
    LC_SEGMENT_64,
    MH_MAGIC_64,
    remove_embedded_code_signature,
)


def signed_macho(*, trailing: bytes = b"\0" * 4) -> bytes:
    linkedit_offset = 128
    signature_offset = 144
    signature_size = 16
    segment = struct.pack(
        "<II16sQQQQiiII",
        LC_SEGMENT_64,
        72,
        b"__LINKEDIT" + b"\0" * 6,
        0x4000,
        0x4000,
        linkedit_offset,
        signature_offset + signature_size + len(trailing) - linkedit_offset,
        1,
        1,
        0,
        0,
    )
    signature = struct.pack(
        "<IIII", LC_CODE_SIGNATURE, 16, signature_offset, signature_size
    )
    header = struct.pack("<IiiIIIII", MH_MAGIC_64, 0, 0, 0, 2, 88, 0, 0)
    padding = b"\0" * (linkedit_offset - len(header) - len(segment) - len(signature))
    return header + segment + signature + padding + b"linkedit-payload" + b"S" * 16 + trailing


def test_remove_terminal_macho_signature(tmp_path: Path) -> None:
    binary = tmp_path / "library.dylib"
    binary.write_bytes(signed_macho())

    assert remove_embedded_code_signature(binary)

    contents = binary.read_bytes()
    _, _, _, _, command_count, command_bytes, _, _ = struct.unpack_from(
        "<IiiIIIII", contents
    )
    linkedit_size = struct.unpack_from("<Q", contents, 32 + 48)[0]
    assert command_count == 1
    assert command_bytes == 72
    assert linkedit_size == 16
    assert len(contents) == 144


def test_ignore_non_macho_file(tmp_path: Path) -> None:
    text_file = tmp_path / "plain.txt"
    text_file.write_text("not a binary", encoding="utf-8")

    assert not remove_embedded_code_signature(text_file)
    assert text_file.read_text(encoding="utf-8") == "not a binary"


def test_reject_nonzero_data_after_signature(tmp_path: Path) -> None:
    binary = tmp_path / "library.dylib"
    binary.write_bytes(signed_macho(trailing=b"unexpected"))

    with pytest.raises(ValueError, match="not terminal"):
        remove_embedded_code_signature(binary)

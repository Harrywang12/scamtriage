# -*- mode: python ; coding: utf-8 -*-

import sys
from pathlib import Path

from PyInstaller.utils import osx as osxutils
from PyInstaller.utils.hooks import collect_dynamic_libs

spec_root = Path(SPECPATH)
sys.path.insert(0, str(spec_root / "src"))

from scam_triage_inference.macho_signing import remove_embedded_code_signature

tokenizer_binaries = collect_dynamic_libs("openvino_tokenizers")
collected_binaries = (
    collect_dynamic_libs("openvino")
    + collect_dynamic_libs("openvino_genai")
    + tokenizer_binaries
    # OpenVINO GenAI resolves this extension from the frozen runtime root.
    + [(source, ".") for source, _destination in tokenizer_binaries]
)

# OpenVINO ships macOS hwloc/TBB affinity helpers with an absolute install name
# and a nonstandard __LINKEDIT layout. PyInstaller cannot safely rewrite that
# optional pair. The CPU inference runtime uses libtbb directly and does not
# require the affinity binding helper, so omit both halves of the pair.
excluded_affinity_helpers = {"libhwloc.dylib", "libtbbbind_2_5.3.dylib"}
binaries = [
    entry
    for entry in collected_binaries
    if Path(entry[0]).name not in excluded_affinity_helpers
]

original_sign_binary = osxutils.sign_binary


def sign_binary_after_removing_upstream_signature(
    filename, identity=None, entitlements_file=None
):
    remove_embedded_code_signature(filename)
    return original_sign_binary(filename, identity, entitlements_file)


osxutils.sign_binary = sign_binary_after_removing_upstream_signature

analysis = Analysis(
    [str(spec_root / "sidecar_entry.py")],
    pathex=[str(spec_root / "src")],
    binaries=binaries,
    datas=[],
    hiddenimports=[
        "openvino",
        "openvino_genai",
        "openvino_genai.py_openvino_genai",
        "openvino_tokenizers",
    ],
    excludes=[
        "IPython",
        "PIL",
        "_pytest",
        "ast_serialize",
        "charset_normalizer",
        "cv2",
        "huggingface_hub",
        "jinja2",
        "matplotlib",
        "mypy",
        "networkx",
        "nncf",
        "optimum",
        "pandas",
        "psutil",
        "pygments",
        "pytest",
        "requests",
        "rich",
        "scipy",
        "setuptools",
        "tensorflow",
        "torch",
        "transformers",
        "yaml",
    ],
    noarchive=False,
)
pyz = PYZ(analysis.pure)
executable = EXE(
    pyz,
    analysis.scripts,
    [],
    exclude_binaries=True,
    name="scam-triage-inference",
    debug=False,
    bootloader_ignore_signals=False,
    strip=False,
    upx=False,
    console=True,
)
collection = COLLECT(
    executable,
    analysis.binaries,
    analysis.datas,
    strip=False,
    upx=False,
    name="scam-triage-inference",
)

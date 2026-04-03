# -*- mode: python ; coding: utf-8 -*-
# build: pyinstaller pyinstaller.spec

from pathlib import Path

from PyInstaller.utils.hooks import collect_all, collect_submodules

ROOT = Path(SPECPATH).resolve()

block_cipher = None

mlx_datas, mlx_binaries, mlx_hidden = collect_all("mlx")
mlx_whisper_datas, mlx_whisper_binaries, mlx_whisper_hidden = collect_all("mlx_whisper")
# evite mlx_whisper.torch_whisper qui tire torch entier dans le bundle
mlx_whisper_hidden = [m for m in mlx_whisper_hidden if "torch_whisper" not in m]
mlx_lm_datas, mlx_lm_binaries, mlx_lm_hidden = collect_all("mlx_lm")

datas = mlx_datas + mlx_whisper_datas + mlx_lm_datas
binaries = mlx_binaries + mlx_whisper_binaries + mlx_lm_binaries
hiddenimports = (
    collect_submodules("app")
    + mlx_hidden
    + mlx_whisper_hidden
    + mlx_lm_hidden
    + [
        "numpy",
        "huggingface_hub",
        "tqdm",
    ]
)

a = Analysis(
    [str(ROOT / "app" / "cli.py")],
    pathex=[str(ROOT)],
    binaries=binaries,
    datas=datas,
    hiddenimports=hiddenimports,
    hookspath=[],
    hooksconfig={},
    runtime_hooks=[],
    excludes=["torch", "torchvision", "torchaudio"],
    win_no_prefer_redirects=False,
    win_private_assemblies=False,
    cipher=block_cipher,
    noarchive=False,
)

pyz = PYZ(a.pure, a.zipped_data, cipher=block_cipher)

exe = EXE(
    pyz,
    a.scripts,
    [],
    exclude_binaries=True,
    name="WhisperMLX",
    debug=False,
    bootloader_ignore_signals=False,
    strip=False,
    upx=True,
    console=False,
    disable_windowed_traceback=False,
    argv_emulation=False,
    target_arch=None,
    codesign_identity=None,
    entitlements_file=None,
)

coll = COLLECT(
    exe,
    a.binaries,
    a.zipfiles,
    a.datas,
    strip=False,
    upx=True,
    upx_exclude=[],
    name="WhisperMLX",
)

app = BUNDLE(
    coll,
    name="WhisperMLX.app",
    icon=None,
    bundle_identifier="dev.gregoire.whispermlx",
    info_plist={
        "NSHighResolutionCapable": True,
        "CFBundleShortVersionString": "0.1.0",
        "CFBundleVersion": "0.1.0",
        "NSHumanReadableCopyright": "mit",
    },
)

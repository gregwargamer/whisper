# conversion audio via ffmpeg et validation des extensions

import os
import shutil
import subprocess
import tempfile
from typing import Optional

# extensions courantes audio et video acceptees
ALLOWED_EXTENSIONS = frozenset({
    ".mp3", ".wav", ".m4a", ".aac", ".flac", ".ogg", ".opus", ".wma",
    ".mp4", ".mov", ".mkv", ".webm", ".avi", ".m4v",
})


def ffmpeg_path() -> str:
    p = shutil.which("ffmpeg")
    if not p:
        raise RuntimeError(
            "ffmpeg introuvable dans le PATH. installez-le avec: brew install ffmpeg"
        )
    return p


def validate_input_path(path: str) -> Optional[str]:
    if not path or not path.strip():
        return "aucun fichier selectionne"
    p = os.path.abspath(os.path.expanduser(path.strip()))
    if not os.path.isfile(p):
        return f"fichier introuvable: {p}"
    ext = os.path.splitext(p)[1].lower()
    if ext not in ALLOWED_EXTENSIONS:
        return f"extension non supportee: {ext or '(vide)'} — utilisez audio ou video courant"
    return None


def prepare_audio_wav16k_mono(input_path: str, *, boost_levels: bool = False) -> str:
    validate_err = validate_input_path(input_path)
    if validate_err:
        raise ValueError(validate_err)
    inp = os.path.abspath(os.path.expanduser(input_path.strip()))
    ff = ffmpeg_path()
    fd, out_path = tempfile.mkstemp(suffix=".wav", prefix="whispermlx_")
    os.close(fd)
    cmd = [
        ff, "-y", "-hide_banner", "-loglevel", "error",
        "-i", inp,
        "-vn",
    ]
    if boost_levels:
        cmd += ["-af", "loudnorm=I=-16:TP=-1.5:LRA=11"]
    cmd += [
        "-ac", "1", "-ar", "16000",
        "-sample_fmt", "s16",
        "-f", "wav",
        out_path,
    ]
    try:
        subprocess.run(cmd, check=True, capture_output=True, text=True)
    except subprocess.CalledProcessError as e:
        try:
            os.unlink(out_path)
        except OSError:
            pass
        err = (e.stderr or e.stdout or "").strip() or str(e)
        raise RuntimeError(f"echec ffmpeg: {err}") from e
    return out_path


def safe_unlink(path: Optional[str]) -> None:
    if not path:
        return
    try:
        os.unlink(path)
    except OSError:
        pass

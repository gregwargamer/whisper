# appel mlx_whisper sur un fichier wav pret

from typing import Any, Dict

import mlx_whisper


def transcribe_wav(wav_path: str, path_or_hf_repo: str) -> Dict[str, Any]:
    return mlx_whisper.transcribe(
        wav_path,
        path_or_hf_repo=path_or_hf_repo,
        verbose=None,
    )

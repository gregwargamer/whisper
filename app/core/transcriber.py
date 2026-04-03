# appel mlx_whisper sur un fichier wav pret

from typing import Any, Dict, Optional, Tuple, Union

import mlx_whisper


def transcribe_wav(
    wav_path: str,
    path_or_hf_repo: str,
    *,
    temperature: Union[float, Tuple[float, ...]] = (0.0, 0.2, 0.4, 0.6, 0.8, 1.0),
    condition_on_previous_text: bool = True,
    language: Optional[str] = None,
    **kwargs: Any,
) -> Dict[str, Any]:
    opts: Dict[str, Any] = dict(kwargs)
    if language:
        opts["language"] = language
    return mlx_whisper.transcribe(
        wav_path,
        path_or_hf_repo=path_or_hf_repo,
        verbose=False,
        temperature=temperature,
        condition_on_previous_text=condition_on_previous_text,
        **opts,
    )

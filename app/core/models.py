# ids des depots hf mlx pour chaque taille de modele whisper

WHISPER_MODEL_CHOICES = [
    ("tiny", "mlx-community/whisper-tiny"),
    ("base", "mlx-community/whisper-base-mlx"),
    ("small", "mlx-community/whisper-small-mlx"),
    ("medium", "mlx-community/whisper-medium-mlx"),
    ("large-v3", "mlx-community/whisper-large-v3-mlx"),
]


def hf_repo_for_label(label: str) -> str:
    for k, repo in WHISPER_MODEL_CHOICES:
        if k == label:
            return repo
    return WHISPER_MODEL_CHOICES[0][1]

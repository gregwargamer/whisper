# cache hugging face hub pour les modeles whisper mlx

import os
import shutil
from pathlib import Path
from typing import Any, Dict, List, Optional

from huggingface_hub import snapshot_download


def hf_hub_root() -> Path:
    return Path(os.environ.get("HF_HOME", os.path.expanduser("~/.cache/huggingface"))).expanduser()


def hub_models_dir() -> Path:
    return hf_hub_root() / "hub"


def dirname_to_repo_id(dirname: str) -> str:
    if not dirname.startswith("models--"):
        return dirname
    rest = dirname[len("models--") :]
    parts = rest.split("--", 1)
    if len(parts) == 2:
        return f"{parts[0]}/{parts[1]}"
    return rest


def _dir_size_bytes(p: Path) -> int:
    total = 0
    try:
        for f in p.rglob("*"):
            if f.is_file():
                total += f.stat().st_size
    except OSError:
        pass
    return total


def list_cached_whisper_models() -> List[Dict[str, Any]]:
    hub = hub_models_dir()
    if not hub.is_dir():
        return []
    out: List[Dict[str, Any]] = []
    for child in sorted(hub.iterdir(), key=lambda x: x.name):
        if not child.is_dir():
            continue
        if not child.name.startswith("models--mlx-community--whisper"):
            continue
        rid = dirname_to_repo_id(child.name)
        out.append(
            {
                "repo_id": rid,
                "path": str(child.resolve()),
                "size_bytes": _dir_size_bytes(child),
            }
        )
    return out


def delete_cached_model(repo_id: str) -> None:
    hub = hub_models_dir()
    name = "models--" + repo_id.replace("/", "--")
    target = hub / name
    if not target.is_dir():
        raise FileNotFoundError(f"modele absent du cache: {repo_id}")
    shutil.rmtree(target)


def prefetch_model(repo_id: str) -> str:
    return snapshot_download(repo_id)

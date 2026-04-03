# cli json pour swiftui (transcription mlx)

import argparse
import json
import sys
from typing import Any

from app.core.media import prepare_audio_wav16k_mono, safe_unlink, validate_input_path
from app.core.models import hf_repo_for_label
from app.core.transcriber import transcribe_wav


def _json_safe(obj: Any) -> Any:
    if obj is None or isinstance(obj, (str, bool)):
        return obj
    if isinstance(obj, int):
        return obj
    if isinstance(obj, float):
        return obj
    if isinstance(obj, dict):
        return {str(k): _json_safe(v) for k, v in obj.items()}
    if isinstance(obj, (list, tuple)):
        return [_json_safe(x) for x in obj]
    if hasattr(obj, "tolist"):
        return _json_safe(obj.tolist())
    if hasattr(obj, "item"):
        try:
            return _json_safe(obj.item())
        except Exception:
            pass
    return str(obj)


def _emit(ok: bool, **kwargs: Any) -> None:
    payload: dict[str, Any] = {"ok": ok}
    payload.update(kwargs)
    print(json.dumps(payload, ensure_ascii=False))
    sys.stdout.flush()


def cmd_transcribe(args: argparse.Namespace) -> int:
    err = validate_input_path(args.input)
    if err:
        _emit(False, error=err)
        return 1
    tmp_wav = None
    try:
        tmp_wav = prepare_audio_wav16k_mono(args.input)
        repo = hf_repo_for_label(args.model)
        result = transcribe_wav(tmp_wav, repo)
        _emit(True, result=_json_safe(result))
        return 0
    except Exception as e:
        _emit(False, error=str(e))
        return 1
    finally:
        safe_unlink(tmp_wav)


def main() -> int:
    p = argparse.ArgumentParser(prog="whispermlx")
    sub = p.add_subparsers(dest="cmd", required=True)
    t = sub.add_parser("transcribe")
    t.add_argument("--input", "-i", required=True)
    t.add_argument("--model", "-m", default="base")
    t.set_defaults(func=cmd_transcribe)
    ns = p.parse_args()
    return int(ns.func(ns))


if __name__ == "__main__":
    raise SystemExit(main())

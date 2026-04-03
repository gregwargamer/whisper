# cli json pour swiftui (transcription mlx + gestion cache modeles)

import argparse
import json
import math
import numbers
import sys
from typing import Any, Dict, Tuple, Union

from app.core.hf_cache import delete_cached_model, list_cached_whisper_models, prefetch_model
from app.core.media import prepare_audio_wav16k_mono, safe_unlink, validate_input_path
from app.core.models import hf_repo_for_label


def _json_safe(obj: Any) -> Any:
    # swift jsondecoder refuse nan/inf; python json peut les emettre sinon
    if obj is None or isinstance(obj, bool):
        return obj
    if isinstance(obj, str):
        return obj
    if isinstance(obj, numbers.Integral) and not isinstance(obj, bool):
        return int(obj)
    if isinstance(obj, numbers.Real) and not isinstance(obj, bool):
        x = float(obj)
        if math.isnan(x) or math.isinf(x):
            return None
        return x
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


def _fix_segment_start_end_for_swift(result: Dict[str, Any]) -> Dict[str, Any]:
    # json null sur start/end casse le decode swift (double non optionnel)
    segs = result.get("segments")
    if not isinstance(segs, list):
        return result
    out: list[Any] = []
    for seg in segs:
        if not isinstance(seg, dict):
            out.append(seg)
            continue
        s = dict(seg)
        for k in ("start", "end"):
            v = s.get(k)
            while hasattr(v, "item"):
                try:
                    v = v.item()
                except Exception:
                    break
            if v is None or (isinstance(v, float) and (math.isnan(v) or math.isinf(v))):
                s[k] = 0.0
        out.append(s)
    return {**result, "segments": out}


def _emit(ok: bool, **kwargs: Any) -> None:
    payload: dict[str, Any] = {"ok": ok}
    payload.update(kwargs)
    safe = _json_safe(payload)
    print(json.dumps(safe, ensure_ascii=False, allow_nan=False))
    sys.stdout.flush()


def cmd_transcribe(args: argparse.Namespace) -> int:
    try:
        from app.core.transcriber import transcribe_wav
    except Exception as e:
        _emit(False, error=f"import mlx_whisper / transcriber: {e}")
        return 1
    err = validate_input_path(args.input)
    if err:
        _emit(False, error=err)
        return 1
    tmp_wav = None
    try:
        tmp_wav = prepare_audio_wav16k_mono(args.input, boost_levels=args.boost_audio)
        repo = hf_repo_for_label(args.model)
        temp: Union[float, Tuple[float, ...]] = (0.0,) if args.greedy else (0.0, 0.2, 0.4, 0.6, 0.8, 1.0)
        lang = (args.language or "").strip() or None
        result = transcribe_wav(
            tmp_wav,
            repo,
            temperature=temp,
            condition_on_previous_text=not args.no_condition_previous,
            language=lang,
        )
        fixed = _fix_segment_start_end_for_swift(result)
        _emit(True, result=fixed)
        return 0
    except Exception as e:
        _emit(False, error=str(e))
        return 1
    finally:
        safe_unlink(tmp_wav)


def cmd_models_list(_args: argparse.Namespace) -> int:
    _emit(True, models=list_cached_whisper_models())
    return 0


def cmd_models_delete(args: argparse.Namespace) -> int:
    rid = args.repo
    if args.label:
        rid = hf_repo_for_label(args.label)
    if not rid:
        _emit(False, error="utilise --label ou --repo")
        return 1
    try:
        delete_cached_model(rid)
        _emit(True, deleted=rid)
        return 0
    except Exception as e:
        _emit(False, error=str(e))
        return 1


def cmd_translate(_args: argparse.Namespace) -> int:
    try:
        from app.core.translator import translate_result_payload
    except Exception as e:
        _emit(False, error=f"import mlx_lm / translator: {e}")
        return 1
    raw = sys.stdin.read()
    if not raw.strip():
        _emit(False, error="stdin vide (json attendu)")
        return 1
    try:
        data = json.loads(raw)
    except json.JSONDecodeError as e:
        _emit(False, error=f"json invalide: {e}")
        return 1
    if not isinstance(data, dict):
        _emit(False, error="json: objet attendu")
        return 1
    try:
        out = translate_result_payload(data)
        _emit(True, result=out)
        return 0
    except Exception as e:
        _emit(False, error=str(e))
        return 1


def cmd_models_prefetch(args: argparse.Namespace) -> int:
    rid = args.repo or hf_repo_for_label(args.label)
    try:
        path = prefetch_model(rid)
        _emit(True, path=str(path))
        return 0
    except Exception as e:
        _emit(False, error=str(e))
        return 1


def _emit_uncaught(exc: BaseException) -> None:
    try:
        print(json.dumps({"ok": False, "error": f"fatal: {exc!s}"}, ensure_ascii=False, allow_nan=False))
        sys.stdout.flush()
    except Exception:
        pass


def main() -> int:
    try:
        return _main_impl()
    except SystemExit:
        raise
    except BaseException as e:
        _emit_uncaught(e)
        return 1


def _main_impl() -> int:
    p = argparse.ArgumentParser(prog="whispermlx")
    sub = p.add_subparsers(dest="cmd", required=True)

    t = sub.add_parser("transcribe")
    t.add_argument("--input", "-i", required=True)
    t.add_argument("--model", "-m", default="base")
    t.add_argument("--language", "-l", default="", help="code iso (fr, ja, en, …) sinon detection auto")
    t.add_argument("--boost-audio", action="store_true", help="normalise le niveau sonore (flac calmes / dynamique forte)")
    t.add_argument("--no-condition-previous", action="store_true", help="moins de repetition en morceaux difficiles (par ex. musique)")
    t.add_argument("--greedy", action="store_true", help="temperature 0 uniquement (plus stable, moins creatif)")
    t.set_defaults(func=cmd_transcribe)

    m = sub.add_parser("models")
    msub = m.add_subparsers(dest="models_cmd", required=True)

    mlist = msub.add_parser("list")
    mlist.set_defaults(func=cmd_models_list)

    mdel = msub.add_parser("delete")
    mdel.add_argument("--label", default=None)
    mdel.add_argument("--repo", default=None)
    mdel.set_defaults(func=cmd_models_delete)

    mp = msub.add_parser("prefetch")
    mp.add_argument("--label", default="base")
    mp.add_argument("--repo", default=None)
    mp.set_defaults(func=cmd_models_prefetch)

    tr = sub.add_parser("translate")
    tr.set_defaults(func=cmd_translate)

    ns = p.parse_args()
    return int(ns.func(ns))


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except SystemExit:
        raise
    except BaseException as e:
        _emit_uncaught(e)
        raise SystemExit(1)

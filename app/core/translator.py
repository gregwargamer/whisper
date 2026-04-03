# traduction sous-titres via mlx_lm + lfm2.5 (liquid)

from typing import Any, Dict, List, Optional, Tuple

_MODEL: Optional[Tuple[Any, Any]] = None
MODEL_ID = "LiquidAI/LFM2.5-1.2B-Instruct-MLX-5bit"

# noms explicites pour guider le modele (evite reponses trop courtes ou ambiguës)
_LANG_NAMES: Dict[str, str] = {
    "en": "English",
    "fr": "French",
    "de": "German",
    "es": "Spanish",
    "it": "Italian",
    "pt": "Portuguese",
    "ja": "Japanese",
    "ko": "Korean",
    "zh": "Chinese",
    "ar": "Arabic",
    "nl": "Dutch",
    "pl": "Polish",
    "ru": "Russian",
    "tr": "Turkish",
    "vi": "Vietnamese",
    "hi": "Hindi",
    "sv": "Swedish",
    "da": "Danish",
    "no": "Norwegian",
    "fi": "Finnish",
    "cs": "Czech",
    "el": "Greek",
    "he": "Hebrew",
    "th": "Thai",
    "id": "Indonesian",
    "uk": "Ukrainian",
}


def _target_label(code: str) -> str:
    c = (code or "").strip().lower()
    return _LANG_NAMES.get(c, c or "the requested target language")


def _max_tokens_for_input(text: str) -> int:
    # sous-titres longs ou scripts cjk: budget large pour ne pas couper la sortie
    n = len(text)
    return min(4096, max(640, n * 3 + 256))


def _lazy_model() -> Tuple[Any, Any]:
    global _MODEL
    if _MODEL is None:
        from mlx_lm import load

        _MODEL = load(MODEL_ID)
    return _MODEL


def _strip_translation(s: str) -> str:
    t = s.strip()
    if (t.startswith('"') and t.endswith('"')) or (t.startswith("'") and t.endswith("'")):
        t = t[1:-1].strip()
    return t


def translate_text(text: str, *, target_lang: str, source_lang: Optional[str] = None) -> str:
    if not text.strip():
        return text
    model, tokenizer = _lazy_model()
    from mlx_lm import generate
    from mlx_lm.sample_utils import make_logits_processors, make_sampler

    tgt = _target_label(target_lang)
    src = (source_lang or "").strip()
    src_hint = f"From {_target_label(src)}. " if src else ""
    # court et direct: moins le modele cite les consignes a la place de la traduction
    user = (
        f"{src_hint}Translate into {tgt}. "
        "Give only the translated words, nothing before or after. "
        "Translate the full passage completely (do not shorten or skip lines). "
        "Keep line breaks as in the source.\n\n"
        f"{text}"
    )
    messages = [
        {
            "role": "system",
            "content": (
                "You translate subtitles. Reply with the translation only: no titles, "
                "no 'here is', no quotes, no language names, no explanations. "
                "Never truncate: translate every sentence to the end."
            ),
        },
        {"role": "user", "content": user},
    ]
    if tokenizer.chat_template is None:
        prompt = user
    else:
        prompt = tokenizer.apply_chat_template(messages, tokenize=False, add_generation_prompt=True)
    mt = _max_tokens_for_input(text)
    sampler = make_sampler(temp=0.15, top_k=50, top_p=0.15)
    logits_processors = make_logits_processors(repetition_penalty=1.02)
    out = generate(
        model,
        tokenizer,
        prompt=prompt,
        max_tokens=mt,
        sampler=sampler,
        logits_processors=logits_processors,
        verbose=False,
    )
    return _strip_translation(str(out))


def _chunks_plain_text(txt: str) -> List[str]:
    # decoupe les gros blocs (paragraphes puis paquets de lignes)
    t = txt.strip()
    if len(t) <= 4000:
        return [t]
    blocks = [b.strip() for b in t.split("\n\n") if b.strip()]
    if blocks and all(len(b) <= 4500 for b in blocks):
        return blocks
    lines = t.split("\n")
    chunks: List[str] = []
    buf: List[str] = []
    cur = 0
    for line in lines:
        add = len(line) + (1 if buf else 0)
        if buf and cur + add > 3200:
            chunks.append("\n".join(buf))
            buf = [line]
            cur = len(line)
        else:
            buf.append(line)
            cur += add
    if buf:
        chunks.append("\n".join(buf))
    return chunks if chunks else [t]


def translate_result_payload(data: Dict[str, Any]) -> Dict[str, Any]:
    target = str(data.get("target_lang", "en")).strip() or "en"
    source = (data.get("source_lang") or None)
    if source is not None:
        source = str(source).strip() or None
    segments_in = data.get("segments")
    text_in = data.get("text")

    if isinstance(segments_in, list) and len(segments_in) > 0:
        segs_out: List[Dict[str, Any]] = []
        for seg in segments_in:
            if not isinstance(seg, dict):
                continue
            st = float(seg.get("start", 0.0))
            en = float(seg.get("end", 0.0))
            tx = str(seg.get("text") or "")
            translated = translate_text(tx, target_lang=target, source_lang=source)
            segs_out.append({"start": st, "end": en, "text": translated})
        joined = "\n".join(str(s.get("text", "")).strip() for s in segs_out if str(s.get("text", "")).strip())
        return {"text": joined, "segments": segs_out}

    txt = str(text_in or "").strip()
    if not txt:
        return {"text": "", "segments": []}
    parts = _chunks_plain_text(txt)
    if len(parts) == 1:
        one = translate_text(parts[0], target_lang=target, source_lang=source)
        return {"text": one, "segments": []}
    translated_parts = [translate_text(p, target_lang=target, source_lang=source) for p in parts]
    sep = "\n\n" if "\n\n" in txt else "\n"
    return {"text": sep.join(translated_parts), "segments": []}

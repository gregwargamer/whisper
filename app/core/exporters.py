# export txt srt vtt depuis le resultat whisper

from typing import Any, Dict, List


def _sec_to_srt_time(t: float) -> str:
    if t < 0:
        t = 0.0
    total_ms = int(round(t * 1000))
    h = total_ms // 3600000
    total_ms %= 3600000
    m = total_ms // 60000
    total_ms %= 60000
    s = total_ms // 1000
    ms = total_ms % 1000
    return f"{h:02d}:{m:02d}:{s:02d},{ms:03d}"


def _sec_to_vtt_time(t: float) -> str:
    if t < 0:
        t = 0.0
    total_ms = int(round(t * 1000))
    h = total_ms // 3600000
    total_ms %= 3600000
    m = total_ms // 60000
    total_ms %= 60000
    s = total_ms // 1000
    ms = total_ms % 1000
    return f"{h:02d}:{m:02d}:{s:02d}.{ms:03d}"


def segments_list(result: Dict[str, Any]) -> List[Dict[str, Any]]:
    segs = result.get("segments")
    if not isinstance(segs, list):
        return []
    out: List[Dict[str, Any]] = []
    for s in segs:
        if isinstance(s, dict) and "start" in s and "end" in s and "text" in s:
            out.append(s)
    return out


def to_plain_text(result: Dict[str, Any]) -> str:
    t = result.get("text")
    if isinstance(t, str) and t.strip():
        return t.strip()
    parts = []
    for seg in segments_list(result):
        txt = seg.get("text", "")
        if isinstance(txt, str) and txt.strip():
            parts.append(txt.strip())
    return "\n".join(parts) if parts else ""


def to_srt(result: Dict[str, Any]) -> str:
    lines: List[str] = []
    segs = segments_list(result)
    if not segs:
        txt = to_plain_text(result)
        return f"1\n{_sec_to_srt_time(0.0)} --> {_sec_to_srt_time(10.0)}\n{txt}\n" if txt else ""
    for i, seg in enumerate(segs, start=1):
        start = float(seg["start"])
        end = float(seg["end"])
        if end <= start:
            end = start + 0.02
        text = str(seg.get("text", "")).strip()
        lines.append(str(i))
        lines.append(f"{_sec_to_srt_time(start)} --> {_sec_to_srt_time(end)}")
        lines.append(text)
        lines.append("")
    return "\n".join(lines).rstrip() + "\n"


def to_vtt(result: Dict[str, Any]) -> str:
    lines = ["WEBVTT", ""]
    segs = segments_list(result)
    if not segs:
        txt = to_plain_text(result)
        if not txt:
            return "WEBVTT\n\n"
        return f"WEBVTT\n\n{_sec_to_vtt_time(0.0)} --> {_sec_to_vtt_time(10.0)}\n{txt}\n"
    for seg in segs:
        start = float(seg["start"])
        end = float(seg["end"])
        if end <= start:
            end = start + 0.02
        text = str(seg.get("text", "")).strip()
        lines.append(f"{_sec_to_vtt_time(start)} --> {_sec_to_vtt_time(end)}")
        lines.append(text)
        lines.append("")
    return "\n".join(lines)

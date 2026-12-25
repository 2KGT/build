# version: 1.0.0 | 2026-12-15 | DÙNG CHUNG — file này GIỐNG HỆT ở repo build và repo kho (2KGT.github.io)
# .github/scripts/gemini.py
"""
gemini.py — MỌI cuộc gọi Gemini của hệ thống thông báo nằm ở đây (văn bản + giọng đọc).
notify.py ở cả hai repo chỉ gọi gemini.text() / gemini.tts_wav(), không tự gọi API.

XOAY KEY CHẴN/LẺ — để hai repo không giành cùng một key rồi cùng dính 429
  Khoá đánh số theo hậu tố:  GEMINI_API_KEY = 0, GEMINI_API_KEY1 = 1 … GEMINI_API_KEY9 = 9
  GEMINI_KEY_LANE=odd   → dùng 1,3,5,7,9 trước; hết hạn mức mới mượn 0,2,4,6,8   (repo build)
  GEMINI_KEY_LANE=even  → dùng 0,2,4,6,8 trước; hết hạn mức mới mượn 1,3,5,7,9   (repo kho)
  để trống / all        → 0…9 theo thứ tự
  Key báo 429 bị nghỉ 60 giây (theo từng model) rồi tự dùng lại.

Biến môi trường khác (không bắt buộc)
  GEMINI_MODEL           ép dùng 1 model cho mọi việc
  MODEL_FAST / MODEL_SMART   model ưu tiên cho việc nhẹ / việc cần phân tích
  TTS_MODEL, TTS_VOICE   model + giọng đọc (mặc định gemini-2.5-flash-preview-tts, giọng Kore)

Model mặc định giống worker.js: không dùng gemini-flash-latest (từng treo 20 giây).
"""
import base64
import json
import os
import time
import urllib.error
import urllib.request
import wave

FAST_MODELS = ["gemini-flash-lite-latest", "gemini-3.1-flash-lite", "gemini-3.5-flash"]
SMART_MODELS = ["gemini-3.5-flash", "gemini-flash-lite-latest", "gemini-3.1-flash-lite"]
TTS_MODELS = ["gemini-2.5-flash-preview-tts", "gemini-3.1-flash-tts-preview"]
BLOCK_SECONDS = 60
_BLOCKED = {}          # (số key, slot) -> thời điểm được thử lại


def keys():
    """[(số thứ tự, khoá)] theo làn GEMINI_KEY_LANE: làn của mình trước, làn còn lại làm dự phòng."""
    found = []
    for n in range(10):
        v = os.environ.get("GEMINI_API_KEY" + ("" if n == 0 else str(n)), "").strip()
        if v:
            found.append((n, v))
    lane = os.environ.get("GEMINI_KEY_LANE", "").strip().lower()
    if lane in ("odd", "even"):
        mine = 1 if lane == "odd" else 0
        found = [p for p in found if p[0] % 2 == mine] + [p for p in found if p[0] % 2 != mine]
    out, seen = [], set()
    for n, v in found:
        if v not in seen:
            seen.add(v)
            out.append((n, v))
    return out


def has_keys():
    return bool(keys())


def models_for(tier="smart"):
    """GEMINI_MODEL ép 1 model; MODEL_SMART / MODEL_FAST đặt model đầu; còn lại theo danh sách mặc định."""
    base = SMART_MODELS if tier == "smart" else FAST_MODELS
    forced = os.environ.get("GEMINI_MODEL", "").strip()
    if forced:
        return list(dict.fromkeys([forced] + FAST_MODELS + SMART_MODELS))
    first = os.environ.get("MODEL_SMART" if tier == "smart" else "MODEL_FAST", "").strip()
    return list(dict.fromkeys(([first] if first else []) + base))


def post(model, body, slot, timeout=12):
    """generateContent; thử lần lượt các key theo làn, key 429 nghỉ 60s. Trả JSON hoặc ném lỗi cuối."""
    last = RuntimeError("không có GEMINI_API_KEY")
    for n, key in keys():
        if time.time() < _BLOCKED.get((n, slot), 0):
            continue
        req = urllib.request.Request(
            f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent",
            data=body, method="POST",
            headers={"Content-Type": "application/json", "x-goog-api-key": key})
        try:
            with urllib.request.urlopen(req, timeout=timeout) as r:
                return json.loads(r.read().decode("utf-8"))
        except urllib.error.HTTPError as e:
            last = e
            if e.code == 429:
                _BLOCKED[(n, slot)] = time.time() + BLOCK_SECONDS
                print(f"↪️  Gemini key #{n} hết hạn mức ({slot}) — chuyển key kế")
                continue
            raise
    raise last


def text(prompt, tier="smart", max_tokens=700, temperature=0.2, timeout=12):
    """Sinh văn bản; thử lần lượt các model. Trả chuỗi hoặc None (không có key / lỗi / bị cắt dở)."""
    if not has_keys():
        return None
    for model in models_for(tier):
        body = json.dumps({"contents": [{"parts": [{"text": prompt}]}],
                           "generationConfig": {"temperature": temperature, "maxOutputTokens": max_tokens,
                                               "thinkingConfig": {"thinkingBudget": 0}}}).encode("utf-8")
        try:
            data = post(model, body, model, timeout)
            cand = data["candidates"][0]
            if cand.get("finishReason", "STOP") != "STOP":
                print(f"ℹ️  AI ({model}) trả dở dang ({cand.get('finishReason')}).")
                continue
            out = "".join(p.get("text", "") for p in cand["content"]["parts"]).strip()
            if out:
                return out
        except Exception as e:
            print(f"ℹ️  AI ({model}) không dùng được ({type(e).__name__}).")
    return None


def tts_wav(speech, out_wav):
    """Giọng đọc → WAV (PCM 24 kHz mono, Telegram sendVoice hiển thị thành tin thoại). True nếu thành công."""
    if not has_keys():
        return False
    first = os.environ.get("TTS_MODEL", "").strip() or os.environ.get("GEMINI_TTS_MODEL", "").strip()
    voice = os.environ.get("TTS_VOICE", "").strip() or os.environ.get("GEMINI_VOICE", "").strip() or "Kore"
    for model in dict.fromkeys(([first] if first else []) + TTS_MODELS):
        body = json.dumps({
            "contents": [{"parts": [{"text": f"Đọc tự nhiên, ấm áp, tốc độ vừa phải: {speech}"}]}],
            "generationConfig": {"responseModalities": ["AUDIO"],
                                 "speechConfig": {"voiceConfig": {"prebuiltVoiceConfig": {"voiceName": voice}}}}}).encode()
        try:
            data = post(model, body, "tts:" + model, 40)
            part = next(p for p in data["candidates"][0]["content"]["parts"] if p.get("inlineData") or p.get("inline_data"))
            pcm = base64.b64decode((part.get("inlineData") or part.get("inline_data"))["data"])
            with wave.open(out_wav, "wb") as w:
                w.setnchannels(1); w.setsampwidth(2); w.setframerate(24000); w.writeframes(pcm)
            return True
        except Exception as e:
            print(f"ℹ️  Gemini TTS ({model}) lỗi: {type(e).__name__}")
    return False

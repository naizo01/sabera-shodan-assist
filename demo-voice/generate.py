#!/usr/bin/env python3
"""見本の台本（app/lib/scripts.dart）の全行を Gemini の合成音声にして、
ひな形の page.html に埋め込み、1 ファイルで動く index.html を書き出す。

使い方: python3 demo-voice/generate.py
キーはプロジェクト直下の .env の GEMINI_API_KEY。MP3 にするのに ffmpeg を使う。
作った音声は audio/ に残るので、2 回目からは台本で変わった行だけを作る。
"""

import array
import base64
import hashlib
import io
import json
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
import wave
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
AUDIO = HERE / "audio"

MODEL = "gemini-3.8-flash-tts"
URL = f"https://generativelanguage.googleapis.com/v1beta/models/{MODEL}:generateContent"

# 声。話者が聞き分けやすいよう、営業は女声、客は男声にしている。入れ替えるならここ。
VOICES = {"seller": "Kore", "customer": "Charon"}

# ページに出す順。発表で使う 1 分版を先頭にする。
SCRIPTS = [
    ("oneMinute", "1 分版"),
    ("threeMinutes", "3 分版"),
    ("coldCustomer", "冷めた客"),
    ("contactFirstTime", "コンタクトレンズ"),
]

def read_scripts() -> dict[str, list[tuple[str, str]]]:
    """scripts.dart から、台本ごとの（話者、台詞）を読む。"""
    source = (ROOT / "app/lib/scripts.dart").read_text(encoding="utf-8")
    found = {}
    for name, body in re.findall(r"const (\w+) = \[(.*?)\n\];", source, re.S):
        found[name] = re.findall(
            r"ScriptLine\(\s*(seller|customer),\s*'([^']*)'", body
        )
    return found


def spoken(text: str) -> str:
    """読み上げ用の文。読み違えやすい商品名をカナにし、和文と英数字の間の空白を詰める。"""
    text = text.replace("SABERA", "サベラ")
    return re.sub(r"(?<=[^\x00-\x7f]) (?=[\x21-\x7e])|(?<=[\x21-\x7e]) (?=[^\x00-\x7f])", "", text)


def api_key() -> str:
    for line in (ROOT / ".env").read_text(encoding="utf-8").splitlines():
        if line.startswith("GEMINI_API_KEY="):
            return line.split("=", 1)[1].strip().strip("\"'")
    sys.exit(".env に GEMINI_API_KEY がありません。")


def synth(key: str, voice: str, text: str) -> tuple[bytes, int]:
    """1 行を読ませて、PCM16 の音とサンプリング周波数を返す。

    渡すのは台詞だけ。「店員らしく」のような読み方の指示を前に付けると、
    このモデルは指示の文まで読み上げる。システム指示も受け付けない。
    """
    body = json.dumps(
        {
            "contents": [{"parts": [{"text": spoken(text)}]}],
            "generationConfig": {
                "responseModalities": ["AUDIO"],
                "speechConfig": {
                    "voiceConfig": {"prebuiltVoiceConfig": {"voiceName": voice}}
                },
            },
        }
    ).encode()
    last = ""
    for attempt in range(6):
        request = urllib.request.Request(
            URL,
            data=body,
            headers={"x-goog-api-key": key, "Content-Type": "application/json"},
        )
        try:
            with urllib.request.urlopen(request, timeout=120) as response:
                reply = json.load(response)
        except urllib.error.HTTPError as error:
            last = f"HTTP {error.code}: {error.read().decode(errors='replace')[:400]}"
            if error.code not in (429, 500, 503):
                raise RuntimeError(last) from None
            time.sleep(10 * (attempt + 1))
            continue
        except (urllib.error.URLError, TimeoutError) as error:
            last = str(error)
            time.sleep(5)
            continue
        try:
            part = reply["candidates"][0]["content"]["parts"][0]["inlineData"]
        except (KeyError, IndexError):
            # 短い台詞で、まれに音が返らないことがある。もう一度頼む。
            last = "音が返りませんでした: " + json.dumps(reply, ensure_ascii=False)[:400]
            time.sleep(2)
            continue
        rate = re.search(r"rate=(\d+)", part.get("mimeType", ""))
        return unwrap(base64.b64decode(part["data"]), int(rate.group(1)) if rate else 24000)
    raise RuntimeError(f"「{text}」を作れませんでした。{last}")


def unwrap(data: bytes, rate: int) -> tuple[bytes, int]:
    """音が WAV の形で返ってきたら、中の音だけを取り出す。

    そのまま音として読むと、頭のヘッダと末尾の C2PA の情報が雑音になって鳴る。
    """
    if data[:4] != b"RIFF":
        return data, rate
    with wave.open(io.BytesIO(data), "rb") as audio:
        return audio.readframes(audio.getnframes()), audio.getframerate()


def trim(pcm: bytes, rate: int) -> bytes:
    """前後の無音を落とす。ボタンを押してすぐ声が出るようにする。

    両端は 5 ミリ秒かけて音量を 0 に寄せる。波形の途中で切ると、切り口がプチッと鳴る。
    """
    samples = array.array("h", pcm)
    loud = [i for i, s in enumerate(samples) if abs(s) > 400]
    if not loud:
        return pcm
    start = max(0, loud[0] - rate // 20)
    end = min(len(samples), loud[-1] + rate // 5)
    cut = samples[start:end]
    fade = min(rate // 200, len(cut) // 2)
    for i in range(fade):
        cut[i] = cut[i] * i // fade
        cut[-1 - i] = cut[-1 - i] * i // fade
    return cut.tobytes()


def mp3_data_uri(path: Path) -> str:
    """WAV を MP3 に縮めて、HTML に埋め込める形にする。"""
    done = subprocess.run(
        ["ffmpeg", "-loglevel", "error", "-i", str(path), "-b:a", "64k", "-f", "mp3", "pipe:1"],
        capture_output=True,
        check=True,
    )
    return "data:audio/mpeg;base64," + base64.b64encode(done.stdout).decode()


def main() -> None:
    key = api_key()
    AUDIO.mkdir(exist_ok=True)
    scripts = read_scripts()

    pages = []
    jobs = {}  # ファイル名 → (声、台詞)
    for name, title in SCRIPTS:
        lines = []
        for speaker, text in scripts[name]:
            voice = VOICES[speaker]
            digest = hashlib.sha1(f"{MODEL}|{voice}|{text}".encode()).hexdigest()
            clip = digest[:12]
            jobs[f"{clip}.wav"] = (voice, text)
            lines.append({"speaker": speaker, "text": text, "clip": clip})
        pages.append({"title": title, "lines": lines})

    todo = {f: job for f, job in jobs.items() if not (AUDIO / f).exists()}
    print(f"{len(jobs)} 種類の台詞のうち、{len(todo)} 個を作ります。")

    def make(item: tuple[str, tuple[str, str]]) -> str:
        file, (voice, text) = item
        pcm, rate = synth(key, voice, text)
        with wave.open(str(AUDIO / file), "wb") as out:
            out.setnchannels(1)
            out.setsampwidth(2)
            out.setframerate(rate)
            out.writeframes(trim(pcm, rate))
        return text

    with ThreadPoolExecutor(max_workers=4) as pool:
        for count, text in enumerate(pool.map(make, todo.items()), 1):
            print(f"  {count}/{len(todo)} {text}")

    clips = {}
    for page in pages:
        for line in page["lines"]:
            path = AUDIO / f"{line['clip']}.wav"
            with wave.open(str(path), "rb") as audio:
                line["seconds"] = round(audio.getnframes() / audio.getframerate(), 2)
            clips[line["clip"]] = mp3_data_uri(path)

    # 同じ台詞は台本をまたいで 1 つの音声を使い回すので、音声は台本と分けて持つ。
    data = (
        f"window.CLIPS = {json.dumps(clips)};\n"
        f"window.SCRIPTS = {json.dumps(pages, ensure_ascii=False)};"
    ).replace("</", "<\\/")
    page_html = (HERE / "page.html").read_text(encoding="utf-8")
    first_line, rest = page_html.split("\n", 1)
    rest = rest.split("\n", 1)[1]  # ひな形の説明の行は、書き出す側には残さない
    out = HERE / "index.html"
    out.write_text(
        f"{first_line}\n<!-- generate.py が書き出す。直すのは page.html。 -->\n"
        + rest.replace("/*DATA*/", data),
        encoding="utf-8",
    )
    for page in pages:
        total = sum(line["seconds"] for line in page["lines"])
        print(f"{page['title']}: {len(page['lines'])} 行、声だけで {total:.0f} 秒")
    print(f"{out}（{out.stat().st_size / 1e6:.1f} MB）")

if __name__ == "__main__":
    main()

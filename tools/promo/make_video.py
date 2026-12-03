"""Builds the Solar Wind Lab promo video from the recorded app clips.

    .runtime/promo-venv/Scripts/python tools/promo/make_video.py [tts|render|all]

Inputs : tools/promo/storyboard.json, .runtime/promo/clips/<clip>.avi (tools/promo/director.gd under Movie Maker)
Outputs: build/promo/  SolarWindLab-promo.mp4 (voice), -novoice.mp4, .srt, narration.wav, narration.txt
Needs  : edge-tts (free Microsoft Edge voices, online), imageio-ffmpeg, pillow, numpy.
"""
import asyncio
import json
import math
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
BOARD = json.loads((ROOT / "tools/promo/storyboard.json").read_text(encoding="utf-8"))
CLIPS = ROOT / ".runtime/promo/clips"
VOICE = ROOT / ".runtime/promo/voice"
OUT = ROOT / "build/promo"
FONT = str(ROOT / "assets/fonts/NotoSansKR.ttf")
W, H = BOARD["size"]
FPS = BOARD["fps"]
RATE = 48000
LEAD = 0.45  # narration starts this long after its scene
TAIL = 0.9   # and the scene lasts this long after the narration ends
XFADE = 10   # frames of cross-fade between scenes
ACCENT = (98, 161, 247)
AMBER = (232, 176, 74)


def ffmpeg() -> str:
    import imageio_ffmpeg
    return imageio_ffmpeg.get_ffmpeg_exe()


def font(size: int, weight: str = "Regular") -> ImageFont.FreeTypeFont:
    f = ImageFont.truetype(FONT, size)
    f.set_variation_by_name(weight)
    return f


# ---------- voice ----------

async def _speak(text: str, path: Path) -> None:
    import edge_tts
    await edge_tts.Communicate(text, BOARD["voice"], rate=BOARD["rate"]).save(str(path))


def decode(path: Path) -> np.ndarray:
    raw = subprocess.run([ffmpeg(), "-loglevel", "error", "-i", str(path), "-f", "f32le", "-ac", "1", "-ar", str(RATE), "-"],
                         check=True, capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.float32)


def tts() -> None:
    VOICE.mkdir(parents=True, exist_ok=True)
    for scene in BOARD["scenes"]:
        if not scene["say"]:
            continue
        path = VOICE / f"{scene['id']}.mp3"
        stamp = VOICE / f"{scene['id']}.txt"
        key = f"{BOARD['voice']}|{BOARD['rate']}|{scene['say']}"
        if path.exists() and stamp.exists() and stamp.read_text(encoding="utf-8") == key:
            continue
        asyncio.run(_speak(scene["say"], path))
        stamp.write_text(key, encoding="utf-8")
        print(f"voice {scene['id']}: {len(decode(path)) / RATE:.1f} s")


def timeline() -> list:
    """Scenes with start, duration (s) and their voice samples."""
    t = 0.0
    out = []
    for scene in BOARD["scenes"]:
        voice = decode(VOICE / f"{scene['id']}.mp3") if scene["say"] else np.zeros(0, np.float32)
        duration = max(scene["min"], LEAD + len(voice) / RATE + TAIL)
        duration = math.ceil(duration * FPS) / FPS
        out.append({**scene, "start": t, "duration": duration, "voice": voice})
        t += duration
    return out


# ---------- overlays ----------

def rounded(draw: ImageDraw.ImageDraw, box, radius, fill) -> None:
    draw.rounded_rectangle(box, radius=radius, fill=fill)


def band() -> Image.Image:
    """Dark gradient at the bottom for captions."""
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    top = 760
    grad = np.zeros((H - top, W, 4), np.uint8)
    alpha = (np.linspace(0, 1, H - top) ** 1.4 * 225).astype(np.uint8)
    grad[..., 3] = alpha[:, None]
    grad[..., :3] = (8, 11, 16)
    img.paste(Image.fromarray(grad, "RGBA"), (0, top))
    return img


def caption_layer(scene: dict) -> Image.Image:
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    lines = [line for line in scene["caption"].split("\n") if line]
    body = font(40, "Medium")
    line_h = 58
    y = H - 64 - line_h * len(lines)
    if scene.get("tag"):
        tag_font = font(28, "Bold")
        tw = d.textlength(scene["tag"], font=tag_font)
        ty = y - 62
        rounded(d, (96, ty, 96 + tw + 40, ty + 46), 23, (36, 58, 88, 235))
        d.text((116, ty + 5), scene["tag"], font=tag_font, fill=(*ACCENT, 255))
    for i, line in enumerate(lines):
        # A soft shadow keeps the text legible over bright light-theme footage.
        d.text((98, y + i * line_h + 2), line, font=body, fill=(0, 0, 0, 170))
        d.text((96, y + i * line_h), line, font=body, fill=(244, 246, 250, 255))
    return img


def title_layer(scene: dict) -> Image.Image:
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    big, small = font(132, "Bold"), font(54, "Medium")
    name, sub = scene["title"]
    cy = 400
    tw = d.textlength(name, font=big)
    d.text(((W - tw) / 2, cy - 110), name, font=big, fill=(244, 246, 250, 255))
    sw = d.textlength(sub, font=small)
    d.text(((W - sw) / 2, cy + 84), sub, font=small, fill=(*ACCENT, 255))
    d.rounded_rectangle(((W - 120) / 2, cy + 62, (W + 120) / 2, cy + 68), radius=3, fill=(*AMBER, 255))
    return img


def card_layers(scene: dict) -> list:
    layers = []
    f = font(40, "Bold")
    for i, text in enumerate(scene["cards"]):
        img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        x, y = 96, 250 + i * 128
        tw = d.textlength(text, font=f)
        rounded(d, (x, y, x + tw + 110, y + 96), 18, (17, 21, 28, 232))
        rounded(d, (x, y, x + 10, y + 96), 5, (*ACCENT, 255))
        d.ellipse((x + 36, y + 40, x + 52, y + 56), fill=(*AMBER, 255))
        d.text((x + 72, y + 21), text, font=f, fill=(244, 246, 250, 255))
        layers.append(img)
    return layers


def end_layer(scene: dict) -> Image.Image:
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    name, sub, meta, note = scene["end"]
    rows = [(name, font(112, "Bold"), (244, 246, 250), 330), (sub, font(52, "Medium"), ACCENT, 512),
            (meta, font(34, "Regular"), (176, 183, 194), 612), (note, font(26, "Regular"), (133, 141, 153), 930)]
    for text, f, colour, y in rows:
        tw = d.textlength(text, font=f)
        d.text(((W - tw) / 2, y), text, font=f, fill=(*colour, 255))
    d.rounded_rectangle(((W - 120) / 2, 488, (W + 120) / 2, 494), radius=3, fill=(*AMBER, 255))
    return img


# ---------- video ----------

def read_clip(name: str, offset: float, frames: int):
    path = CLIPS / f"{name}.avi"
    import imageio_ffmpeg
    total, secs = imageio_ffmpeg.count_frames_and_secs(str(path))
    start = offset if offset >= 0 else max(0.0, secs + offset)
    proc = subprocess.Popen([ffmpeg(), "-loglevel", "error", "-ss", f"{start:.3f}", "-i", str(path), "-frames:v", str(frames),
                             "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], stdout=subprocess.PIPE)
    last = None
    for _ in range(frames):
        raw = proc.stdout.read(W * H * 3)
        if len(raw) == W * H * 3:
            last = Image.frombytes("RGB", (W, H), raw)
        yield last  # holds the last frame when the clip is shorter than the scene
    proc.stdout.close()
    proc.wait()


def ease(u: float) -> float:
    u = min(max(u, 0.0), 1.0)
    return u * u * (3 - 2 * u)


def fade(t: float, start: float, length: float = 0.35) -> float:
    return ease((t - start) / length)


def with_alpha(layer: Image.Image, a: float) -> Image.Image:
    if a >= 0.999:
        return layer
    out = layer.copy()
    out.putalpha(layer.getchannel("A").point(lambda v: int(v * a)))
    return out


def render() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    scenes = timeline()
    total = sum(s["duration"] for s in scenes)
    print(f"total {total:.1f} s")
    video = OUT / "SolarWindLab-promo-novoice.mp4"
    enc = subprocess.Popen([ffmpeg(), "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS),
                            "-i", "-", "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p",
                            "-movflags", "+faststart", str(video)], stdin=subprocess.PIPE)
    gradient = band()
    previous = None
    for index, scene in enumerate(scenes):
        frames = round(scene["duration"] * FPS)
        cap = caption_layer(scene) if scene["caption"] else None
        title = title_layer(scene) if scene.get("title") else None
        cards = card_layers(scene) if scene.get("cards") else []
        end = end_layer(scene) if scene.get("end") else None
        f0, f1 = scene["focus"]
        for i, src in enumerate(read_clip(scene["clip"], scene["offset"], frames)):
            t = i / FPS
            u = ease(i / max(frames - 1, 1))
            box = tuple(a + (b - a) * u for a, b in zip(f0, f1))
            frame = src.resize((W, H), Image.BICUBIC, box=box).convert("RGBA")
            if end is not None:
                frame = frame.filter(ImageFilter.GaussianBlur(14))
                veil = Image.new("RGBA", (W, H), (8, 11, 16, int(215 * fade(t, 0, 0.6))))
                frame.alpha_composite(veil)
                frame.alpha_composite(with_alpha(end, fade(t, 0.3, 0.6)))
            if title is not None:
                a = fade(t, 0.2, 0.8)
                frame.alpha_composite(Image.new("RGBA", (W, H), (8, 11, 16, int(150 * a))))
                frame.alpha_composite(with_alpha(title, a))
            for k, card in enumerate(cards):
                frame.alpha_composite(with_alpha(card, fade(t, 0.5 + 0.9 * k, 0.45)))
            if cap is not None:
                a = fade(t, 0.15) * (1 - fade(t, scene["duration"] - 0.35, 0.3))
                frame.alpha_composite(with_alpha(gradient, max(a, 0.0)))
                frame.alpha_composite(with_alpha(cap, max(a, 0.0)))
            frame = frame.convert("RGB")
            if index == 0 and i < 15:  # fade in from black
                frame = Image.blend(Image.new("RGB", (W, H)), frame, i / 15)
            if previous is not None and i < XFADE:
                frame = Image.blend(previous, frame, (i + 1) / (XFADE + 1))
            if index == len(scenes) - 1 and i >= frames - 20:  # fade out
                frame = Image.blend(frame, Image.new("RGB", (W, H)), (i - (frames - 20) + 1) / 20)
            enc.stdin.write(frame.tobytes())
            last = frame
        previous = last
        print(f"scene {scene['id']}: {scene['duration']:.1f} s")
    enc.stdin.close()
    enc.wait()

    # Narration track, subtitles and the narration script.
    audio = np.zeros(int(total * RATE) + RATE, np.float32)
    srt, script = [], []
    for scene in scenes:
        at = int((scene["start"] + LEAD) * RATE)
        voice = scene["voice"]
        audio[at:at + len(voice)] += voice
        if scene["caption"]:
            a, b = scene["start"] + 0.2, scene["start"] + scene["duration"] - 0.25
            srt.append(f"{len(srt) + 1}\n{stamp(a)} --> {stamp(b)}\n{scene['caption']}\n")
        if scene["say"]:
            script.append(f"[{stamp(scene['start'] + LEAD)[:8]}] {scene['say']}")
    peak = float(np.max(np.abs(audio))) or 1.0
    pcm = (audio / peak * 0.89 * 32767).astype(np.int16)
    narration = OUT / "narration.wav"
    with wave.open(str(narration), "wb") as wav:
        wav.setnchannels(1); wav.setsampwidth(2); wav.setframerate(RATE); wav.writeframes(pcm.tobytes())
    (OUT / "SolarWindLab-promo.srt").write_text("\n".join(srt), encoding="utf-8")
    (OUT / "narration.txt").write_text("\n".join(script) + "\n", encoding="utf-8")
    subprocess.run([ffmpeg(), "-loglevel", "error", "-y", "-i", str(video), "-i", str(narration), "-c:v", "copy", "-c:a", "aac",
                    "-b:a", "192k", "-shortest", "-movflags", "+faststart", str(OUT / "SolarWindLab-promo.mp4")], check=True)
    print("wrote", OUT / "SolarWindLab-promo.mp4")


def stamp(seconds: float) -> str:
    ms = int(round(seconds * 1000))
    return f"{ms // 3600000:02d}:{ms // 60000 % 60:02d}:{ms // 1000 % 60:02d},{ms % 1000:03d}"


if __name__ == "__main__":
    step = sys.argv[1] if len(sys.argv) > 1 else "all"
    if step in ("tts", "all"):
        tts()
    if step in ("render", "all"):
        render()

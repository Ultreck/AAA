"""Generate placeholder voiceover lines for the NOIR ad with Kokoro TTS (open source, Apache-2.0).

Setup (once):
    python3 -m venv venv && ./venv/bin/pip install kokoro-onnx soundfile
    curl -LO https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/kokoro-v1.0.onnx
    curl -LO https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/voices-v1.0.bin
Run:
    ./venv/bin/python generate_voiceover.py            # female voice (af_bella)
    ./venv/bin/python generate_voiceover.py bm_george  # deep British male
Writes vo1.wav vo2.wav vo3.wav vo_end.wav; put them next to your clips.
Edit LINES / END_WORD / END_LINE to match the COPY section of the build script.
"""
import sys
import numpy as np
import soundfile as sf
from kokoro_onnx import Kokoro

LINES = {"vo1": "Born in darkness.", "vo2": "Awakened by gold.", "vo3": "Made for after midnight."}
END_WORD, END_LINE = "Noir.", "Wear the night."
VOICE = sys.argv[1] if len(sys.argv) > 1 else "af_bella"
SPEED = 0.72 if VOICE.startswith("a") else 0.82   # slow, intimate delivery
PAUSE = 0.55                                       # seconds between "Noir." and the tagline

k = Kokoro("kokoro-v1.0.onnx", "voices-v1.0.bin")
lang = "en-gb" if VOICE.startswith("b") else "en-us"

def say(text, speed):
    x, sr = k.create(text, voice=VOICE, speed=speed, lang=lang)
    idx = np.where(np.abs(x) > 10 ** (-45 / 20))[0]           # trim silence
    return x[max(idx[0] - 240, 0): idx[-1] + 2400], sr

for name, text in LINES.items():
    x, sr = say(text, SPEED)
    sf.write(f"{name}.wav", x, sr)
a, sr = say(END_WORD, SPEED * 0.9)
b, _ = say(END_LINE, SPEED)
sf.write("vo_end.wav", np.concatenate([a, np.zeros(int(PAUSE * sr)), b]), sr)
print("Wrote vo1.wav vo2.wav vo3.wav vo_end.wav with voice", VOICE)

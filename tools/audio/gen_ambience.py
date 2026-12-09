"""Атмосфера за порою року: audio/ambience/*.ogg (петлі по 40 с, CC0, синтез).

    python3 tools/audio/gen_ambience.py

Вітер — шум крізь смуговий фільтр із повільними поривами; дощ — шум і краплі; літо — вітерець і цвіркуни;
табір — далекий гомін і потріскування вогнища. Петля: кінець плавно переходить у початок.
"""
import subprocess
import tempfile
import wave
from pathlib import Path

import numpy as np

OUT = Path(__file__).resolve().parents[2] / "audio" / "ambience"
SR = 44100
D = 40.0
rng = np.random.default_rng(1657)


def fft_band(x, lo, hi):
    f = np.fft.rfft(x)
    fr = np.fft.rfftfreq(len(x), 1 / SR)
    f[(fr < lo) | (fr > hi)] = 0
    return np.fft.irfft(f, len(x))


def lfo(n, rate, depth, phase=0.0):
    t = np.arange(n) / SR
    return 1.0 - depth + depth * (0.5 + 0.5 * np.sin(2 * np.pi * rate * t + phase))


def gusts(n, k=5):
    """Повільні пориви: сума кількох синусоїд різних періодів."""
    t = np.arange(n) / SR
    g = np.zeros(n)
    for i in range(k):
        g += np.sin(2 * np.pi * rng.uniform(0.02, 0.12) * t + rng.uniform(0, 6.28)) / k
    return 0.55 + 0.45 * g


def wind(n, lo, hi, whistle=0.0):
    x = fft_band(rng.normal(0, 1, n), lo, hi) * gusts(n)
    if whistle:
        t = np.arange(n) / SR
        f = 700 + 250 * np.sin(2 * np.pi * 0.05 * t)
        x += whistle * np.sin(2 * np.pi * np.cumsum(f) / SR) * (gusts(n) ** 3) * 0.05
    return x


def rain(n):
    x = fft_band(rng.normal(0, 1, n), 1500, 9000) * 0.5
    for _ in range(int(D * 40)):
        i = rng.integers(0, n - 2000)
        d = rng.normal(0, 1, 600) * np.exp(-np.arange(600) / 60)
        x[i:i + 600] += fft_band(np.pad(d, (0, 0)), 2000, 8000) * rng.uniform(0.2, 1.0)
    return x + wind(n, 100, 500) * 0.4


def crickets(n):
    x = np.zeros(n)
    t = np.arange(int(0.05 * SR)) / SR
    for c in range(3):
        f = rng.uniform(4200, 5200)
        chirp = np.sin(2 * np.pi * f * t) * np.sin(np.pi * t / t[-1]) ** 2
        period = rng.uniform(0.7, 1.3)
        at = rng.uniform(0, 1)
        while at < D - 0.5:
            for k in range(3):
                i = int((at + k * 0.07) * SR)
                x[i:i + len(chirp)] += chirp * rng.uniform(0.04, 0.09)
            at += period * rng.uniform(0.9, 1.1)
    return x + wind(n, 120, 900) * 0.35


def camp(n):
    x = fft_band(rng.normal(0, 1, n), 200, 1200) * 0.25 * gusts(n)  # далекий гомін
    for _ in range(int(D * 6)):  # тріск вогнища
        i = rng.integers(0, n - 800)
        x[i:i + 300] += rng.normal(0, 1, 300) * np.exp(-np.arange(300) / 25) * rng.uniform(0.3, 1.2)
    return x + wind(n, 80, 400) * 0.3


def loop_save(name, x, gain_db):
    n = len(x)
    fade = int(3 * SR)
    head = x[:fade].copy()
    x = x[:n - fade].copy()
    w = np.linspace(0, 1, fade)
    x[-fade:] = x[-fade:] * (1 - w) + head * w
    x = x[fade:]
    x = x / (np.max(np.abs(x)) or 1) * 10 ** (gain_db / 20) * 0.9
    st = np.stack([x, np.roll(x, int(0.013 * SR))], axis=1)  # трохи ширини
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as td:
        wav = Path(td) / "a.wav"
        with wave.open(str(wav), "wb") as w2:
            w2.setnchannels(2)
            w2.setsampwidth(2)
            w2.setframerate(SR)
            w2.writeframes((st * 32767).astype("<i2").tobytes())
        subprocess.run(["oggenc", "-Q", "-q", "2", "-o", str(OUT / f"{name}.ogg"), str(wav)], check=True)
    print(name)


def main():
    n = int((D + 3) * SR)
    loop_save("winter", wind(n, 300, 2500, whistle=1.0), -6)
    loop_save("spring", rain(n), -6)
    loop_save("summer", crickets(n), -6)
    loop_save("autumn", wind(n, 120, 1200), -6)
    loop_save("camp", camp(n), -8)


if __name__ == "__main__":
    main()

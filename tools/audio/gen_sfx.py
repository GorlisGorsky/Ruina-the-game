"""Тимчасові звуки інтерфейсу «Руїни», синтезовані з нуля (наші власні, CC0).

    python3 tools/audio/gen_sfx.py

Пише audio/sfx/<id>_<n>.wav (16 біт, 44,1 кГц, моно). Справжні записи
(Freesound/Kenney/Sonniss) замінять їх пізніше: достатньо підмінити файли
або шляхи в data/audio.json.
"""
from pathlib import Path
import wave

import numpy as np

SR = 44100
OUT = Path(__file__).resolve().parents[2] / "audio" / "sfx"
rng = np.random.default_rng(1657)


def t(sec):
    return np.arange(int(SR * sec)) / SR


def env(n, attack=0.002, decay=0.08):
    x = np.arange(n) / SR
    a = np.clip(x / attack, 0, 1)
    return a * np.exp(-x / decay)


def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def bandpass(x, lo, hi):
    return lowpass(x, hi) - lowpass(x, lo)


def noise(sec):
    return rng.uniform(-1, 1, int(SR * sec))


def norm(x, peak_db=-3.0):
    p = np.max(np.abs(x)) or 1.0
    return x / p * (10 ** (peak_db / 20))


def fade_out(x, ms=8):
    n = int(SR * ms / 1000)
    x[-n:] *= np.linspace(1, 0, n)
    return x


def save(name, x, peak_db=-3.0):
    OUT.mkdir(parents=True, exist_ok=True)
    x = fade_out(norm(x.astype(np.float64), peak_db))
    data = (x * 32767).astype("<i2").tobytes()
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)


def wood_knock(f):
    d = 0.09
    x = np.sin(2 * np.pi * f * t(d)) * env(int(SR * d), 0.001, 0.018)
    x += 0.6 * np.sin(2 * np.pi * f * 2.3 * t(d)) * env(int(SR * d), 0.001, 0.008)
    x += 0.5 * bandpass(noise(d), 800, 4000) * env(int(SR * d), 0.0005, 0.006)
    return x


def paper(d, grain=0.35):
    n = noise(d)
    crack = (rng.uniform(0, 1, len(n)) > 1 - grain * 0.02).astype(float)
    crack = np.convolve(crack, np.exp(-np.arange(200) / 30), "same")
    body = bandpass(n, 1500, 7000) * (0.4 + crack)
    shape = np.sin(np.pi * np.linspace(0, 1, len(n))) ** 0.7
    return body * shape


def bell(f, d=1.6):
    x = np.zeros(int(SR * d))
    for ratio, amp, dec in [(1, 1.0, 0.9), (2.76, 0.5, 0.45), (5.4, 0.25, 0.25), (8.9, 0.12, 0.12), (0.5, 0.3, 1.2)]:
        x += amp * np.sin(2 * np.pi * f * ratio * t(d)) * env(len(x), 0.002, dec)
    return x


def ping(f, d=0.35, dec=0.09):
    x = np.zeros(int(SR * d))
    for ratio, amp in [(1, 1.0), (1.53, 0.6), (2.41, 0.4), (3.9, 0.2)]:
        x += amp * np.sin(2 * np.pi * f * ratio * t(d)) * env(len(x), 0.0005, dec / ratio ** 0.3)
    return x


def place(buf, x, at):
    i = int(SR * at)
    buf[i:i + len(x)] += x[: max(0, len(buf) - i)]
    return buf


def main():
    for i, f in enumerate([620, 700, 780]):
        save(f"ui_tap_{i + 1}", wood_knock(f), -9)
    for i in range(2):
        save(f"ui_tab_{i + 1}", paper(0.16, 0.6), -10)
    x = np.sin(2 * np.pi * 110 * t(0.18)) * env(int(SR * 0.18), 0.002, 0.05)
    x += 0.4 * lowpass(noise(0.18), 400) * env(int(SR * 0.18), 0.001, 0.03)
    save("ui_error_1", x, -8)
    for i in range(2):
        save(f"letter_open_{i + 1}", paper(0.45, 1.0), -6)
    for i in range(2):
        d = 0.3
        x = 1.2 * np.sin(2 * np.pi * (75 + 10 * i) * t(d)) * env(int(SR * d), 0.002, 0.06)
        x = x + np.pad(0.7 * wood_knock(300 + 40 * i), (0, int(SR * d) - len(wood_knock(300))))
        x += 0.25 * bandpass(noise(d), 2000, 8000) * env(int(SR * d), 0.0005, 0.01)
        save(f"seal_stamp_{i + 1}", x, -4)
    for i in range(2):
        buf = np.zeros(int(SR * 0.6))
        for k, at in enumerate([0.0, 0.07, 0.15, 0.21, 0.3][: 4 + i]):
            place(buf, ping(rng.uniform(2300, 3600), 0.3, 0.06), at)
        save(f"coins_{i + 1}", buf, -6)
    save("season_end_1", bell(660), -5)
    for i in range(2):
        x = ping(1900 + 300 * i, 0.4, 0.12) + 0.3 * bandpass(noise(0.4), 3000, 9000) * env(int(SR * 0.4), 0.0005, 0.01)
        save(f"reg_select_{i + 1}", x, -10)

    # Бій: литаври/барабан перед наказом і зіткнення лав.
    for i in range(2):
        buf = np.zeros(int(SR * 1.1))
        for k, at in enumerate([0.0, 0.18, 0.36, 0.45, 0.54, 0.72]):
            f = (70 if k % 3 == 0 else 95) + 6 * i
            d = 0.35
            hit = 1.1 * np.sin(2 * np.pi * f * t(d) * (1 - 0.25 * t(d))) * env(int(SR * d), 0.002, 0.12)
            hit += 0.35 * lowpass(noise(d), 900) * env(int(SR * d), 0.001, 0.03)
            place(buf, hit * (1.0 if k % 3 == 0 else 0.7), at)
        save(f"drums_{i + 1}", buf, -4)
    for i in range(2):
        d = 0.9
        buf = 0.8 * lowpass(noise(d), 1200) * env(int(SR * d), 0.01, 0.35)
        for at in rng.uniform(0.02, 0.5, 6):
            place(buf, 0.45 * ping(rng.uniform(1800, 3200), 0.3, 0.05), at)
        for at in rng.uniform(0.0, 0.4, 3):
            place(buf, 0.6 * lowpass(noise(0.12), 2500) * env(int(SR * 0.12), 0.0005, 0.02), at)
        save(f"clash_{i + 1}", buf, -4)


if __name__ == "__main__":
    main()

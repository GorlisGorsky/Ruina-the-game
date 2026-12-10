"""Музика «Руїни»: власні аранжування в дусі української й польської музики XVII ст.

    python3 tools/audio/compose.py            # усі треки → audio/music/*.ogg
    python3 tools/audio/compose.py peace war  # лише ці

Мелодії й гармонії написано тут же (CC0, як і решта звуку гри). Звучить через FluidSynth
зі звуковим шрифтом FluidR3_GM (MIT) — apt install fluidsynth fluid-soundfont-gm sox vorbis-tools.
Кожен трек — петля: хвіст ревербу після останнього такту домішується на початок, тож шву не чути.
Це тимчасова музика до живого запису (бандура, хор), див. план візуалу й звуку.
"""
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

import mido
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "audio" / "music"
SF2 = "/usr/share/sounds/sf2/FluidR3_GM.sf2"
SR = 44100
TPB = 480

# GM-програми (з нуля): бандура ≈ арфа, кобза ≈ нейлонова гітара, сопілка ≈ блокфлейта.
HARP, KOBZA, CELLO, STRINGS, CHOIR, OOHS, RECORDER, FLUTE, HORN, TRUMPET, TIMPANI, BASSOON, OBOE, DUDA = \
    46, 24, 42, 48, 52, 53, 74, 73, 60, 56, 47, 70, 68, 109

NOTE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
CHORD = {"m": [0, 3, 7], "": [0, 4, 7], "7": [0, 4, 7, 10], "m7": [0, 3, 7, 10], "5": [0, 7, 12], "sus": [0, 5, 7]}


def pitch(name):
    """«D5», «F#4», «Bb3» → MIDI."""
    n = NOTE[name[0]]
    i = 1
    while i < len(name) and name[i] in "#b":
        n += 1 if name[i] == "#" else -1
        i += 1
    return 12 * (int(name[i:]) + 1) + n


def chord(sym, octave=3):
    """«Dm», «A7», «Bb», «G#dim»… → корінь і ноти."""
    root = sym[0]
    i = 1
    while i < len(sym) and sym[i] in "#b":
        root += sym[i]
        i += 1
    q = sym[i:]
    r = pitch(root + str(octave))
    return r, [r + x for x in CHORD.get(q, CHORD[""])]


class Song:
    def __init__(self, bpm, beats=4):
        self.bpm = bpm
        self.beats = beats
        self.parts = {}  # канал → (програма, [(старт, тривалість, нота, гучність)])

    def part(self, ch, program):
        self.parts.setdefault(ch, (program, []))
        return self.parts[ch][1]

    def line(self, ch, program, text, start=0.0, vel=80, octave_shift=0, legato=0.95):
        """Мелодія рядком: «D5:1 F5:.5 r:.5 A5:2» (нота:доля, r — пауза)."""
        ev = self.part(ch, program)
        t = start
        for tok in text.split():
            name, dur = tok.split(":")
            d = float(dur)
            if name != "r":
                v = vel
                if name.endswith("!"):
                    name, v = name[:-1], min(127, vel + 18)
                ev.append((t, d * legato, pitch(name) + 12 * octave_shift, v))
            t += d
        return t

    def pad(self, ch, program, chords, octave=4, vel=60, beats=None):
        ev = self.part(ch, program)
        b = beats or self.beats
        for k, sym in enumerate(chords):
            if sym == "-":
                continue
            _, notes = chord(sym, octave)
            for n in notes:
                ev.append((k * b, b, n, vel))

    def bass(self, ch, program, chords, octave=2, vel=80, pattern=None):
        ev = self.part(ch, program)
        b = self.beats
        pattern = pattern or [(0, b, 0)]
        for k, sym in enumerate(chords):
            if sym == "-":
                continue
            r, notes = chord(sym, octave)
            for at, d, deg in pattern:
                n = r + (7 if deg == 5 else 12 if deg == 8 else 0)
                ev.append((k * b + at, d, n, vel))

    def arp(self, ch, program, chords, octave=4, vel=60, step=0.5, shape=(0, 1, 2, 1)):
        ev = self.part(ch, program)
        b = self.beats
        for k, sym in enumerate(chords):
            if sym == "-":
                continue
            _, notes = chord(sym, octave)
            notes = notes + [notes[0] + 12]
            t = 0.0
            i = 0
            while t < b - 1e-6:
                n = notes[shape[i % len(shape)] % len(notes)]
                ev.append((k * b + t, step * 1.8, n, vel - 6 + (8 if i % len(shape) == 0 else 0)))
                t += step
                i += 1

    def drums(self, pattern, bars, vel=90):
        """pattern: [(доля, нота GM-ударних, гучність)] на такт; канал 9."""
        ev = self.part(9, 0)
        for k in range(bars):
            for at, n, v in pattern:
                ev.append((k * self.beats + at, 0.3, n, int(v * vel / 100)))

    def midi(self, path):
        mf = mido.MidiFile(ticks_per_beat=TPB)
        meta = mido.MidiTrack()
        meta.append(mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(self.bpm)))
        mf.tracks.append(meta)
        for ch, (prog, ev) in sorted(self.parts.items()):
            tr = mido.MidiTrack()
            if ch != 9:
                tr.append(mido.Message("program_change", channel=ch, program=prog, time=0))
            tr.append(mido.Message("control_change", channel=ch, control=91, value=50, time=0))
            msgs = []
            for st, d, n, v in ev:
                msgs.append((int(st * TPB), 1, n, v))
                msgs.append((int((st + d) * TPB), 0, n, 0))
            msgs.sort(key=lambda m: (m[0], m[1]))
            last = 0
            for tick, on, n, v in msgs:
                tr.append(mido.Message("note_on" if on else "note_off", channel=ch, note=max(0, min(127, n)), velocity=v, time=tick - last))
                last = tick
            mf.tracks.append(tr)
        mf.save(path)

    def length_sec(self, bars):
        return bars * self.beats * 60.0 / self.bpm


def render(song, bars, name, gain_db=-1.0):
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as td:
        mid = Path(td) / "a.mid"
        raw = Path(td) / "a.wav"
        rev = Path(td) / "b.wav"
        song.midi(mid)
        subprocess.run(["fluidsynth", "-ni", "-g", "0.6", "-r", str(SR), "-F", str(raw), SF2, str(mid)], check=True, capture_output=True)
        subprocess.run(["sox", str(raw), "-c", "2", str(rev), "reverb", "35", "50", "80", "100", "20", "pad", "0", "4"], check=True, capture_output=True)
        with wave.open(str(rev)) as w:
            ch = w.getnchannels()
            x = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(np.float64).reshape(-1, ch)
        n = int(round(song.length_sec(bars) * SR))
        loop = x[:n].copy()
        tail = x[n:]
        m = min(len(tail), n)
        loop[:m] += tail[:m]  # хвіст ревербу — на початок петлі
        peak = np.max(np.abs(loop)) or 1.0
        loop = loop / peak * (10 ** (gain_db / 20.0)) * 32767 * 0.89
        wav = Path(td) / "c.wav"
        with wave.open(str(wav), "wb") as w:
            w.setnchannels(2)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(loop.astype("<i2").tobytes())
        subprocess.run(["oggenc", "-Q", "-q", "4", "-o", str(OUT / f"{name}.ogg"), str(wav)], check=True)
    print(name, round(song.length_sec(bars), 1), "s")


# ---------------------------------------------------------------- треки

def theme():
    """Головна тема (меню): повільна дума — хор, бандура, віолончель; сопілка веде мелодію."""
    s = Song(70)
    prog = ["Dm", "Dm", "C", "F", "Bb", "Gm", "A", "A",
            "Dm", "Dm", "C", "F", "Gm", "A", "Dm", "Dm",
            "Gm", "A", "Dm", "Dm"]
    s.pad(0, CHOIR, prog, 4, 48)
    s.bass(1, CELLO, prog, 2, 70, [(0, 4, 0)])
    s.arp(2, HARP, prog, 4, 62, 0.5, (0, 1, 2, 3, 2, 1))
    mel = ("r:4 r:4 r:4 r:4 "
           "D5:1.5 E5:.5 F5:1 G#5:1 A5:3 G#5:.5 F5:.5 E5:1 F5:1 G5:1 E5:1 D5:4 "
           "F5:1.5 G5:.5 A5:1 Bb5:1 A5:2 G5:2 F5:1 E5:1 D5:1 C#5:1 E5:4 "
           "A5:1.5 G5:.5 F5:1 E5:1 F5:2 D5:2 C5:1.5 D5:.5 E5:1 F5:1 A4:4 "
           "Bb4:1 D5:1 G5:2 E5:1 C#5:1 E5:2 D5:4 r:4")
    s.line(3, RECORDER, mel, 0, 78)
    render(s, len(prog), "theme")


def peace():
    """Мир: бандура й кобза в танцювальному розмірі, сопілка, легкі струнні. Соль дорійський."""
    s = Song(104, 3)
    prog = ["Gm", "Gm", "F", "F", "Gm", "C", "Dm", "Dm",
            "Bb", "F", "Gm", "D", "Gm", "C", "F", "Gm",
            "Gm", "Gm", "F", "F", "Eb", "F", "D", "D"]
    s.bass(1, CELLO, prog, 2, 62, [(0, 1, 0), (1, 1, 5), (2, 1, 5)])
    s.arp(2, HARP, prog, 4, 58, 0.5, (0, 2, 1, 2, 3, 2))
    s.pad(4, STRINGS, prog, 4, 32)
    mel = ("G5:1 A5:1 Bb5:1 A5:2 G5:1 F5:1.5 G5:.5 A5:1 F5:3 "
           "G5:1 Bb5:1 D6:1 C6:2 Bb5:1 A5:1 G5:1 F5:1 A5:3 "
           "Bb5:1.5 C6:.5 D6:1 C6:1 A5:2 G5:1 Bb5:1 A5:1 F#5:2 G5:1 "
           "A5:1 C6:1 Bb5:1 A5:1 G5:1 F5:1 G5:3 r:3 "
           "D5:1 G5:1 A5:1 Bb5:2 A5:1 C6:1 Bb5:1 A5:1 F5:3 "
           "G5:1 Bb5:1 G5:1 F5:1.5 Eb5:.5 D5:1 F#5:1 G5:1 A5:1 D5:3")
    s.line(3, RECORDER, mel, 0, 74)
    # Кобза підбиває другу й третю долі.
    ev = s.part(5, KOBZA)
    for k, sym in enumerate(prog):
        _, notes = chord(sym, 3)
        for at in (1, 2):
            for i, n in enumerate(notes):
                ev.append((k * 3 + at + i * 0.02, 0.4, n + 12, 46))
    render(s, len(prog), "peace")


def war():
    """Війна: литаври й барабани, віолончелі восьмими, валторни трублять сигнал. Ре мінор."""
    s = Song(108)
    prog = ["Dm", "Dm", "Bb", "A", "Dm", "Dm", "Gm", "A",
            "Dm", "C", "Bb", "A", "Gm", "Bb", "A", "A"]
    s.bass(1, CELLO, prog, 2, 92, [(i * 0.5, 0.45, 0 if i % 4 != 3 else 5) for i in range(8)])
    s.pad(4, STRINGS, prog, 3, 54)
    s.drums([(0, 36, 100), (1, 38, 55), (1.5, 38, 45), (2, 36, 85), (2.5, 36, 60), (3, 38, 70), (3.5, 38, 50)], len(prog), 92)
    ev = s.part(6, TIMPANI)
    for k, sym in enumerate(prog):
        r, _ = chord(sym, 2)
        ev.append((k * 4, 1, r, 95))
        ev.append((k * 4 + 2, 1, r + 7 if r + 7 < 50 else r - 5, 75))
    call = ("r:4 r:4 r:4 r:4 "
            "D4:.5 D4:.5 A4:1 A4:1 D5:1 C5:1.5 Bb4:.5 A4:2 "
            "G4:.5 A4:.5 Bb4:1 A4:1 G4:1 A4:4 "
            "D5:.5 D5:.5 F5:1 E5:1 D5:1 C5:1 Bb4:1 A4:2 "
            "Bb4:1 A4:1 G4:1 F4:1 E4:2 A4:2 A4:4")
    s.line(3, HORN, call, 0, 92)
    render(s, len(prog), "war")


def crisis():
    """Криза: хор тягне бурдон, рідкі ноти бандури, віолончель — повільна скарга. Ля мінор."""
    s = Song(58)
    prog = ["Am", "Am", "Dm", "Am", "F", "E", "Am", "E"]
    s.pad(0, OOHS, prog, 4, 44)
    s.bass(1, CELLO, prog, 2, 66, [(0, 4, 0)])
    ev = s.part(2, HARP)
    rng = np.random.default_rng(7)
    for k, sym in enumerate(prog):
        _, notes = chord(sym, 5)
        for at in (0.5, 2.0, 3.0):
            if rng.random() < 0.8:
                ev.append((k * 4 + at, 2, int(rng.choice(notes)), 52))
    lament = ("r:4 E4:2 D4:1 C4:1 B3:3 r:1 A3:2 B3:1 C4:1 D4:2 E4:2 F4:3 E4:1 D#4:2 E4:2 r:4 r:4")
    s.line(3, CELLO, lament, 0, 70, 1)
    render(s, len(prog), "crisis", -2.0)


def battle():
    """Бій: швидкі барабани, струнні шістнадцятими, сурми. Мі мінор."""
    s = Song(132)
    prog = ["Em", "Em", "C", "B", "Em", "D", "C", "B"] * 2
    s.drums([(0, 36, 100), (0.5, 38, 50), (1, 38, 80), (1.5, 38, 50), (2, 36, 95), (2.5, 36, 70), (3, 38, 85), (3.25, 38, 50), (3.5, 38, 70), (3.75, 38, 60)], len(prog), 95)
    ev = s.part(1, STRINGS)
    for k, sym in enumerate(prog):
        r, notes = chord(sym, 3)
        for i in range(16):
            ev.append((k * 4 + i * 0.25, 0.22, notes[(i // 2) % 2] if i % 2 == 0 else r + 12, 78 + (12 if i % 4 == 0 else 0)))
    s.bass(2, CELLO, prog, 2, 90, [(0, 1, 0), (1, 1, 0), (2, 1, 5), (3, 1, 0)])
    ev = s.part(6, TIMPANI)
    for k, sym in enumerate(prog):
        r, _ = chord(sym, 2)
        ev.append((k * 4, 0.5, r, 100))
        ev.append((k * 4 + 3.5, 0.5, r, 80))
    sig = ("E5:.5 E5:.5 B5:1 B5:1 E6:1 D6:1 B5:1 A5:1 G5:1 F#5:2 B4:2 "
           "E5:.5 G5:.5 B5:1 C6:1 B5:1 A5:1 G5:1 F#5:1 E5:1 F#5:4 "
           "G5:1 A5:1 B5:2 C6:1 B5:1 A5:2 G5:1 F#5:1 E5:1 D5:1 E5:4 "
           "C6:1 B5:1 A5:1 G5:1 F#5:2 D#5:2 E5:4 r:4")
    s.line(3, TRUMPET, sig, 0, 96)
    render(s, len(prog), "battle")


def intro():
    """Вступ: партесний спів — чотириголосний хорал. Ре мінор."""
    s = Song(64)
    # Сопрано, альт, тенор, бас — по акорду на долю-дві, як у партесних концертах.
    sop = "A4:2 A4:1 Bb4:1 A4:2 G4:2 F4:2 G4:1 A4:1 E4:4 F4:2 G4:2 A4:2 Bb4:1 A4:1 G4:2 F4:2 E4:2 r:2 A4:2 C5:2 Bb4:2 A4:2 G4:2 A4:1 G4:1 F4:2 E4:2 D4:4 r:4"
    alt = "F4:2 F4:1 F4:1 F4:2 D4:2 D4:2 E4:1 F4:1 C#4:4 D4:2 E4:2 F4:2 F4:1 F4:1 E4:2 D4:2 C#4:2 r:2 F4:2 A4:2 G4:2 F4:2 E4:2 E4:1 E4:1 D4:2 C#4:2 A3:4 r:4"
    ten = "D4:2 C4:1 D4:1 C4:2 Bb3:2 A3:2 Bb3:1 C4:1 A3:4 A3:2 C4:2 C4:2 D4:1 C4:1 C4:2 A3:2 A3:2 r:2 C4:2 F4:2 D4:2 C4:2 C4:2 C4:1 Bb3:1 A3:2 A3:2 F3:4 r:4"
    bas = "D3:2 F3:1 Bb2:1 F3:2 G3:2 D3:2 C3:1 F3:1 A2:4 D3:2 C3:2 F3:2 Bb2:1 F3:1 C3:2 D3:2 A2:2 r:2 F3:2 F3:2 G3:2 F3:2 C3:2 A2:1 C3:1 D3:2 A2:2 D3:4 r:4"
    s.line(0, CHOIR, sop, 0, 76, 0, 0.98)
    s.line(1, CHOIR, alt, 0, 64, 0, 0.98)
    s.line(2, CHOIR, ten, 0, 64, 0, 0.98)
    s.line(4, CHOIR, bas, 0, 72, 0, 0.98)
    s.line(5, CELLO, bas, 0, 50, 0, 0.98)
    render(s, 16, "intro")


TRACKS = {"theme": theme, "peace": peace, "war": war, "crisis": crisis, "battle": battle, "intro": intro}

if __name__ == "__main__":
    for name in sys.argv[1:] or TRACKS:
        TRACKS[name]()

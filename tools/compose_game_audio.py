"""Render original, deterministic looping music and water ambience (no external samples)."""
from pathlib import Path
import wave
import numpy as np

ROOT = Path(__file__).resolve().parents[1] / 'godot_fishing_aquarium/assets/audio/composed'
RATE = 32000


def write(name, samples):
    peak = float(np.max(np.abs(samples)))
    samples = samples * (0.78 / max(peak, 0.001))
    ROOT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(ROOT / name), 'wb') as out:
        out.setnchannels(2)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes((samples * 32767).astype('<i2').tobytes())
    print(f'{name}: {len(samples)/RATE:.1f}s stereo PCM')


def add_note(track, midi, at, duration, gain, pan=0.0, pad=False):
    t = np.arange(int(duration * RATE)) / RATE
    freq = 440 * 2 ** ((midi - 69) / 12)
    if pad:
        env = np.sin(np.pi * np.minimum(t / duration, 1)) ** 2
        tone = (np.sin(2*np.pi*freq*t) + .22*np.sin(2*np.pi*(freq*2+.35)*t)) * env
    else:
        env = (1-np.exp(-t*90))*np.exp(-t*3.8)
        tone = (np.sin(2*np.pi*freq*t) + .22*np.sin(2*np.pi*freq*3*t)*np.exp(-t*9)) * env
    stereo = tone[:, None] * gain * np.array([np.sqrt((1-pan)/2), np.sqrt((1+pan)/2)])
    for delay, attenuation in [(0, 1), (.19, .19), (.37, .11)]:
        idx = (np.arange(len(t)) + int((at+delay)*RATE)) % len(track)
        track[idx] += stereo * attenuation


def music(name, bpm, fight=False):
    beat = 60/bpm
    out = np.zeros((round(beat*32*RATE), 2))
    chords = [(50,57,60,64), (46,53,57,60), (53,60,64,67), (48,55,59,62)]
    for bar in range(8):
        chord = chords[bar%4]
        at = bar*4*beat
        for note in chord:
            add_note(out, note, at, beat*5, .075, pad=True)
        for step in range(8):
            note = chord[[0,2,1,3,2,1,3,1][step]] + 12
            add_note(out, note, at+step*beat/2, 1.3, .09 if fight else .045, np.sin(step*1.7)*.45)
        if fight:
            for step in range(4):
                t = np.arange(int(.18*RATE))/RATE
                kick = np.sin(2*np.pi*(52*t + 2*(1-np.exp(-t*24))))*np.exp(-t*25)*.16
                idx = np.arange(len(t))+int((at+step*beat)*RATE)
                out[idx%len(out)] += kick[:, None]
        else:
            add_note(out, chord[2]+24, at+1.5*beat, 2.5, .055, -.25)
    write(name, out)


def water():
    rng = np.random.default_rng(20261003)
    n = RATE*12
    channels = []
    t = np.arange(n)/RATE
    for side in range(2):
        noise = rng.normal(size=n)
        frequencies = np.fft.rfftfreq(n, 1/RATE)
        spectrum = np.fft.rfft(noise)
        spectrum *= (frequencies/(frequencies+180)) / (1+(frequencies/1200)**2)
        flow = np.fft.irfft(spectrum, n)
        flow *= .3+.12*np.sin(2*np.pi*t/4+side)+.04*np.sin(2*np.pi*t/1.5)
        channels.append(flow)
    write('shore_water.wav', np.stack(channels, axis=1))


if __name__ == '__main__':
    music('harbor_dawn.wav', 80)
    music('fight_pulse.wav', 120, True)
    water()

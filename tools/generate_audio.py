#!/usr/bin/env /usr/bin/python3
"""
Synthesizes high-realism tactical FPS audio assets (44.1 kHz WAV) for MW4: BREACH // BODYCAM.
Covers gunshots with supersonic crack + indoor CQB reverb tails, pistol snaps, brass clinks,
reloading foley, surface impacts, footsteps, flashbang + tinnitus, radio squelch, rain bed,
breathing, heartbeat, and tactical hit confirmation.
"""
import os
import wave
import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
OUT = "/home/antigravity/darshi-hub/mw4/godot_project/assets/audio"
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(42)


def save_wav(name: str, samples: np.ndarray, sr: int = SR, peak: float = 0.92):
    arr = np.asarray(samples, dtype=np.float64)
    mx = np.max(np.abs(arr)) + 1e-9
    arr = arr / mx * peak
    pcm = np.clip(arr * 32767.0, -32767, 32767).astype(np.int16)
    path = os.path.join(OUT, name)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())
    return path


def bandpass(x, low, high, order=3):
    sos = butter(order, [max(low, 20) / (SR / 2), min(high, SR / 2 - 200) / (SR / 2)], btype="band", output="sos")
    return sosfilt(sos, x)


def lowpass(x, cutoff, order=3):
    sos = butter(order, min(cutoff, SR / 2 - 200) / (SR / 2), btype="low", output="sos")
    return sosfilt(sos, x)


def highpass(x, cutoff, order=3):
    sos = butter(order, max(cutoff, 20) / (SR / 2), btype="high", output="sos")
    return sosfilt(sos, x)


def reverb_tail(sig, decay_s=0.45, density=0.35, pre_delay_s=0.018):
    """Simple stereo-like dense concrete CQB impulse response convolution (FFT)."""
    n_ir = int(SR * (decay_s + pre_delay_s + 0.1))
    ir = np.zeros(n_ir)
    t = np.arange(n_ir) / SR
    pd = int(pre_delay_s * SR)
    noise = rng.standard_normal(n_ir - pd)
    env = np.exp(-t[: n_ir - pd] * (4.8 / decay_s))
    ir[pd:] = noise * env * density
    # Early concrete reflections
    for delay_ms, gain in [(11, 0.42), (19, 0.30), (31, 0.24), (47, 0.18), (68, 0.14), (96, 0.10)]:
        idx = int(delay_ms * 0.001 * SR)
        if idx < n_ir:
            ir[idx] += gain * (0.85 + 0.3 * rng.random())
    ir = lowpass(ir, 4200, order=2)
    ir[0] += 1.0
    n_fft = 1 << int(np.ceil(np.log2(len(sig) + len(ir))))
    out = np.fft.irfft(np.fft.rfft(sig, n_fft) * np.fft.rfft(ir, n_fft))[: len(sig) + int(decay_s * SR * 0.8)]
    return out


def make_m4_shot(variant=0):
    dur = 0.65
    n = int(SR * dur)
    t = np.arange(n) / SR
    pitch = 1.0 + (variant - 1) * 0.045

    # Supersonic muzzle crack (ultra-fast broadband transient)
    crack = rng.standard_normal(n) * np.exp(-t * 280.0)
    crack = highpass(crack, 900 * pitch) * 1.4

    # High-pressure propellant blast
    blast = rng.standard_normal(n) * np.exp(-t * 36.0)
    blast = bandpass(blast, 280 * pitch, 3400 * pitch) * 1.15

    # Sub chest punch (dropping sine transient)
    freq_sweep = 155 * pitch * np.exp(-t * 42.0) + 46 * pitch
    phase = 2 * np.pi * np.cumsum(freq_sweep) / SR
    punch = np.sin(phase) * np.exp(-t * 26.0) * 1.2

    # Mechanical bolt clack (~28 ms after ignition)
    bolt = np.zeros(n)
    b0 = int(0.028 * SR)
    bt = np.arange(n - b0) / SR
    bolt[b0:] = (bandpass(rng.standard_normal(n - b0), 1900, 6200) * np.exp(-bt * 110.0) * 0.35
                 + np.sin(2 * np.pi * 1150 * bt) * np.exp(-bt * 95.0) * 0.14)

    # Hard saturation for authentic bodycam mic clipping feel!
    raw = crack + blast + punch + bolt
    clipped = np.tanh(raw * 2.2) * 0.85
    # Add concrete CQB acoustic tail
    verbed = reverb_tail(clipped, decay_s=0.46, density=0.16, pre_delay_s=0.016)
    save_wav(f"m4_shot_{variant}.wav", verbed, peak=0.95)


def make_m4_suppressed(variant=0):
    dur = 0.36
    n = int(SR * dur)
    t = np.arange(n) / SR
    pitch = 1.0 + (variant - 1) * 0.04
    puff = bandpass(rng.standard_normal(n), 320 * pitch, 2800 * pitch) * np.exp(-t * 58.0) * 0.85
    thump = np.sin(2 * np.pi * (120 * np.exp(-t * 55) + 52) * t) * np.exp(-t * 38.0) * 0.65
    bolt = np.zeros(n)
    b0 = int(0.016 * SR)
    bt = np.arange(n - b0) / SR
    bolt[b0:] = bandpass(rng.standard_normal(n - b0), 2200, 7500) * np.exp(-bt * 140.0) * 0.52
    raw = np.tanh((puff + thump + bolt) * 1.5)
    save_wav(f"m4_supp_{variant}.wav", reverb_tail(raw, decay_s=0.28, density=0.12), peak=0.88)


def make_pistol_shot(variant=0):
    dur = 0.52
    n = int(SR * dur)
    t = np.arange(n) / SR
    pitch = 1.0 + (variant - 1) * 0.05
    crack = highpass(rng.standard_normal(n), 1100 * pitch) * np.exp(-t * 230.0) * 1.35
    pop = bandpass(rng.standard_normal(n), 420 * pitch, 4200 * pitch) * np.exp(-t * 48.0) * 1.0
    punch = np.sin(2 * np.pi * (190 * np.exp(-t * 50) + 58) * t) * np.exp(-t * 32.0) * 0.9
    raw = np.tanh((crack + pop + punch) * 2.1)
    save_wav(f"pistol_shot_{variant}.wav", reverb_tail(raw, decay_s=0.38, density=0.15), peak=0.92)


def make_enemy_shot(variant=0):
    dur = 0.58
    n = int(SR * dur)
    t = np.arange(n) / SR
    pitch = 0.88 + variant * 0.06
    crack = highpass(rng.standard_normal(n), 750 * pitch) * np.exp(-t * 190.0) * 1.15
    boom = bandpass(rng.standard_normal(n), 200 * pitch, 2400 * pitch) * np.exp(-t * 28.0) * 1.25
    thump = np.sin(2 * np.pi * (130 * np.exp(-t * 40) + 42) * t) * np.exp(-t * 24.0) * 1.1
    raw = np.tanh((crack + boom + thump) * 2.3)
    save_wav(f"enemy_shot_{variant}.wav", reverb_tail(raw, decay_s=0.52, density=0.22), peak=0.94)


def make_bullet_whiz():
    dur = 0.24
    n = int(SR * dur)
    t = np.arange(n) / SR
    # Supersonic ballistic snap + brief Doppler hiss
    snap = highpass(rng.standard_normal(n), 2200) * np.exp(-((t - 0.035) ** 2) / (2 * 0.004 ** 2)) * 1.3
    sweep = bandpass(rng.standard_normal(n), 600, 3800) * np.exp(-((t - 0.06) ** 2) / (2 * 0.025 ** 2)) * 0.5
    save_wav("bullet_whiz.wav", snap + sweep, peak=0.86)


def make_brass_clink(variant=0):
    dur = 0.26
    n = int(SR * dur)
    t = np.arange(n) / SR
    base = 4200 + variant * 480 + rng.uniform(-120, 120)
    sig = np.zeros(n)
    for bounce_t, amp in [(0.0, 1.0), (0.065 + variant * 0.012, 0.52), (0.12 + variant * 0.015, 0.28), (0.165, 0.14)]:
        idx = int(bounce_t * SR)
        if idx >= n:
            continue
        bt = np.arange(n - idx) / SR
        ping = (np.sin(2 * np.pi * base * bt)
                + 0.65 * np.sin(2 * np.pi * (base * 1.43) * bt)
                + 0.35 * np.sin(2 * np.pi * (base * 2.12) * bt))
        sig[idx:] += ping * np.exp(-bt * 65.0) * amp
    save_wav(f"brass_clink_{variant}.wav", sig, peak=0.55)


def make_reload_events():
    # Mag out
    n = int(SR * 0.28)
    t = np.arange(n) / SR
    click = bandpass(rng.standard_normal(n), 1500, 5800) * np.exp(-t * 140) * 0.9
    slide = np.zeros(n)
    s0 = int(0.06 * SR)
    st = np.arange(n - s0) / SR
    slide[s0:] = bandpass(rng.standard_normal(n - s0), 450, 2200) * np.exp(-st * 18) * 0.55
    save_wav("reload_magout.wav", click + slide, peak=0.72)

    # Mag in slap
    n = int(SR * 0.28)
    t = np.arange(n) / SR
    scrape = bandpass(rng.standard_normal(n), 700, 3200) * np.exp(-((t - 0.04) ** 2) / (2 * 0.018 ** 2)) * 0.55
    slap = np.zeros(n)
    s0 = int(0.095 * SR)
    st = np.arange(n - s0) / SR
    slap[s0:] = (lowpass(rng.standard_normal(n - s0), 1400) * np.exp(-st * 62) * 1.1
                 + np.sin(2 * np.pi * 240 * st) * np.exp(-st * 55) * 0.5
                 + bandpass(rng.standard_normal(n - s0), 2200, 6800) * np.exp(-st * 160) * 0.6)
    save_wav("reload_magin.wav", scrape + slap, peak=0.80)

    # Bolt rack
    n = int(SR * 0.34)
    t = np.arange(n) / SR
    pull = bandpass(rng.standard_normal(n), 1800, 6500) * np.exp(-((t - 0.04) ** 2) / (2 * 0.016 ** 2)) * 0.65
    release = np.zeros(n)
    r0 = int(0.145 * SR)
    rt = np.arange(n - r0) / SR
    release[r0:] = (bandpass(rng.standard_normal(n - r0), 1600, 7200) * np.exp(-rt * 110) * 1.1
                    + np.sin(2 * np.pi * 920 * rt) * np.exp(-rt * 80) * 0.35
                    + np.sin(2 * np.pi * 310 * rt) * np.exp(-rt * 60) * 0.35)
    save_wav("reload_bolt.wav", pull + release, peak=0.82)

    # Dry fire click
    n = int(SR * 0.09)
    t = np.arange(n) / SR
    dry = bandpass(rng.standard_normal(n), 2400, 8200) * np.exp(-t * 240) + np.sin(2 * np.pi * 1950 * t) * np.exp(-t * 220) * 0.4
    save_wav("dry_fire.wav", dry, peak=0.65)


def make_impacts():
    # Concrete impact
    n = int(SR * 0.24)
    t = np.arange(n) / SR
    chip = bandpass(rng.standard_normal(n), 500, 4600) * np.exp(-t * 68) * 1.0
    thud = np.sin(2 * np.pi * 110 * t) * np.exp(-t * 48) * 0.55
    debris = np.zeros(n)
    for dt in [0.04, 0.08, 0.13]:
        i = int(dt * SR)
        bt = np.arange(n - i) / SR
        debris[i:] += bandpass(rng.standard_normal(n - i), 1800, 6200) * np.exp(-bt * 120) * 0.2
    save_wav("impact_concrete.wav", chip + thud + debris, peak=0.78)

    # Metal ricochet
    n = int(SR * 0.42)
    t = np.arange(n) / SR
    f = 3200 * np.exp(-t * 3.8) + 1200
    phase = 2 * np.pi * np.cumsum(f) / SR
    zing = np.sin(phase) * np.exp(-t * 14) * 0.55
    clang = (np.sin(2 * np.pi * 1420 * t) + 0.5 * np.sin(2 * np.pi * 2380 * t)) * np.exp(-t * 28) * 0.4
    crack = highpass(rng.standard_normal(n), 1800) * np.exp(-t * 180) * 0.8
    save_wav("impact_metal.wav", zing + clang + crack, peak=0.78)

    # Flesh / armor thwack
    n = int(SR * 0.16)
    t = np.arange(n) / SR
    thwack = lowpass(rng.standard_normal(n), 900) * np.exp(-t * 72) * 1.2 + np.sin(2 * np.pi * 95 * t) * np.exp(-t * 50) * 0.8
    save_wav("impact_flesh.wav", thwack, peak=0.80)


def make_footsteps():
    for v in range(4):
        dur = 0.22
        n = int(SR * dur)
        t = np.arange(n) / SR
        p = 0.9 + v * 0.06
        heel = lowpass(rng.standard_normal(n), 420 * p) * np.exp(-t * 48) * 0.95
        grit = bandpass(rng.standard_normal(n), 1200 * p, 5200 * p) * np.exp(-((t - 0.025) ** 2) / (2 * 0.022 ** 2)) * 0.45
        splash = highpass(rng.standard_normal(n), 2800) * np.exp(-((t - 0.032) ** 2) / (2 * 0.032 ** 2)) * (0.28 if v % 2 == 0 else 0.10)
        save_wav(f"step_wet_{v}.wav", heel + grit + splash, peak=0.68)


def make_flashbang():
    dur = 3.2
    n = int(SR * dur)
    t = np.arange(n) / SR
    boom = lowpass(rng.standard_normal(n), 850) * np.exp(-t * 6.5) * 1.5
    crack = highpass(rng.standard_normal(n), 1200) * np.exp(-t * 55) * 1.8
    sub = np.sin(2 * np.pi * (82 * np.exp(-t * 8) + 28) * t) * np.exp(-t * 4.5) * 1.4
    raw = np.tanh((boom + crack + sub) * 2.4)
    verbed = reverb_tail(raw, decay_s=1.1, density=0.35)
    save_wav("flashbang_blast.wav", verbed, peak=0.96)

    # Tinnitus ring
    dur2 = 3.8
    n2 = int(SR * dur2)
    t2 = np.arange(n2) / SR
    env = np.minimum(t2 / 0.08, 1.0) * np.exp(-t2 * 0.65)
    ring = (np.sin(2 * np.pi * 6850 * t2) * 0.7 + np.sin(2 * np.pi * 7420 * t2) * 0.25) * env
    save_wav("tinnitus.wav", ring, peak=0.45)

    # Pin pull / throw bounce
    n3 = int(SR * 0.18)
    t3 = np.arange(n3) / SR
    clink = (np.sin(2 * np.pi * 3100 * t3) + 0.5 * np.sin(2 * np.pi * 4680 * t3)) * np.exp(-t3 * 55)
    save_wav("grenade_bounce.wav", clink, peak=0.58)


def make_ambience_and_vitals():
    # Seamless 8s overcast rain + distant urban wind drone
    dur = 8.0
    n = int(SR * dur)
    rain = rng.standard_normal(n)
    rain_hi = bandpass(rain, 1400, 7600, order=2) * 0.42
    rain_lo = lowpass(rng.standard_normal(n), 280, order=2) * 0.35
    # Slow wind swell (periodic for seamless loop!)
    t = np.arange(n) / SR
    mod = 0.75 + 0.25 * np.sin(2 * np.pi * t / dur)
    # Crossfade edges for seamless looping
    bed = rain_hi * (0.85 + 0.15 * np.sin(2 * np.pi * 2 * t / dur)) + rain_lo * mod
    fade = int(0.4 * SR)
    w = np.linspace(0, 1, fade)
    bed[:fade] = bed[:fade] * w + bed[-fade:] * (1 - w)
    bed = bed[:-fade]
    save_wav("ambience_rain.wav", bed, peak=0.38)

    # Tactical radio squelch chirp (kill/objective confirmation)
    n_r = int(SR * 0.16)
    t_r = np.arange(n_r) / SR
    squelch = bandpass(rng.standard_normal(n_r), 900, 3200) * np.exp(-((t_r - 0.08) ** 2) / (2 * 0.045 ** 2)) * 0.55
    chirp = np.sin(2 * np.pi * 1650 * t_r) * ((t_r > 0.015) & (t_r < 0.065)) * 0.4
    save_wav("radio_chirp.wav", squelch + chirp, peak=0.55)

    # Heartbeat thump (low double pulse)
    n_h = int(SR * 0.9)
    t_h = np.arange(n_h) / SR
    lub = np.sin(2 * np.pi * 54 * t_h) * np.exp(-((t_h - 0.10) ** 2) / (2 * 0.032 ** 2)) * 1.0
    dub = np.sin(2 * np.pi * 46 * t_h) * np.exp(-((t_h - 0.30) ** 2) / (2 * 0.030 ** 2)) * 0.72
    save_wav("heartbeat.wav", lowpass(lub + dub, 160), peak=0.80)


    # Player pain / hit grunt breath
    n_p = int(SR * 0.32)
    t_p = np.arange(n_p) / SR
    breath = bandpass(rng.standard_normal(n_p), 280, 1800) * np.exp(-t_p * 11) * 0.8
    hit_thud = np.sin(2 * np.pi * 78 * t_p) * np.exp(-t_p * 28) * 1.1
    save_wav("player_hit.wav", breath + hit_thud, peak=0.82)

    # Flashlight click
    n_f = int(SR * 0.07)
    t_f = np.arange(n_f) / SR
    fc = bandpass(rng.standard_normal(n_f), 2600, 9000) * np.exp(-t_f * 280)
    save_wav("tac_click.wav", fc, peak=0.55)


if __name__ == "__main__":
    for i in range(3):
        make_m4_shot(i)
        make_m4_suppressed(i)
        make_pistol_shot(i)
        make_enemy_shot(i)
        make_brass_clink(i)
    make_bullet_whiz()
    make_reload_events()
    make_impacts()
    make_footsteps()
    make_flashbang()
    make_ambience_and_vitals()
    print(f"Generated {len(os.listdir(OUT))} audio WAV files in {OUT}")

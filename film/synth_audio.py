import os
import glob
import subprocess
import numpy as np
from scipy.signal import butter, filtfilt, fftconvolve
from scipy.io import wavfile
import imageio_ffmpeg

SR = 48000
DUR = 36.0
N = int(SR * DUR)

VO_CLIPS_ORDERED = [
    ('Hero Hook.mp3', 0.18),                                         # 0.18 -> 4.33s (Act 1)
    ('Act 2  3 Animated Splash  Private On-Device AI.mp3', 4.52),    # 4.52 -> 8.81s (Act 2 & 3)
    ('Act 3  4 stampCam  Texture & Rarity).mp3', 9.02),              # 9.02 -> 14.71s (Act 4)
    ('Unique Collection Grid).mp3', 14.95),                          # 14.95 -> 20.74s (Act 5)
    ('Archive  Explore Outdoors Map).mp3', 21.25),                   # 21.25 -> 26.23s (Act 6)
    ('Counter-Scrolling 20-Stamp Passport Wall.mp3', 26.60),         # 26.60 -> 31.29s (Act 7)
    ('Finale CTA.mp3', 31.65),                                       # 31.65 -> 34.63s (Act 8)
]

EXTERNAL_MUSIC_CANDIDATES = [
    'd:/sefer/voiceover/Launch Sequence.mp3',
    'd:/sefer/voiceover/Buantant F Major.mp3',
    'd:/sefer/music.mp3',
    'd:/sefer/music.wav',
    'd:/sefer/music.flac',
    'd:/sefer/music.m4a',
]


def find_external_music():
    for path in EXTERNAL_MUSIC_CANDIDATES:
        if os.path.exists(path):
            return path
    folder_hits = sorted(glob.glob('d:/sefer/music/*.*'))
    for path in folder_hits:
        if path.lower().endswith(('.mp3', '.wav', '.flac', '.m4a', '.aac', '.ogg')):
            return path
    return None


def decode_audio(path, trim_silence=True, trim_leading_only=False, trim_thresh=0.012, normalize=True):
    ff = imageio_ffmpeg.get_ffmpeg_exe()
    cmd = [ff, '-v', 'error', '-i', path, '-f', 'f32le', '-ac', '2', '-ar', str(SR), '-']
    raw = subprocess.check_output(cmd)
    arr = np.frombuffer(raw, dtype=np.float32).reshape(-1, 2).astype(np.float64)
    pk = float(np.max(np.abs(arr)))
    if pk > 0:
        if trim_silence:
            idx = np.where(np.max(np.abs(arr), axis=1) > pk * trim_thresh)[0]
            if len(idx):
                start = max(0, idx[0] - 240)  # keep tiny 5ms clean pre-attack
                end = len(arr) if trim_leading_only else min(len(arr), idx[-1] + 360)
                arr = arr[start:end]
        if normalize:
            arr = arr / pk
    return arr


def lowpass(sig, cutoff, order=3):
    b, a = butter(order, min(0.99, cutoff / (SR * 0.5)), btype='low')
    return filtfilt(b, a, sig, axis=0)


def highpass(sig, cutoff, order=2):
    b, a = butter(order, max(0.001, cutoff / (SR * 0.5)), btype='high')
    return filtfilt(b, a, sig, axis=0)


def bandpass(sig, lo, hi, order=2):
    b, a = butter(order, [max(0.001, lo / (SR * 0.5)), min(0.99, hi / (SR * 0.5))], btype='band')
    return filtfilt(b, a, sig, axis=0)


def pan_3d(sig, pan=0.0, max_itd_ms=0.62):
    """Binaural 3D spatial panner using constant-power ILD + sub-ms ITD + pinna air tilt."""
    pan = float(np.clip(pan, -1.0, 1.0))
    if abs(pan) < 0.01:
        return sig
    n = len(sig)
    idx = np.arange(n, dtype=np.float64)
    itd = abs(pan) * (max_itd_ms / 1000.0) * SR
    delayed = np.empty_like(sig)

    angle = (pan + 1.0) * 0.25 * np.pi
    gl = np.cos(angle) * 1.414
    gr = np.sin(angle) * 1.414

    if pan < 0:
        delayed[:, 0] = sig[:, 0] * gl
        r_del = np.interp(np.maximum(0.0, idx - itd), idx, sig[:, 1])
        tilt = 0.24 * abs(pan)
        delayed[:, 1] = (r_del * (1.0 - tilt) + np.roll(r_del, 1) * tilt) * gr
    else:
        l_del = np.interp(np.maximum(0.0, idx - itd), idx, sig[:, 0])
        tilt = 0.24 * abs(pan)
        delayed[:, 0] = (l_del * (1.0 - tilt) + np.roll(l_del, 1) * tilt) * gl
        delayed[:, 1] = sig[:, 1] * gr
    return delayed


def pan_3d_sweep(sig, pan0=-0.75, pan1=0.75, max_itd_ms=0.65):
    """Dynamic 3D sweeping panner across Left <-> Right."""
    n = len(sig)
    idx = np.arange(n, dtype=np.float64)
    u = np.linspace(0.0, 1.0, n, endpoint=False)
    p = pan0 + (pan1 - pan0) * (0.5 - 0.5 * np.cos(np.pi * u))
    angle = (p + 1.0) * 0.25 * np.pi
    gl = np.cos(angle) * 1.414
    gr = np.sin(angle) * 1.414
    itd_l = np.maximum(0.0, p) * (max_itd_ms / 1000.0) * SR
    itd_r = np.maximum(0.0, -p) * (max_itd_ms / 1000.0) * SR
    out = np.empty_like(sig)
    out[:, 0] = np.interp(np.maximum(0.0, idx - itd_l), idx, sig[:, 0]) * gl
    out[:, 1] = np.interp(np.maximum(0.0, idx - itd_r), idx, sig[:, 1]) * gr
    return out


def add_at(buf, sig, t_sec, gain=1.0, pan=0.0):
    i0 = int(t_sec * SR)
    if i0 >= len(buf) or i0 + len(sig) <= 0:
        return
    if abs(pan) >= 0.01:
        sig = pan_3d(sig, pan)
    s0 = max(0, -i0)
    b0 = max(0, i0)
    length = min(len(sig) - s0, len(buf) - b0)
    if length > 0:
        buf[b0:b0 + length] += sig[s0:s0 + length] * gain


def stereo_reverb(sig, rt60=0.80, wet=0.08):
    ir_len = int(SR * rt60)
    rng = np.random.default_rng(777)
    t = np.linspace(0, rt60, ir_len, endpoint=False)
    decay = np.exp(-6.9 * t / rt60)
    ir = np.zeros((ir_len, 2), dtype=np.float64)
    pre = int(0.016 * SR)
    ir[pre:, 0] = rng.normal(0, 1, ir_len - pre) * decay[:-pre]
    ir[pre:, 1] = rng.normal(0, 1, ir_len - pre) * decay[:-pre]
    ir = lowpass(highpass(ir, 180.0), 4800.0)
    ir /= np.sqrt(np.sum(ir ** 2) + 1e-9)
    rev_l = fftconvolve(sig[:, 0], ir[:, 0], mode='full')[:len(sig)]
    rev_r = fftconvolve(sig[:, 1], ir[:, 1], mode='full')[:len(sig)]
    return sig + np.stack([rev_l, rev_r], axis=1) * wet


def bus_compressor(sig, thresh_db=-12.0, ratio=2.8, attack_ms=6.0, release_ms=95.0, makeup_db=1.5):
    thresh = 10.0 ** (thresh_db / 20.0)
    att = np.exp(-1.0 / (SR * attack_ms / 1000.0))
    rel = np.exp(-1.0 / (SR * release_ms / 1000.0))
    makeup = 10.0 ** (makeup_db / 20.0)

    peak_lr = np.maximum(np.abs(sig[:, 0]), np.abs(sig[:, 1]))
    blk = 64
    n_blk = (len(peak_lr) + blk - 1) // blk
    env_blk = np.zeros(n_blk, dtype=np.float64)
    cur = 0.0
    att_b, rel_b = att ** blk, rel ** blk
    for b in range(n_blk):
        mx = float(np.max(peak_lr[b * blk:(b + 1) * blk]))
        cur = (att_b if mx > cur else rel_b) * cur + (1.0 - (att_b if mx > cur else rel_b)) * mx
        env_blk[b] = cur
    env = np.maximum(np.interp(np.arange(len(peak_lr)), np.arange(n_blk) * blk, env_blk), 1e-6)
    over = np.maximum(1.0, env / thresh)
    return sig * ((over ** (1.0 / ratio - 1.0)) * makeup)[:, None]


def make_paper_whoosh(dur=0.32, lo=320.0, hi=4200.0, pan0=-0.7, pan1=0.7):
    n = int(SR * dur)
    noise = np.random.default_rng(42).normal(0, 1, (n, 2))
    t = np.linspace(0, 1, n)
    env = np.sin(np.pi * t) ** 1.4
    sig = bandpass(noise, lo, hi) * env[:, None] * 0.42
    return pan_3d_sweep(sig, pan0, pan1)


def make_like_pop(pitch_mult=1.0):
    dur = 0.14
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f = (440.0 + 580.0 * (1.0 - np.exp(-38.0 * t))) * pitch_mult
    m = (np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-32.0 * t) + 0.25 * np.sin(2 * np.pi * 1318.5 * pitch_mult * t) * np.exp(-24.0 * t)) * np.minimum(1.0, t / 0.0025)
    return np.stack([m, m], axis=1) * 0.72


def make_pin_ping(freq):
    dur = 0.24
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    m = (np.sin(2 * np.pi * freq * t) * np.exp(-15.0 * t) + 0.28 * np.sin(4 * np.pi * freq * t) * np.exp(-26.0 * t)) * np.minimum(1.0, t / 0.002)
    return np.stack([m, m], axis=1) * 0.48


def make_card_drop(freq=190.0):
    dur = 0.15
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f = freq * np.exp(-24.0 * t) + 65.0
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-24.0 * t)
    rustle = bandpass(np.random.default_rng(int(freq)).normal(0, 1, (len(t), 2)), 700.0, 2600.0) * np.exp(-38.0 * t)[:, None] * 0.22
    return np.stack([body, body], axis=1) * 0.48 + rustle


def make_riser(dur=0.60, pan0=-0.6, pan1=0.6):
    n = int(SR * dur)
    t = np.linspace(0, 1, n)
    sig = bandpass(np.random.default_rng(99).normal(0, 1, (n, 2)), 420.0, 5600.0) * (t[:, None] ** 2.2) * 0.32
    tail = int(0.03 * SR)
    sig[-tail:] *= np.linspace(1, 0, tail)[:, None]
    return pan_3d_sweep(sig, pan0, pan1)


def polish_voice(sig):
    sig = highpass(sig, 85.0, order=2)
    mono_abs = np.max(np.abs(sig), axis=1)
    win = int(0.025 * SR)
    env = np.convolve(mono_abs, np.ones(win) / win, mode='same')
    thresh = 0.22
    gain = np.where(env > thresh, (thresh / np.maximum(env, 1e-6)) ** 0.55, 1.0)
    out = sig * gain[:, None]
    pk = float(np.max(np.abs(out)))
    if pk > 0:
        out /= pk
    return out


def save_wav_and_mp3(sig, wav_path, mp3_path=None, peak_db=-2.0):
    buf = sig.copy()
    pk = np.max(np.abs(buf))
    if pk > 0:
        buf *= (10 ** (peak_db / 20.0)) / pk
    pcm = np.clip(buf * 32767.0, -32768, 32767).astype(np.int16)
    wavfile.write(wav_path, SR, pcm)
    if mp3_path:
        ff = imageio_ffmpeg.get_ffmpeg_exe()
        subprocess.run([ff, '-y', '-v', 'error', '-i', wav_path, '-c:a', 'libmp3lame', '-b:a', '320k', mp3_path], check=True)
    return 20 * np.log10(np.max(np.abs(buf)) + 1e-9)


def build_audio(out_wav='d:/sefer/sefer_audio_mix.wav', out_mp3='d:/sefer/sefer_audio_mix.mp3'):
    sfx_bus = np.zeros((N, 2), dtype=np.float64)

    # Curated D:\ui sounds + 3D Left-Right Sweeping Paper Foley
    snd = {}
    picks = {
        'tick_micro': 'd:/ui sounds/juniorsoundays-ui-sound-37-527788.mp3',
        'tick_light': 'd:/ui sounds/juniorsoundays-ui-sound-76-527826.mp3',
        'shimmer_ui': 'd:/ui sounds/juniorsoundays-ui-sound-10-527836.mp3',
        'pop_bright': 'd:/ui sounds/juniorsoundays-ui-sound-24-527861.mp3',
        'swipe_snap': 'd:/ui sounds/juniorsoundays-ui-sound-41-527814.mp3',
        'bell_tap':   'd:/ui sounds/juniorsoundays-ui-sound-54-527832.mp3',
        'tap_clean':  'd:/ui sounds/juniorsoundays-ui-sound-70-527837.mp3',
        'card_flick': 'd:/ui sounds/juniorsoundays-ui-sound-73-527841.mp3',
        'mint_tone':  'd:/ui sounds/juniorsoundays-ui-sound-81-527839.mp3',
        'soft_click': 'd:/ui sounds/soundshelfstudio-ui-click-soft-512213.mp3',
        'deep_chime': 'd:/ui sounds/soundshelfstudio-deep-ui-chime-585839.mp3',
    }
    for k, path in picks.items():
        if os.path.exists(path):
            snd[k] = decode_audio(path)

    # Act 1 (0.00 -> 4.50s): Stamp flip ticks + instant click-to-hero open sweep
    for j in range(6):
        if 'tick_micro' in snd:
            add_at(sfx_bus, snd['tick_micro'], 0.45 + j * 0.42, gain=0.28, pan=-0.35 + 0.14 * j)
    if 'soft_click' in snd:
        add_at(sfx_bus, snd['soft_click'], 3.45, gain=0.52, pan=0.0)
    add_at(sfx_bus, make_paper_whoosh(0.32, 320, 4200, -0.55, 0.0), 3.47, gain=0.52)

    # Act 2 & 3 (4.50 -> 9.00s): Compass Deep Chime + Optical AI Prism shimmer & ticks + stamp flip
    if 'deep_chime' in snd:
        add_at(sfx_bus, snd['deep_chime'], 3.92, gain=0.50, pan=0.0)
    add_at(sfx_bus, make_paper_whoosh(0.32, 320, 4200, 0.70, -0.35), 5.72, gain=0.46)
    if 'shimmer_ui' in snd:
        add_at(sfx_bus, pan_3d_sweep(snd['shimmer_ui'], -0.65, 0.65), 6.20, gain=0.32)
    for tb in [6.75, 7.20, 7.65]:
        if 'bell_tap' in snd:
            add_at(sfx_bus, snd['bell_tap'], tb, gain=0.26, pan=0.42)
    add_at(sfx_bus, make_pin_ping(987.77), 8.20, gain=0.32, pan=-0.35)
    add_at(sfx_bus, make_card_drop(220.0), 8.70, gain=0.44, pan=-0.35)

    # Act 4 (9.00 -> 14.85s): StampCam -> Swatch taps -> Shutter -> Radial 3D Chad burst -> Hero flight
    add_at(sfx_bus, make_paper_whoosh(0.30, 260, 3400, -0.4, 0.4), 8.95, gain=0.44)
    if 'swipe_snap' in snd:
        add_at(sfx_bus, snd['swipe_snap'], 9.52, gain=0.28, pan=-0.18)
        add_at(sfx_bus, snd['swipe_snap'], 10.02, gain=0.28, pan=0.05)
        add_at(sfx_bus, snd['swipe_snap'], 10.52, gain=0.28, pan=-0.35)
    if 'soft_click' in snd:
        add_at(sfx_bus, snd['soft_click'], 11.20, gain=0.50, pan=0.0)
    for j in range(10):
        if 'tick_micro' in snd:
            add_at(sfx_bus, snd['tick_micro'], 11.35 + j * 0.055, gain=0.28, pan=-0.85 + 1.70 * (j / 9.0))
    if 'mint_tone' in snd:
        add_at(sfx_bus, snd['mint_tone'], 13.05, gain=0.34, pan=0.22)
    add_at(sfx_bus, make_paper_whoosh(0.40, 300, 3800, 0.0, -0.78), 14.42, gain=0.50)

    # Act 5 (14.85 -> 21.15s): Grid flips + 3 heart-pops + trio lift
    for idx in range(1, 8):
        k_s = 'card_flick' if (idx % 2 == 0 and 'card_flick' in snd) else 'tick_light'
        if k_s in snd:
            add_at(sfx_bus, snd[k_s], 15.10 + idx * 0.30, gain=0.24, pan=-0.65 + 0.43 * (idx % 4))
    for idx_l, (tl, lp) in enumerate([(17.65, -0.42), (18.25, 0.05), (18.85, 0.55)]):
        add_at(sfx_bus, make_like_pop(1.0 + idx_l * 0.14), tl, gain=0.50, pan=lp)
    add_at(sfx_bus, make_paper_whoosh(0.38, 320, 3900, -0.55, 0.0), 20.65, gain=0.48)

    # Act 6 (21.15 -> 26.55s): 3 Archive drops -> Map Swell -> 5 Pin Pings -> Burst
    for j, td in enumerate([21.90, 22.18, 22.46]):
        add_at(sfx_bus, make_card_drop(185.0 + j * 30.0), td, gain=0.46, pan=-0.35 + j * 0.10)
        if 'tap_clean' in snd:
            add_at(sfx_bus, snd['tap_clean'], td, gain=0.20, pan=-0.30)
    add_at(sfx_bus, make_riser(0.55, -0.4, 0.4), 22.35, gain=0.44)
    for (tp, pf, pp) in zip([23.20, 23.75, 24.30, 24.85, 25.40], [698.46, 783.99, 880.00, 1046.50, 1174.66], [-0.75, 0.65, -0.45, 0.78, -0.15]):
        add_at(sfx_bus, make_pin_ping(pf), tp, gain=0.36, pan=pp)
        if 'pop_bright' in snd:
            add_at(sfx_bus, snd['pop_bright'], tp, gain=0.18, pan=pp)
    add_at(sfx_bus, make_paper_whoosh(0.40, 280, 4200, -0.80, 0.80), 26.05, gain=0.50)

    # Act 7 & 8 (26.55 -> 36.00s): Wall sweep -> Finale chime -> CTA click -> Black silence fade
    add_at(sfx_bus, make_riser(0.65, 0.85, -0.85), 30.80, gain=0.50)
    if 'deep_chime' in snd:
        add_at(sfx_bus, snd['deep_chime'], 31.55, gain=0.50, pan=0.0)
    if 'soft_click' in snd:
        add_at(sfx_bus, snd['soft_click'], 34.48, gain=0.46, pan=0.0)

    # Music: Buantant F Major.mp3 (trimmed of leading MP3 dead silence, aligned to 0.00s -> 36.00s)
    music_buf = np.zeros((N, 2), dtype=np.float64)
    bgm_path = find_external_music()
    if bgm_path:
        bgm = decode_audio(bgm_path, trim_silence=True, trim_leading_only=True, trim_thresh=0.008, normalize=True)
        take = min(N, len(bgm))
        music_buf[:take] = bgm[:take]
        fade_in_b = min(int(0.015 * SR), take // 8)
        fade_out_b = min(int(0.45 * SR), take // 4)
        music_buf[:fade_in_b] *= np.linspace(0.0, 1.0, fade_in_b)[:, None]
        music_buf[take - fade_out_b:take] *= np.linspace(1.0, 0.0, fade_out_b)[:, None]
        print(f'Loaded music: {bgm_path} (used {take/SR:.2f}s)')
    else:
        raise FileNotFoundError('Expected music file not found (d:/sefer/voiceover/Buantant F Major.mp3)')

    # Voiceover clips from d:\sefer\voiceover\
    vo_buf = np.zeros((N, 2), dtype=np.float64)
    has_vo = False
    for fname, start_s in VO_CLIPS_ORDERED:
        vp = os.path.join('d:/sefer/voiceover', fname)
        if os.path.exists(vp):
            vo_sig = polish_voice(decode_audio(vp))
            add_at(vo_buf, vo_sig, start_s, gain=0.95, pan=0.0)
            has_vo = True
        else:
            print('WARNING: missing voiceover file:', vp)

    vo_room = stereo_reverb(vo_buf, rt60=0.80, wet=0.08) if has_vo else vo_buf

    # Smooth vocal-presence envelope ducking (~220ms window) so Buantant F Major breathes around voice
    if has_vo:
        vo_abs = np.max(np.abs(vo_buf), axis=1)
        win = int(0.22 * SR)
        smooth_env = np.convolve(vo_abs, np.ones(win) / win, mode='same')
        duck = np.clip(1.0 - smooth_env * 2.2, 0.42, 1.0)[:, None]
        # Give Buantant F Major a bit of level consistency before ducking
        music_norm = bus_compressor(music_buf * 0.72, thresh_db=-16.0, ratio=2.4, attack_ms=10.0, release_ms=140.0, makeup_db=2.2)
        mix = music_norm * duck + sfx_bus * 0.72 + vo_room * 1.12
    else:
        mix = music_buf * 0.90 + sfx_bus * 0.75

    mix = bus_compressor(mix, thresh_db=-11.5, ratio=2.8, attack_ms=6.0, release_ms=95.0, makeup_db=1.6)
    mix = np.tanh(mix * 1.06) * 0.92
    fade_in = int(0.025 * SR)
    mix[:fade_in] *= np.linspace(0, 1, fade_in)[:, None]
    # Cinema black-screen audio fade-out drop (34.80s -> 35.85s -> complete silence 35.85..36.00s)
    drop_i0, drop_i1 = int(34.80 * SR), int(35.85 * SR)
    drop_len = drop_i1 - drop_i0
    u_drop = np.linspace(0.0, 1.0, drop_len)
    drop_env = (np.cos(u_drop * np.pi * 0.5) ** 2.1)[:, None]
    mix[drop_i0:drop_i1] *= drop_env
    mix[drop_i1:] = 0.0

    pk_db = save_wav_and_mp3(mix, out_wav, out_mp3, peak_db=-2.0)

    # Also export separate standalone stems for independent editing
    save_wav_and_mp3(vo_room, 'd:/sefer/sefer_stem_voiceover.wav', peak_db=-2.0)
    save_wav_and_mp3(sfx_bus, 'd:/sefer/sefer_stem_sfx.wav', peak_db=-2.0)
    save_wav_and_mp3(vo_room * 1.08 + sfx_bus * 0.72, 'd:/sefer/sefer_stem_vo_sfx.wav', peak_db=-2.0)
    print(f'Rendered separate audio master: {out_wav} + {out_mp3} (peak={pk_db:.2f} dBFS, vo={has_vo})')
    print('Rendered separate stems: sefer_stem_voiceover.wav, sefer_stem_sfx.wav, sefer_stem_vo_sfx.wav')


if __name__ == '__main__':
    build_audio()

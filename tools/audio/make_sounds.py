#!/usr/bin/env python3
"""ゲームの音を作る(すべてプログラムで合成したオリジナルの音。録音・既存の曲は使っていない)。

numpy で波形を作り、ffmpeg で OGG Vorbis にして assets/sounds/ に書き出す。
同じ名前のファイルを assets/sounds/ に置けば、ゲームはその音を使う(Kenney の音などに差しかえられる)。
このスクリプトは AI(Claude)が書いたもの。できた音は「AI で生成した素材」として扱う(docs/CREDITS.md)。

使い方: python3 tools/audio/make_sounds.py [名前 ...](名前を書かなければ全部作る)
"""
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "sounds")
SR = 32000
RNG = np.random.default_rng(20261114)


# --- 部品 ---

def t_of(dur):
    return np.arange(int(dur * SR)) / SR


def silence(dur):
    return np.zeros(int(dur * SR))


def noise(dur):
    return RNG.uniform(-1.0, 1.0, int(dur * SR))


def _shape(x, f_resp):
    """周波数の形 f_resp(周波数の配列) をかける(FFT でフィルター)"""
    n = len(x)
    if n == 0:
        return x
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    return np.fft.irfft(spec * f_resp(f), n)


def lowpass(x, fc, order=2):
    return _shape(x, lambda f: 1.0 / np.sqrt(1.0 + (f / fc) ** (2 * order)))


def highpass(x, fc, order=2):
    return _shape(x, lambda f: 1.0 / np.sqrt(1.0 + (fc / np.maximum(f, 1e-3)) ** (2 * order)))


def bandpass(x, lo, hi, order=2):
    return highpass(lowpass(x, hi, order), lo, order)


def peak(x, fc, q=6.0):
    """ひとつの山(声のフォルマントなど)"""
    return _shape(x, lambda f: 1.0 / (1.0 + (q * (f / fc - fc / np.maximum(f, 1e-3))) ** 2))


def env_exp(dur, decay, attack=0.002):
    t = t_of(dur)
    a = np.minimum(t / max(attack, 1e-4), 1.0)
    return a * np.exp(-t / decay)


def env_ar(dur, attack, release):
    t = t_of(dur)
    a = np.minimum(t / max(attack, 1e-4), 1.0)
    r = np.clip((dur - t) / max(release, 1e-4), 0.0, 1.0)
    return a * r


def tone(freq, dur, wave_kind="sine"):
    """freq: 数か、長さ dur の配列(音の高さの変化)"""
    n = int(dur * SR)
    f = np.full(n, float(freq)) if np.isscalar(freq) else np.asarray(freq)[:n]
    ph = 2 * np.pi * np.cumsum(f) / SR
    if wave_kind == "sine":
        return np.sin(ph)
    if wave_kind == "tri":
        return 2 / np.pi * np.arcsin(np.sin(ph))
    if wave_kind == "square":
        return np.sign(np.sin(ph)) * 0.6
    if wave_kind == "saw":
        return 2.0 * ((ph / (2 * np.pi)) % 1.0) - 1.0
    raise ValueError(wave_kind)


def glide(f0, f1, dur, curve=1.0):
    t = np.linspace(0.0, 1.0, int(dur * SR))
    return f0 + (f1 - f0) * t ** curve


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[: len(p)] += p
    return out


def at(x, start, total=None):
    """x を start 秒の位置に置いた配列"""
    pad = np.zeros(int(start * SR))
    y = np.concatenate([pad, x])
    if total is not None:
        y = np.pad(y, (0, max(0, int(total * SR) - len(y))))[: int(total * SR)]
    return y


def norm(x, level=0.9):
    m = np.max(np.abs(x)) if len(x) else 0
    return x * (level / m) if m > 0 else x


def thud(f0, f1, dur, decay):
    return tone(glide(f0, f1, dur, 0.5), dur) * env_exp(dur, decay)


def click(dur, lo, hi, decay):
    return bandpass(noise(dur), lo, hi) * env_exp(dur, decay)


def bell(freq, dur, decay=0.8, bright=1.0):
    t = t_of(dur)
    out = np.zeros(len(t))
    for ratio, amp, dk in [(1.0, 1.0, 1.0), (2.0, 0.5 * bright, 0.6), (2.76, 0.35 * bright, 0.45),
                           (5.4, 0.18 * bright, 0.25), (8.93, 0.08 * bright, 0.15)]:
        out += amp * np.sin(2 * np.pi * freq * ratio * t) * np.exp(-t / (decay * dk))
    return out * np.minimum(t / 0.003, 1.0)


def pluck(freq, dur, decay=0.25, bright=0.5):
    t = t_of(dur)
    out = np.zeros(len(t))
    for k in range(1, 7):
        out += (bright ** (k - 1)) * np.sin(2 * np.pi * freq * k * t) * np.exp(-t * k / decay / 2.0)
    return out * np.minimum(t / 0.002, 1.0) * np.exp(-t / decay)


def voice(f0_curve, dur, formants, breath=0.15, vib=0.0, vib_rate=6.0):
    """言葉ではない声(「ハッ」「うん」など): 声の高さの変化 + 口の形(フォルマント)"""
    t = t_of(dur)
    f0 = np.asarray(f0_curve)[: len(t)] if not np.isscalar(f0_curve) else np.full(len(t), f0_curve)
    f0 = f0 * (1.0 + vib * np.sin(2 * np.pi * vib_rate * t))
    src = tone(f0, dur, "saw") + breath * noise(dur)
    out = np.zeros(len(t))
    for fc, amp in formants:
        out += amp * peak(src, fc, 5.0)
    return out


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12.0)


# --- 1. 落とし物の音(本物とフェイクは同じ音) ---

def drop_0():
    # ハンカチ「ふわっ」: 布がふわりと落ちる、やわらかい風の音
    d = 0.55
    swish = lowpass(noise(d), 1400) * env_ar(d, 0.12, 0.38)
    flap = bandpass(noise(0.08), 300, 900) * env_exp(0.08, 0.025)
    return norm(mix(swish, at(flap * 0.5, 0.36)), 0.8)


def drop_1():
    # 上履き「ポトッ」: ゴム底の小さな音と、小さく1回はねる
    hit = mix(thud(190, 110, 0.12, 0.035), click(0.03, 1500, 4000, 0.006) * 0.4)
    bounce = mix(thud(170, 120, 0.08, 0.02), click(0.02, 1500, 4000, 0.004) * 0.25) * 0.35
    return norm(mix(hit, at(bounce, 0.13)))


def drop_2():
    # ランドセル「ドスッ」: 低いドスッと、革のパタンと、金具のチャリ
    body = thud(110, 55, 0.35, 0.09)
    leather = bandpass(noise(0.07), 350, 1600) * env_exp(0.07, 0.018)
    buckle = mix(np.sin(2 * np.pi * 3100 * t_of(0.12)), np.sin(2 * np.pi * 4370 * t_of(0.12)) * 0.5) * env_exp(0.12, 0.03)
    return norm(mix(body, leather * 0.7, at(buckle * 0.18, 0.02)))


def drop_3():
    # 机「ガタン」: 木の天板のゴトッと、金属の脚のガチャッ、もう1回ガタッ
    def wood(scale):
        t = t_of(0.3)
        return sum(a * np.sin(2 * np.pi * f * t) * np.exp(-t / dk) for f, a, dk in
                   [(210, 1.0, 0.09), (455, 0.6, 0.06), (780, 0.35, 0.04)]) * scale
    metal = sum(a * np.sin(2 * np.pi * f * t_of(0.18)) for f, a in [(1830, 0.6), (2650, 0.4), (3900, 0.25)]) * env_exp(0.18, 0.04)
    first = mix(wood(1.0), thud(120, 60, 0.25, 0.06) * 0.8, metal * 0.35, click(0.04, 800, 3000, 0.008) * 0.5)
    second = mix(wood(0.5), metal * 0.25)
    return norm(mix(first, at(second, 0.09)))


def drop_4():
    # 教卓「ドーン」: とても低くて長いドーンと、木の箱のひびき、床のゴゴゴ
    d = 0.9
    boom = thud(85, 32, d, 0.28)
    t = t_of(d)
    box = (np.sin(2 * np.pi * 140 * t) * 0.5 + np.sin(2 * np.pi * 285 * t) * 0.3) * np.exp(-t / 0.18)
    rumble = lowpass(noise(d), 180) * env_exp(d, 0.35) * 0.8
    knock = click(0.05, 500, 2500, 0.01) * 0.6
    return norm(mix(boom, box, rumble, knock))


# --- 2. 足音 ---

def step():
    # 鬼の足音: 上履きで床をトッ。スマホのスピーカーやイヤホンでも聞こえるように、少し高めでくっきり
    tap = bandpass(noise(0.08), 700, 3200) * env_exp(0.08, 0.016)
    body = thud(220, 140, 0.07, 0.022) * 0.7
    squeak = tone(glide(1700, 1500, 0.04), 0.04) * env_exp(0.04, 0.01) * 0.12
    return norm(mix(tap, body, squeak), 0.9)


def run_step():
    # 走る足音: 速くて、少しかたい
    return norm(mix(bandpass(noise(0.05), 400, 2500) * env_exp(0.05, 0.012), thud(170, 110, 0.05, 0.015) * 0.5), 0.8)


# --- 3. 座っている人の音 ---

def look():
    # 振り向く「バッ!」: 勢いのある風切り音
    d = 0.2
    sweep = _sweep_noise(d, 500, 3200) * env_ar(d, 0.03, 0.15)
    flap = bandpass(noise(0.05), 200, 800) * env_exp(0.05, 0.015)
    return norm(mix(sweep, at(flap * 0.6, 0.12)))


def _sweep_noise(d, f0, f1):
    """高さが変わっていく風の音(短く区切って、少しずつ帯を動かす)"""
    n = int(d * SR)
    out = np.zeros(n)
    seg = int(0.01 * SR)
    src = noise(d)
    for i in range(0, n, seg):
        k = i / max(n - 1, 1)
        fc = f0 * (f1 / f0) ** k
        part = bandpass(src[max(0, i - seg): i + seg * 2], fc * 0.7, fc * 1.4)
        out[i: i + seg] += part[seg if i >= seg else 0:][: len(out[i: i + seg])]
    return out


def oops():
    # お手つき「シーン…」と、間の抜けた「ぽわわ〜ん」
    d1 = 1.0
    t = t_of(d1)
    shiin = np.sin(2 * np.pi * 2600 * t) * (0.6 + 0.4 * np.sin(2 * np.pi * 7 * t)) * env_ar(d1, 0.2, 0.5) * 0.25
    d2 = 0.8
    f = glide(820, 300, d2, 0.8) * (1 + 0.03 * np.sin(2 * np.pi * 9 * t_of(d2)))
    powan = tone(f, d2, "tri") * env_ar(d2, 0.02, 0.4)
    return norm(mix(shiin, at(powan, 0.55)), 0.75)


def trudge():
    # 体育座りに移る「とぼとぼ」: ゆっくりした、しょんぼりした足音
    one = mix(lowpass(noise(0.12), 500) * env_exp(0.12, 0.04), thud(110, 80, 0.1, 0.035) * 0.7)
    return norm(mix(one, at(one * 0.8, 0.42), at(one * 0.65, 0.86)), 0.7)


def pickup():
    # 拾って立ち上がる「シュッ・ぽん」
    swish = _sweep_noise(0.14, 800, 3000) * env_ar(0.14, 0.02, 0.1)
    pop = tone(glide(500, 1000, 0.1, 0.5), 0.1) * env_exp(0.1, 0.04)
    return norm(mix(swish * 0.7, at(pop, 0.1)))


# --- 4. 追いかけっこの音 ---

def fall():
    # 障害物にぶつかって「ずでーん」: すべる音から、大きなドスン、小さくはねる
    slide = tone(glide(700, 250, 0.25, 1.0), 0.25, "tri") * env_ar(0.25, 0.01, 0.1) * 0.5
    crash = mix(thud(120, 45, 0.45, 0.13), bandpass(noise(0.2), 200, 2500) * env_exp(0.2, 0.05) * 0.6)
    bounce = thud(100, 60, 0.15, 0.04) * 0.35
    return norm(mix(slide, at(crash, 0.18), at(bounce, 0.55)))


def banana():
    # バナナで「つるっ」: きゅっと上がって、すべる
    squeak = tone(glide(600, 1900, 0.16, 0.7), 0.16) * env_ar(0.16, 0.01, 0.05)
    slip = _sweep_noise(0.25, 2500, 700) * env_ar(0.25, 0.02, 0.15) * 0.5
    return norm(mix(squeak, at(slip, 0.1)))


def lap():
    # 2周目に入った合図「ピコーン」
    return norm(mix(bell(midi(84), 0.9, 0.35), at(bell(midi(91), 1.0, 0.45), 0.12)))


def touch():
    # タッチ「パシッ✨」: 手のパシッと、キラキラ
    slap = mix(highpass(noise(0.08), 1500) * env_exp(0.08, 0.012), thud(260, 160, 0.06, 0.015) * 0.5)
    sparkle = mix(*[at(bell(midi(n), 0.5, 0.18, 0.6) * 0.35, 0.06 + i * 0.06) for i, n in enumerate([84, 88, 91, 96])])
    return norm(mix(slap, sparkle))


def sit():
    # 鬼が席に座れた「ストン」
    return norm(mix(thud(160, 90, 0.18, 0.05), at(pluck(midi(79), 0.25, 0.08, 0.3) * 0.4, 0.03)))


# --- 5. スタンプの声(言葉ではない声) ---

def stamp_dropped():
    # 😨「ハッ!」: 息をのむ、短く上がる声
    d = 0.24
    breath = bandpass(noise(0.08), 1200, 5000) * env_exp(0.08, 0.025) * 0.5
    v = voice(glide(380, 560, d, 0.6), d, [(800, 1.0), (1250, 0.6), (2600, 0.2)], breath=0.35) * env_ar(d, 0.01, 0.08)
    return norm(mix(breath, at(v, 0.04)))


def stamp_safe():
    # 👍「うん!」: 口を閉じた明るい「んー↑ん!」
    d1, d2 = 0.14, 0.18
    a = voice(glide(330, 300, d1), d1, [(300, 1.0), (1000, 0.3)], breath=0.05) * env_ar(d1, 0.01, 0.04)
    b = voice(glide(360, 480, d2, 0.5), d2, [(320, 1.0), (1100, 0.35)], breath=0.05) * env_ar(d2, 0.01, 0.07)
    return norm(mix(a, at(b, 0.16)))


def stamp_trust():
    # 🥺「うるうる」: ふるえる、高めの小さな声を2回
    d = 0.28
    def one(f):
        return voice(glide(f, f * 0.85, d), d, [(380, 1.0), (900, 0.5), (2400, 0.15)], breath=0.1, vib=0.04, vib_rate=11) * env_ar(d, 0.02, 0.12)
    return norm(mix(one(560), at(one(520), 0.3)))


# --- 6. 試合の流れの音 ---

def chime():
    # ラウンド開始: 学校のチャイムのような鐘(オリジナルの音の並び)
    notes = [76, 72, 74, 67, 67, 74, 76, 72]
    out = silence(0.1)
    for i, n in enumerate(notes):
        out = mix(out, at(bell(midi(n), 2.2, 0.9, 0.8) * (0.9 if i % 4 else 1.0), 0.05 + i * 0.42 + (0.25 if i >= 4 else 0.0)))
    return norm(out, 0.8)


def _brass(freq, dur):
    t = t_of(dur)
    raw = tone(freq * (1 + 0.004 * np.sin(2 * np.pi * 5 * t)), dur, "saw")
    return lowpass(raw, 1800) * env_ar(dur, 0.02, 0.15)


def reveal():
    # 手下の正体発表「ジャジャーン」
    chord = [60, 64, 67, 72]
    stab = lambda d: mix(*[_brass(midi(n), d) for n in chord])
    cym = highpass(noise(1.4), 4000) * env_exp(1.4, 0.5) * 0.35
    return norm(mix(stab(0.16), at(stab(0.16), 0.22), at(mix(stab(1.3), cym), 0.44)))


def win():
    # ラウンドの勝ち: 明るく上がる
    out = silence(0.1)
    for i, n in enumerate([72, 76, 79, 84]):
        out = mix(out, at(pluck(midi(n), 0.5, 0.25, 0.55) + bell(midi(n + 12), 0.5, 0.25) * 0.2, i * 0.1))
    out = mix(out, at(mix(*[pluck(midi(n), 1.0, 0.5, 0.5) for n in [72, 76, 79, 84]]) * 0.6, 0.42))
    return norm(out)


def lose():
    # ラウンドの負け: しょんぼり下がる「ワ・ワ・ワ・ワ〜ン」
    out = silence(0.1)
    for i, n in enumerate([67, 66, 65]):
        out = mix(out, at(lowpass(tone(midi(n), 0.3, "saw"), 900) * env_ar(0.3, 0.02, 0.1), i * 0.32))
    d = 0.9
    t = t_of(d)
    last = lowpass(tone(midi(64) * (1 + 0.02 * np.sin(2 * np.pi * 6 * t)), d, "saw"), 900) * env_ar(d, 0.02, 0.4)
    return norm(mix(out, at(last, 0.96)), 0.8)


def match_end():
    # 試合の結果発表のファンファーレ
    seq = [(67, 0.0, 0.18), (67, 0.2, 0.18), (67, 0.4, 0.18), (72, 0.6, 0.9)]
    out = silence(0.1)
    for n, s, d in seq:
        out = mix(out, at(mix(_brass(midi(n), d), _brass(midi(n + 4), d) * 0.6, _brass(midi(n - 12), d) * 0.5), s))
    roll = bandpass(noise(0.6), 150, 4000) * env_ar(0.6, 0.3, 0.1) * 0.25
    cym = highpass(noise(1.5), 4000) * env_exp(1.5, 0.6) * 0.3
    return norm(mix(at(roll, 0.0), out, at(cym, 0.6)))


def ui_click():
    # ボタンの「ポッ」
    return norm(tone(glide(700, 1100, 0.06, 0.5), 0.06) * env_exp(0.06, 0.018), 0.7)


# --- 停電イベント ---

def power_off():
    # 停電「ブツッ」: 電気が切れるにぶい音と、蛍光灯のブーンがすっと消える
    zap = mix(bandpass(noise(0.06), 300, 3000) * env_exp(0.06, 0.012), thud(140, 60, 0.12, 0.03) * 0.8)
    d = 0.5
    t = t_of(d)
    hum = (np.sin(2 * np.pi * 100 * t) + 0.4 * np.sin(2 * np.pi * 200 * t)) * np.exp(-t / 0.08) * 0.35
    return norm(mix(zap, hum))


def power_on():
    # 電気がつく「パッ」: 明るいカチッと、蛍光灯がチカッとつく音
    snap = mix(highpass(noise(0.03), 2000) * env_exp(0.03, 0.006), tone(glide(900, 1600, 0.05, 0.5), 0.05) * env_exp(0.05, 0.015) * 0.6)
    flick = mix(*[at(highpass(noise(0.02), 3000) * env_exp(0.02, 0.005) * 0.4, s) for s in [0.08, 0.14]])
    d = 0.6
    t = t_of(d)
    buzz = (np.sin(2 * np.pi * 120 * t) * 0.3 + np.sin(2 * np.pi * 2400 * t) * 0.05) * np.minimum(t / 0.05, 1.0) * np.exp(-t / 0.25)
    return norm(mix(snap, flick, at(buzz, 0.05)))


# --- 7. BGM(オリジナルの曲。ループする) ---

def _render_song(bpm, bars, parts, beats_per_bar=4):
    """parts: [(拍の位置, 長さ(拍), 鳴らす関数(秒) -> 波形, 音量)]。最後の音のしっぽは頭に戻して、すき間なくループさせる"""
    beat = 60.0 / bpm
    total = int(bars * beats_per_bar * beat * SR)
    out = np.zeros(total)
    for pos, length, fn, vol in parts:
        w = fn(length * beat) * vol
        s = int(pos * beat * SR) % total
        end = s + len(w)
        if end <= total:
            out[s:end] += w
        else:
            k = total - s
            out[s:] += w[:k]
            rest = w[k:]
            out[: len(rest)] += rest[:total]
    return out


def _kick(d):
    return thud(130, 45, min(d, 0.3), 0.08)


def _snare(d):
    dd = min(d, 0.25)
    return mix(bandpass(noise(dd), 1000, 6000) * env_exp(dd, 0.06), tone(190, dd) * env_exp(dd, 0.03) * 0.4)


def _hat(d):
    dd = min(d, 0.08)
    return highpass(noise(dd), 7000) * env_exp(dd, 0.015)


def _chord_notes(root, minor):
    return [root, root + (3 if minor else 4), root + 7]


def bgm_lobby():
    # ロビー・結果: 明るく、はずむ曲(ハ長調、128bpm、8小節)
    bpm, bars = 128, 8
    prog = [(60, False), (67, False), (69, True), (65, False)] * 2
    melody = [72, 76, 79, 76, 74, 79, 74, 71, 72, 76, 81, 79, 77, 76, 74, 72,
              72, 76, 79, 81, 79, 76, 74, 76, 77, 76, 74, 72, 74, 76, 72, 0]
    parts = []
    for b, (root, minor) in enumerate(prog):
        for k in range(8):
            parts.append((b * 4 + k * 0.5, 0.45, lambda d, r=root: pluck(midi(r - 24), d, 0.12, 0.4), 0.55))
        for k in [0.5, 1.5, 2.5, 3.5]:
            for n in _chord_notes(root, minor):
                parts.append((b * 4 + k, 0.4, lambda d, n=n: pluck(midi(n), d, 0.08, 0.5), 0.12))
        parts.append((b * 4 + 0, 0.5, _kick, 0.5))
        parts.append((b * 4 + 2, 0.5, _kick, 0.5))
        parts.append((b * 4 + 1, 0.5, _snare, 0.25))
        parts.append((b * 4 + 3, 0.5, _snare, 0.25))
        for k in range(8):
            parts.append((b * 4 + k * 0.5, 0.25, _hat, 0.08))
    for i, n in enumerate(melody):
        if n:
            parts.append((i * 1.0, 0.9, lambda d, n=n: mix(tone(midi(n), d, "square") * env_ar(d, 0.01, 0.12) * 0.5,
                                                           bell(midi(n), d, 0.3, 0.5) * 0.3), 0.3))
    return norm(_render_song(bpm, bars, parts), 0.8)


def shh():
    # 先生の「しーっ!」: 高い音の多い息の音(だんだん大きく、すっと消える)
    d = 1.1
    t = t_of(d)
    breath = bandpass(noise(d), 2500, 7000)
    e = np.minimum(t / 0.15, 1.0) * np.clip((d - t) / 0.35, 0.0, 1.0)
    return norm(breath * e, 0.7)


def wind_gust():
    # 突風: 「ビューッ」と強まって弱まる風(音の高さも少し動く)
    d = 2.2
    t = t_of(d)
    w = mix(lowpass(noise(d), 900), bandpass(noise(d), 600, 1800) * 0.6)
    e = np.sin(np.pi * np.clip(t / d, 0, 1)) ** 1.5
    return norm(w * e, 0.8)


def gull():
    # カモメ: 「ミャーオ、ミャーオ」と高く鳴く(2回)
    d = 1.3
    out = np.zeros(int(d * SR))
    for st in (0.0, 0.55):
        ln = 0.42
        f = glide(1900, 1300, ln) * (1.0 + 0.03 * np.sin(2 * np.pi * 30 * t_of(ln)))
        call = mix(tone(f, ln, "saw") * 0.4, tone(f * 2, ln) * 0.2)
        call = bandpass(call, 900, 4500) * env_ar(ln, 0.04, 0.2)
        out = out + at(call, st, d)
    return norm(out, 0.75)


def water_pyuu():
    # 水鉄砲「ピューッ!」: 高い笛のような音がすっと下がり、最後に「バシャッ」
    d = 0.75
    ln = 0.42
    f = glide(2400, 1300, ln)
    whistle = (tone(f, ln) * 0.5 + bandpass(noise(ln), 1500, 4000) * 0.35) * env_ar(ln, 0.02, 0.1)
    splash = bandpass(noise(0.35), 500, 5000) * env_exp(0.35, 0.09)
    return norm(mix(at(whistle, 0.0, d), at(splash * 0.9, 0.36, d)), 0.8)


def bashaa():
    # 水がかかる「バシャッ」: 水しぶきのはじける音
    d = 0.5
    hit = bandpass(noise(d), 400, 6000) * env_exp(d, 0.08)
    body = lowpass(noise(d), 700) * env_exp(d, 0.05) * 0.6
    return norm(mix(hit, body), 0.8)


def zazaa():
    # 砂のお城が崩れる「ザザーッ」: ざらざらした砂の音が流れ落ちる
    d = 1.0
    t = t_of(d)
    grains = bandpass(noise(d), 1200, 6000) * (0.6 + 0.4 * (np.random.rand(len(t)) > 0.7))
    e = np.minimum(t / 0.05, 1.0) * np.exp(-t * 2.6)
    return norm(mix(grains * e, lowpass(noise(d), 400) * e * 0.5), 0.8)


def prank_erase():
    # いたずらっ子の消しゴム「ゴシゴシ」: こする音が4回(行ったり来たり)
    d = 0.4
    out = np.zeros(int(d * SR))
    for k in range(4):
        ln = 0.085
        rub = bandpass(noise(ln), 600 + 300 * (k % 2), 2600) * env_ar(ln, 0.012, 0.05)
        out = out + at(rub, k * 0.095, d)
    return norm(out, 0.7)


def prank_write():
    # クレヨンで書く「カキカキ」: 短い引っかく音が5回
    d = 0.45
    out = np.zeros(int(d * SR))
    for k in range(5):
        ln = 0.06
        scr = bandpass(noise(ln), 1800, 5200) * env_exp(ln, 0.02)
        tick = click(0.02, 2500, 6000, 0.004) * 0.6
        out = out + at(mix(scr, tick), k * 0.085, d)
    return norm(out, 0.65)


def prank_laugh():
    # いたずらっ子の小さな笑い声「にしし」: 高い声で短く3回
    d = 0.55
    out = np.zeros(int(d * SR))
    for k, f0 in enumerate((620, 700, 660)):
        ln = 0.12
        v = voice(glide(f0, f0 * 1.08, ln), ln, [(900, 1.0), (2400, 0.6)], breath=0.35) * env_ar(ln, 0.01, 0.07)
        out = out + at(v, 0.04 + k * 0.15, d)
    return norm(out, 0.6)


def amano_flip():
    # あまのじゃくで言葉がくるっと回る「くるっ」: 軽い風切り音と、上がって下がる短い音
    d = 0.32
    sw = bandpass(noise(0.22), 900, 4200) * env_ar(0.22, 0.06, 0.12) * 0.5
    g = glide(700, 1400, 0.12)
    a = np.sin(2 * np.pi * np.cumsum(g) / SR) * env_ar(0.12, 0.005, 0.08) * 0.5
    g2 = glide(1400, 900, 0.12)
    b = np.sin(2 * np.pi * np.cumsum(g2) / SR) * env_ar(0.12, 0.005, 0.09) * 0.4
    return norm(mix(at(sw, 0.0, d), at(a, 0.04, d), at(b, 0.16, d)), 0.6)


def amano_jump():
    # あまのじゃくが「ぴょん!」と飛び出す: ばねのように上がる音
    d = 0.4
    g = glide(260, 900, 0.22, 0.6)
    a = np.sin(2 * np.pi * np.cumsum(g) / SR) * env_ar(0.22, 0.004, 0.12)
    b = np.sin(4 * np.pi * np.cumsum(g) / SR) * env_ar(0.22, 0.004, 0.1) * 0.3
    pop = click(0.03, 800, 3000, 0.008) * 0.5
    return norm(mix(at(pop, 0.0, d), at(a + b, 0.02, d)), 0.65)


def sigh():
    # ほっとした「ふぅ…」: 息の音(のどの奥から口へぬける)が、ゆっくり弱くなる
    d = 0.8
    t = t_of(d)
    breath = noise(d)
    x = bandpass(breath, 350, 1800) * 0.8 + bandpass(breath, 1800, 3500) * 0.25
    # 口の形(フォルマント)が「ふ」→「う」へ
    x = x + voice(glide(190, 150, d), d, [(500, 0.15), (900, 0.08)], breath=0.9) * 0.12
    e = np.minimum(t / 0.08, 1.0) * np.exp(-t * 3.2)
    return norm(lowpass(x * e, 3000), 0.6)


def heartbeat():
    # アニメっぽい弾む心臓の音「ドック・ドックン」(1拍): ボヨンと少しバネのような、かわいい音。
    # 1つ目は小さく短く、2つ目は大きく。音の高さが一度上がってから下がる(ボヨン)+ 小さくふるえる(バネ)
    d = 0.5

    def boing(f0, f_peak, f1, length, amp):
        t = t_of(length)
        n = len(t)
        up = int(n * 0.18)
        f = np.concatenate([np.linspace(f0, f_peak, up), np.linspace(f_peak, f1, n - up)])
        f = f * (1.0 + 0.06 * np.sin(2 * np.pi * 22 * t) * np.exp(-t / 0.08))
        att = np.minimum(t / 0.003, 1.0)
        body = tone(f, length) * att * np.exp(-t / (length * 0.38))
        # スマホでも聞こえるように、倍音を少し
        body = body + tone(f * 2.0, length) * att * np.exp(-t / (length * 0.2)) * 0.35
        thump = tone(glide(120, 70, length, 0.5), length) * att * np.exp(-t / 0.03) * 0.5
        return (body + thump) * amp

    dok = boing(170, 260, 150, 0.14, 0.6)
    dokun = boing(150, 280, 120, 0.24, 1.0)
    x = mix(at(dok, 0.0, d), at(dokun, 0.19, d))
    x = np.tanh(x * 1.6) / np.tanh(1.6)
    return norm(x, 0.95)


# --- 心臓の音の候補(GameConfig.HEART_SOUND で選ぶ)。どれも1拍 0.5秒:「ドック」が 0秒、「ドックン」が 0.19秒 ---

def _heart_pair(dok, dokun, drive=1.4):
    d = 0.5
    x = mix(at(dok, 0.0, d), at(dokun, 0.19, d))
    x = np.tanh(x * drive) / np.tanh(drive)
    return norm(x, 0.95)


def heartbeat_a():
    # A: やわらかい「ドクン」(本物の心臓に近い、低くて丸い音。スマホでも聞こえるように少しだけ倍音)
    def beat(f0, length, amp):
        t = t_of(length)
        body = tone(glide(f0, f0 * 0.55, length, 0.4), length) * env_exp(length, length * 0.3, 0.004)
        over = tone(glide(f0 * 2.2, f0 * 1.4, length, 0.5), length) * env_exp(length, length * 0.12, 0.003) * 0.3
        soft = lowpass(noise(length), 350) * env_exp(length, 0.02, 0.002) * 0.6
        return (body + over + soft) * amp
    return _heart_pair(beat(95, 0.13, 0.6), beat(80, 0.2, 1.0), 1.8)


def heartbeat_b():
    # B: ゴムの「ボヨン」(大きく上がって下がる・ぷるぷるふるえる。やわらかいゴムのおもちゃ)
    def boing(f0, fp, f1, length, amp):
        t = t_of(length)
        n = len(t)
        up = int(n * 0.12)
        f = np.concatenate([np.linspace(f0, fp, up), np.geomspace(fp, f1, n - up)])
        f = f * (1.0 + 0.1 * np.sin(2 * np.pi * 14 * t) * np.exp(-t / 0.12))
        body = lowpass(tone(f, length, "tri"), 1400) * env_exp(length, length * 0.45, 0.004)
        thump = thud(110, 60, length, 0.03) * 0.6
        return (body + thump) * amp
    return _heart_pair(boing(140, 300, 120, 0.15, 0.55), boing(120, 340, 95, 0.28, 1.0))


def heartbeat_c():
    # C: 太鼓の「ドッ・ドン!」(和太鼓のような、はっきりした打つ音。ばちの「カッ」も少し)
    def drum(f0, length, amp):
        t = t_of(length)
        f = glide(f0, f0 * 0.6, length, 0.3)
        body = np.zeros(len(t))
        for ratio, a, dk in [(1.0, 1.0, 1.0), (1.59, 0.45, 0.5), (2.14, 0.25, 0.3)]:
            body += tone(f * ratio, length) * a * np.exp(-t / (length * 0.35 * dk))
        stick = bandpass(noise(length), 1200, 3500) * env_exp(length, 0.008, 0.0005) * 0.5
        return (body * np.minimum(t / 0.002, 1.0) + stick) * amp
    return _heart_pair(drum(150, 0.14, 0.55), drum(120, 0.26, 1.0), 1.6)


def heartbeat_d():
    # D: マンガの「ドックン!」+「ビヨヨ〜ン」(映画『マスク』のような大げさなバネの音。2つ目が大きくびよよんとゆれる)
    def thump(f0, length, amp):
        return thud(f0, f0 * 0.5, length, length * 0.3) * amp
    def sproing(length, amp):
        t = t_of(length)
        f = 190 + 230 * np.minimum(t / 0.05, 1.0) * np.exp(-t / 0.18)
        f = f * (1.0 + 0.16 * np.sin(2 * np.pi * 17 * t) * np.exp(-t / 0.2))
        return lowpass(tone(f, length, "tri"), 1800) * env_exp(length, length * 0.4, 0.003) * amp
    dok = thump(120, 0.12, 0.6)
    dokun = mix(thump(110, 0.18, 0.9), sproing(0.3, 0.75))
    return _heart_pair(dok, dokun, 1.3)


def heartbeat_e():
    # E: ゴムまりの「ポン・ポーン」(高めで軽く、かわいい。弾むボール)
    def pon(f0, length, amp):
        t = t_of(length)
        f = np.concatenate([np.linspace(f0 * 0.7, f0 * 1.25, int(len(t) * 0.08)),
                            np.geomspace(f0 * 1.25, f0 * 0.8, len(t) - int(len(t) * 0.08))])
        body = tone(f, length) * env_exp(length, length * 0.35, 0.002)
        body += tone(f * 2.0, length) * env_exp(length, length * 0.15, 0.002) * 0.25
        return body * amp
    return _heart_pair(pon(330, 0.12, 0.55), pon(250, 0.22, 1.0), 1.2)


def bgm_ending():
    # 試合の終わり(試合終了 → 表彰台 → 称号発表): わくわくする行進曲(ト長調、112bpm、8小節)。小太鼓がだんだん大きく
    bpm, bars = 112, 8
    prog = [(55, False), (60, False), (62, False), (55, False), (64, True), (60, False), (62, False), (62, False)]
    melody = [67, 0, 71, 74, 72, 71, 69, 0, 67, 69, 71, 72, 74, 0, 79, 0,
              76, 74, 72, 71, 69, 71, 72, 0, 74, 72, 71, 69, 67, 0, 74, 0]
    parts = []
    for b, (root, minor) in enumerate(prog):
        for k in [0, 2]:
            parts.append((b * 4 + k, 0.9, lambda d, r=root: pluck(midi(r - 24), d, 0.15, 0.4), 0.6))
        for k in [1, 3]:
            for n in _chord_notes(root, minor):
                parts.append((b * 4 + k, 0.5, lambda d, n=n: pluck(midi(n), d, 0.1, 0.5), 0.14))
        parts.append((b * 4 + 0, 0.5, _kick, 0.5))
        parts.append((b * 4 + 2, 0.5, _kick, 0.45))
        for k in range(8):
            parts.append((b * 4 + k * 0.5, 0.3, _snare, 0.08 + 0.025 * b))
    for i, n in enumerate(melody):
        if n:
            parts.append((i * 1.0, 0.9, lambda d, n=n: mix(_brass(midi(n), d) * 0.5, bell(midi(n), d, 0.3, 0.4) * 0.2), 0.32))
    return norm(_render_song(bpm, bars, parts), 0.8)


def bgm_photo():
    # 記念写真: 明るく、はずむ曲(ヘ長調、140bpm、8小節)
    bpm, bars = 140, 8
    prog = [(53, False), (58, False), (60, False), (53, False)] * 2
    melody = [77, 81, 84, 81, 79, 77, 79, 81, 82, 81, 79, 77, 76, 79, 77, 0,
              77, 81, 84, 86, 84, 81, 79, 81, 82, 84, 81, 79, 77, 76, 77, 0]
    parts = []
    for b, (root, minor) in enumerate(prog):
        for k in range(8):
            parts.append((b * 4 + k * 0.5, 0.45, lambda d, r=root: pluck(midi(r - 24), d, 0.12, 0.4), 0.55))
        for k in [0.5, 1.5, 2.5, 3.5]:
            for n in _chord_notes(root, minor):
                parts.append((b * 4 + k, 0.4, lambda d, n=n: pluck(midi(n), d, 0.08, 0.5), 0.12))
        parts.append((b * 4 + 0, 0.5, _kick, 0.5))
        parts.append((b * 4 + 2, 0.5, _kick, 0.5))
        parts.append((b * 4 + 1, 0.5, _snare, 0.25))
        parts.append((b * 4 + 3, 0.5, _snare, 0.25))
        for k in range(8):
            parts.append((b * 4 + k * 0.5, 0.25, _hat, 0.08))
    for i, n in enumerate(melody):
        if n:
            parts.append((i * 1.0, 0.9, lambda d, n=n: mix(bell(midi(n), d, 0.4, 0.8) * 0.45,
                                                           tone(midi(n), d, "tri") * env_ar(d, 0.01, 0.2) * 0.3), 0.3))
    return norm(_render_song(bpm, bars, parts), 0.8)


def _bgm_round(level):
    # ラウンド中: 控えめで、少し緊張感のある曲(イ短調)。ラウンドが進むほど楽器が増える(level 1〜3)。
    # 鬼との距離では変えない(BGM で鬼の場所がわからないように)
    bpm = [88, 92, 96][level - 1]
    bars = 8
    prog = [(57, True), (53, False), (50, True), (52, False)] * 2
    tip = [69, 0, 72, 0, 71, 0, 69, 0, 65, 0, 69, 0, 68, 0, 64, 0]
    parts = []
    for b, (root, minor) in enumerate(prog):
        # つま先立ちのようなピチカート
        for k, n in enumerate(_chord_notes(root, minor) + [root + 12]):
            parts.append((b * 4 + k, 0.4, lambda d, n=n: pluck(midi(n), d, 0.07, 0.35), 0.35))
        # うすい音のじゅうたん
        for n in _chord_notes(root - 12, minor):
            parts.append((b * 4, 4.0, lambda d, n=n: lowpass(tone(midi(n), d, "tri"), 900) * env_ar(d, 0.6, 0.8), 0.06))
        if level >= 2:
            for k in range(4):
                parts.append((b * 4 + k + 0.5, 0.25, _hat, 0.05))
        if level >= 3:
            for k in range(4):
                parts.append((b * 4 + k, 0.5, lambda d, r=root: pluck(midi(r - 24), d, 0.1, 0.3), 0.35))
    if level >= 2:
        for i, n in enumerate(tip * 2):
            if n:
                parts.append((i * 1.0, 0.3, lambda d, n=n: bell(midi(n + 12), d + 0.4, 0.25, 0.4), 0.08))
    return norm(_render_song(bpm, bars, parts), 0.75)


# --- 教室のラウンド中の曲: 小学校の音楽の時間の楽器(リコーダー・鍵盤ハーモニカ・木琴・カスタネット・タンバリン) ---

def _recorder(freq, d):
    # リコーダー: やわらかい丸い音に、少しの息の音と、ゆるいビブラート
    t = t_of(d)
    f = freq * (1.0 + 0.004 * np.sin(2 * np.pi * 5.5 * t) * np.minimum(t / 0.25, 1.0))
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = np.sin(ph) + 0.18 * np.sin(2 * ph) + 0.06 * np.sin(3 * ph)
    breath = bandpass(noise(d), freq * 1.5, min(freq * 6, 12000)) * 0.06
    return (body + breath) * env_ar(d, 0.03, 0.06)


def _melodica(freq, d):
    # 鍵盤ハーモニカ: リードのビーッとした音(のこぎり波を少しこもらせる)と、息のゆれ
    t = t_of(d)
    raw = tone(freq, d, "saw") * 0.6 + tone(freq * 1.003, d, "saw") * 0.4
    return lowpass(raw, 2200) * (0.85 + 0.15 * np.sin(2 * np.pi * 4.0 * t)) * env_ar(d, 0.04, 0.1)


def _xylo(freq, d):
    # 木琴: 木をたたいた、短くてころっとした音
    dd = min(d, 0.35)
    t = t_of(dd)
    w = (np.sin(2 * np.pi * freq * t) + 0.35 * np.sin(2 * np.pi * freq * 3.9 * t) * np.exp(-t / 0.03)) * np.exp(-t / 0.13)
    return mix(w, click(0.01, 1500, 5000, 0.002) * 0.15)


def _castanet(d):
    dd = min(d, 0.06)
    return bandpass(noise(dd), 1800, 6500) * env_exp(dd, 0.008) + bandpass(noise(dd), 900, 2500) * env_exp(dd, 0.012) * 0.5


def _tambourine(d):
    dd = min(d, 0.22)
    t = t_of(dd)
    jingle = sum(np.sin(2 * np.pi * f * t) for f in [5200, 6100, 7300, 8800]) * 0.15
    return (highpass(noise(dd), 5000) * 0.6 + jingle) * env_exp(dd, 0.06)


def _bgm_school(level):
    # 教室のラウンド中: 小学校っぽい明るい曲(ハ長調・ドレミソラ)。音を短く切って、ぬき足さし足のドキドキ感。
    # ラウンドが進むほど楽器が増えて、少し速くなる(level 1〜3)。鬼との距離では変えない
    bpm = [100, 104, 110][level - 1]
    bars = 8
    prog = [(60, False), (65, False), (67, False), (60, False), (69, True), (65, False), (67, False), (60, False)]
    melody = [67, 0, 69, 67, 64, 0, 62, 64, 67, 67, 69, 72, 69, 0, 67, 0,
              64, 64, 62, 60, 62, 0, 64, 67, 69, 67, 64, 62, 60, 0, 0, 0]
    parts = []
    for b, (root, minor) in enumerate(prog):
        # 木琴: ドン・ソン(根音と5度)を、はずむように
        for k, n in enumerate([root - 12, root - 5, root - 12, root - 5]):
            parts.append((b * 4 + k, 0.5, lambda d, n=n: _xylo(midi(n + 12), d), 0.32))
        if level >= 2:
            # 鍵盤ハーモニカ: 2拍目と4拍目に、短い和音
            for k in [1, 3]:
                for n in _chord_notes(root, minor):
                    parts.append((b * 4 + k, 0.45, lambda d, n=n: _melodica(midi(n), d), 0.06))
            # カスタネット: ウン・タ・ウン・タ・タ
            for k in [1, 3, 3.5]:
                parts.append((b * 4 + k, 0.2, _castanet, 0.18))
        if level >= 3:
            # タンバリン: 1拍目にシャン、ベースの木琴をもう1オクターブ下で
            parts.append((b * 4, 0.3, _tambourine, 0.14))
            parts.append((b * 4 + 2, 0.3, _tambourine, 0.08))
            for k in range(4):
                parts.append((b * 4 + k + 0.5, 0.3, lambda d, r=root: _xylo(midi(r), d), 0.12))
    # リコーダーのメロディ(短く切る: ぬき足さし足)
    for i, n in enumerate(melody):
        if n:
            parts.append((i * 1.0, 0.55, lambda d, n=n: _recorder(midi(n + 12), d), 0.22))
    return norm(_render_song(bpm, bars, parts), 0.75)


# --- 海辺: スチールドラム・ウクレレ・シェイカーの南国の音 ---

def _steel(freq, d):
    # スチールドラム: 金属の太鼓をポワンとたたいた音(倍音が少しずれていて、音の頭が少し上から下がる)
    dd = min(d + 0.3, 1.2)
    t = t_of(dd)
    f = freq * (1.0 + 0.012 * np.exp(-t / 0.03))
    ph = 2 * np.pi * np.cumsum(f) / SR
    w = (np.sin(ph) * np.exp(-t / 0.45) + 0.5 * np.sin(2.0 * ph) * np.exp(-t / 0.25)
         + 0.25 * np.sin(3.02 * ph) * np.exp(-t / 0.12) + 0.12 * np.sin(4.1 * ph) * np.exp(-t / 0.06))
    return w * np.minimum(t / 0.004, 1.0)


def _uke(freq, d):
    # ウクレレ: ナイロン弦の、明るくて軽いはじいた音
    return pluck(freq, min(d, 0.6), 0.18, 0.55)


def _uke_strum(root, minor, d):
    # ウクレレのジャカッ(4本の弦を少しずつずらして鳴らす)
    notes = [root + 12 + n for n in ([0, 3, 7, 12] if minor else [0, 4, 7, 12])]
    total = d + 0.06
    out = np.zeros(int(total * SR))
    for k, n in enumerate(notes):
        w = _uke(midi(n), d)
        st = int(k * 0.012 * SR)
        out[st: st + len(w)] += w[: len(out) - st]
    return out


def _shaker(d):
    dd = min(d, 0.09)
    return highpass(noise(dd), 5500) * env_ar(dd, 0.02, 0.06)


def _lap_steel(f0, f1, d, slide=0.12, vib=0.012):
    # ハワイアン・スチールギター: 前の高さ(f0)から目的の高さ(f1)へすべって入り、のばしながら ゆったりゆれる、あまい音
    dd = d + 0.25
    t = t_of(dd)
    k = np.minimum(t / max(slide, 0.001), 1.0)
    f = f0 + (f1 - f0) * (1.0 - (1.0 - k) ** 2)
    f = f * (1.0 + vib * np.sin(2 * np.pi * 5.2 * t) * np.minimum(t / 0.35, 1.0))
    ph = 2 * np.pi * np.cumsum(f) / SR
    w = sum((0.62 ** (h - 1)) * np.sin(h * ph) for h in range(1, 7))
    w = lowpass(w, 2600)
    env = np.minimum(t / 0.025, 1.0) * np.exp(-t / 1.6) * np.clip((dd - t) / 0.25, 0.0, 1.0)
    return w * env * 0.6


def _uke7_strum(root, kind, d, up=False):
    # ウクレレのジャン(下ろす)/ジャカ(上げる: 高い弦から、少し小さく)。kind: "maj" / "min" / "7"
    shape = {"maj": [0, 4, 7, 12], "min": [0, 3, 7, 12], "7": [0, 4, 10, 16]}[kind]
    notes = [root + 12 + n for n in shape]
    if up:
        notes = notes[::-1]
    total = d + 0.06
    out = np.zeros(int(total * SR))
    for k, n in enumerate(notes):
        w = _uke(midi(n), d) * (0.7 if up else 1.0)
        st = int(k * 0.011 * SR)
        out[st: st + len(w)] += w[: len(out) - st]
    return out


def _ipu(d, slap=False):
    # イプ(ひょうたんの太鼓): 低く こもった「ドゥン」/手のひらでたたく「パッ」
    dd = min(d, 0.35)
    if slap:
        return mix(bandpass(noise(dd), 700, 2500) * env_exp(dd, 0.025), tone(330, dd) * env_exp(dd, 0.03) * 0.3)
    return mix(thud(150, 80, dd, 0.09), lowpass(noise(dd), 400) * env_exp(dd, 0.04) * 0.4)


def beach_start():
    # 海辺のラウンド開始: ウクレレのジャラ〜ンに、スチールギターが下から「ポワ〜ン」とすべり上がる
    d = 2.2
    out = np.zeros(int(d * SR))
    out = out + at(_uke7_strum(65, "maj", 1.2) * 0.5, 0.0, d)
    out = out + at(_uke7_strum(65, "maj", 0.3, True) * 0.35, 0.22, d)
    out = out + at(_lap_steel(midi(69), midi(77), 0.55, 0.18), 0.05, d)
    out = out + at(_lap_steel(midi(76), midi(81), 1.2, 0.22, 0.016), 0.62, d)
    out = out + at(pluck(midi(41), 1.0, 0.3, 0.25) * 0.5, 0.0, d)
    return norm(out, 0.8)


def _bgm_beach(level):
    # 海辺のラウンド中: ハワイアン(ヘ長調、はずむリズム)。ウクレレの「ジャン・ジャカ」、ベース、
    # スチールギターのすべるメロディ。コードは F・D7・G7・C7 のハワイアンの決まった流れ。
    # ラウンドが進むほど楽器が増えて少し速くなる。鬼との距離では変えない
    bpm = [88, 92, 98][level - 1]
    bars = 8
    prog = [(65, "maj"), (65, "maj"), (62, "7"), (62, "7"), (67, "7"), (60, "7"), (65, "maj"), (60, "7")]
    # メロディ(1小節 4拍、1拍ずつ。0 は休み。-1 は前の音をのばす)
    melody = [72, -1, 74, 72, 69, -1, -1, 0, 74, -1, 72, 69, 66, -1, -1, 0,
              67, -1, 69, 70, 71, -1, 74, -1, 72, -1, -1, -1, 0, 69, 70, 72]
    parts = []
    swing = 2.0 / 3.0
    for b, (root, kind) in enumerate(prog):
        # ウクレレ: ジャン(1拍目)・ジャン(2拍目)・ジャカ(はねて)・ジャカ・ジャン(4拍目)・ジャカ
        for pos, up in [(0, False), (1, False), (1 + swing, True), (2 + swing, True), (3, False), (3 + swing, True)]:
            parts.append((b * 4 + pos, 0.4, lambda d, r=root, k=kind, u=up: _uke7_strum(r, k, d, u), 0.13 if not up else 0.1))
        # ベース: 1拍目は根音、3拍目は5度(レベル3では4拍とも歩く)
        if level >= 3:
            walk = [0, 7, 9, 7] if kind != "7" else [0, 4, 7, 10]
            for k, iv in enumerate(walk):
                parts.append((b * 4 + k, 0.9, lambda d, r=root, iv=iv: pluck(midi(r - 24 + iv), d, 0.22, 0.25), 0.36))
        else:
            parts.append((b * 4, 1.8, lambda d, r=root: pluck(midi(r - 24), d, 0.25, 0.25), 0.42))
            parts.append((b * 4 + 2, 1.8, lambda d, r=root: pluck(midi(r - 17), d, 0.25, 0.25), 0.32))
        if level >= 2:
            # イプ(ひょうたんの太鼓): ドゥン・パッ
            parts.append((b * 4, 0.4, lambda d: _ipu(d), 0.32))
            parts.append((b * 4 + 1 + swing, 0.3, lambda d: _ipu(d), 0.18))
            parts.append((b * 4 + 2, 0.3, lambda d: _ipu(d, True), 0.2))
            parts.append((b * 4 + 3, 0.3, lambda d: _ipu(d, True), 0.14))
        if level >= 3:
            # シェイカー(はねる8分)
            for k in range(4):
                parts.append((b * 4 + k, 0.2, _shaker, 0.07))
                parts.append((b * 4 + k + swing, 0.2, _shaker, 0.05))
    # スチールギター: のばす音は長く、前の音から(最初は全音下から)すべって入る
    prev = None
    i = 0
    while i < len(melody):
        n = melody[i]
        if n > 0:
            length = 1
            while i + length < len(melody) and melody[i + length] == -1:
                length += 1
            f0 = midi(prev) if prev else midi(n - 2)
            slide = 0.16 if prev is None or abs(n - prev) > 2 else 0.09
            parts.append((i * 1.0, length * 0.92, lambda d, a=f0, b2=midi(n), s2=slide: _lap_steel(a, b2, d, s2), 0.3))
            prev = n
            i += length
        else:
            prev = None if n == 0 else prev
            i += 1
    return norm(_render_song(bpm, bars, parts), 0.75)


def bgm_beach_1():
    return _bgm_beach(1)


def bgm_beach_2():
    return _bgm_beach(2)


def bgm_beach_3():
    return _bgm_beach(3)


def bgm_school_1():
    return _bgm_school(1)


def bgm_school_2():
    return _bgm_school(2)


def bgm_school_3():
    return _bgm_school(3)


def bgm_round_1():
    return _bgm_round(1)


def bgm_round_2():
    return _bgm_round(2)


def bgm_round_3():
    return _bgm_round(3)


def bgm_chase():
    # 追いかけっこ: テンポの速い曲(168bpm)
    bpm, bars = 168, 8
    prog = [(57, True), (57, True), (53, False), (55, False)] * 2
    lead = [81, 79, 76, 79, 81, 84, 81, 79, 77, 76, 74, 76, 77, 79, 76, 72,
            81, 79, 76, 79, 81, 84, 86, 84, 83, 81, 79, 81, 83, 84, 83, 79]
    parts = []
    for b, (root, minor) in enumerate(prog):
        for k in range(8):
            n = root - 12 if k % 2 == 0 else root
            parts.append((b * 4 + k * 0.5, 0.45, lambda d, n=n: lowpass(tone(midi(n - 12), d, "saw"), 700) * env_ar(d, 0.005, 0.05), 0.4))
        for k in range(4):
            parts.append((b * 4 + k, 0.5, _kick, 0.55))
        parts.append((b * 4 + 1, 0.5, _snare, 0.35))
        parts.append((b * 4 + 3, 0.5, _snare, 0.35))
        for k in range(8):
            parts.append((b * 4 + k * 0.5, 0.25, _hat, 0.1))
    for i, n in enumerate(lead):
        parts.append((i * 1.0, 0.45, lambda d, n=n: tone(midi(n), d, "square") * env_ar(d, 0.005, 0.06), 0.18))
    return norm(_render_song(bpm, bars, parts), 0.8)


# --- 8. 環境音 ---

def amb_school():
    # 遠くの校庭のざわめき(ループ)。ゆっくり大きくなったり小さくなったりする
    d = 12.0
    t = t_of(d)
    base = bandpass(noise(d), 250, 1400)
    swell = 0.6 + 0.25 * np.sin(2 * np.pi * t / d * 3) + 0.15 * np.sin(2 * np.pi * t / d * 7 + 1.3)
    # 遠くでボールがはずむ音
    balls = np.zeros(len(t))
    for s in [2.1, 2.7, 6.4, 9.3, 9.8]:
        b = lowpass(thud(200, 150, 0.08, 0.02), 1200) * 0.25
        balls[int(s * SR): int(s * SR) + len(b)] += b
    loop = base * swell + balls
    # ループのつなぎ目をなめらかに(最後と最初を重ねる)
    fade = int(0.5 * SR)
    loop[:fade] = loop[:fade] * np.linspace(0, 1, fade) + loop[-fade:] * np.linspace(1, 0, fade)
    return norm(loop[:-fade], 0.6)


def clock_tick():
    # 時計のカチ・コチ(2秒でループ)
    one = lambda f: bandpass(noise(0.03), f, f * 2.5) * env_exp(0.03, 0.004)
    return norm(mix(at(one(2500), 0.0, 2.0), at(one(1900) * 0.8, 1.0, 2.0)), 0.6)


def curtain():
    # カーテンが風でゆれる、やわらかい音(ときどき鳴らす)
    d = 1.8
    return norm(lowpass(noise(d), 1100) * env_ar(d, 0.7, 0.9) * (0.7 + 0.3 * np.sin(2 * np.pi * 2.3 * t_of(d))), 0.5)


# --- 9. 海辺の舞台 ---

def drop_beach_0():
    # 貝殻「コトッ」: 小さくてかたい、砂の上なので短い
    t = t_of(0.12)
    shell = (np.sin(2 * np.pi * 2300 * t) * 0.6 + np.sin(2 * np.pi * 3400 * t) * 0.4) * np.exp(-t / 0.018)
    sand = bandpass(noise(0.1), 1500, 6000) * env_exp(0.1, 0.03) * 0.5
    return norm(mix(shell, sand, click(0.02, 2000, 6000, 0.004) * 0.4), 0.75)


def drop_beach_1():
    # ビーチボール「ボヨン、ボヨン」: 空気の入ったボールが2回はずむ
    def boing(f, scale):
        d = 0.22
        t = t_of(d)
        f_t = f * (1.0 + 0.25 * np.exp(-t / 0.03))
        ph = 2 * np.pi * np.cumsum(f_t) / SR
        return (np.sin(ph) * np.exp(-t / 0.07) + lowpass(noise(d), 600) * env_exp(d, 0.03) * 0.3) * scale
    return norm(mix(boing(150, 1.0), at(boing(165, 0.55), 0.26), at(boing(175, 0.25), 0.44)), 0.85)


def drop_beach_2():
    # 浮き輪「ボフッ」: ゴムのふくらんだ輪が砂に落ちる、やわらかい低い音
    d = 0.3
    body = thud(130, 80, d, 0.07)
    rub = bandpass(noise(d), 200, 900) * env_exp(d, 0.05) * 0.6
    squeak = tone(glide(600, 450, 0.08), 0.08) * env_exp(0.08, 0.03) * 0.15
    return norm(mix(body, rub, at(squeak, 0.02)), 0.85)


def drop_beach_3():
    # 砂の城「ザザッ」: 重い砂のかたまりが置かれて、少しくずれる
    d = 0.6
    thump = thud(100, 50, 0.3, 0.07)
    pour = lowpass(highpass(noise(d), 700), 5000) * env_ar(d, 0.02, 0.45) * 0.7
    trickle = bandpass(noise(0.35), 2500, 7000) * env_ar(0.35, 0.05, 0.25) * 0.35
    return norm(mix(thump, pour, at(trickle, 0.22)), 0.85)


def drop_beach_4():
    # バナナボート「ボヨォーン」: 大きなゴムボートが砂にドスンと落ちて、ゆれる
    d = 1.0
    t = t_of(d)
    boom = thud(80, 38, d, 0.25)
    wob = np.sin(2 * np.pi * (95 + 12 * np.sin(2 * np.pi * 5.5 * t)) * t) * np.exp(-t / 0.3) * 0.6
    sand = lowpass(noise(d), 1500) * env_exp(d, 0.2) * 0.4
    return norm(mix(boom, wob, sand), 0.9)


def step_sand():
    # 鬼の足音(砂): サクッ。教室より少しやわらかいが、聞こえるように中くらいの高さ
    crunch = bandpass(noise(0.11), 900, 4200) * env_ar(0.11, 0.01, 0.09)
    grain = highpass(noise(0.06), 3000) * env_exp(0.06, 0.015) * 0.35
    body = thud(160, 100, 0.06, 0.02) * 0.4
    return norm(mix(crunch, grain, body), 0.9)


def run_step_sand():
    # 走る足音(砂): ザッ
    return norm(mix(bandpass(noise(0.07), 600, 3500) * env_ar(0.07, 0.005, 0.06), thud(140, 90, 0.05, 0.015) * 0.4), 0.8)


def amb_beach():
    # 波の音(ループ): 寄せては返す、ゆっくりのザザーン。ときどき遠くのカモメ
    d = 16.0
    t = t_of(d)
    base = lowpass(noise(d), 2200)
    # 波は約 5.3 秒ごと(ループの長さで割り切れるように 3 回)
    phase = (t / d * 3.0) % 1.0
    swell = np.where(phase < 0.35, (phase / 0.35) ** 2, np.exp(-(phase - 0.35) / 0.22))
    foam = highpass(noise(d), 2500) * np.clip(swell - 0.5, 0, 1) * 0.6
    under = lowpass(noise(d), 300) * 0.25
    gulls = np.zeros(len(t))
    for s0 in [3.4, 3.9, 11.2]:
        g = voice(glide(1500, 1100, 0.35), 0.35, [(1800, 1.0), (3200, 0.4)], breath=0.05) * env_ar(0.35, 0.05, 0.25) * 0.08
        gulls[int(s0 * SR): int(s0 * SR) + len(g)] += g
    loop = base * (0.15 + 0.85 * swell) * 0.8 + foam + under + gulls
    fade = int(0.5 * SR)
    loop[:fade] = loop[:fade] * np.linspace(0, 1, fade) + loop[-fade:] * np.linspace(1, 0, fade)
    return norm(loop[:-fade], 0.6)


def eraser_pon():
    # 黒板消しでポンポンポン: フェルトでやわらかくたたく音3つ(だんだん小さく)と、粉がふわっと舞う音
    def pat(f0, scale):
        d = 0.14
        body = thud(f0, f0 * 0.6, d, 0.035)
        felt = lowpass(noise(d), 1800) * env_exp(d, 0.02) * 0.7
        return mix(body, felt) * scale
    d = 0.9
    puff = bandpass(noise(d), 1200, 5000) * env_ar(d, 0.15, 0.6) * 0.25
    return norm(mix(at(pat(210, 1.0), 0.0, d), at(pat(230, 0.85), 0.17, d), at(pat(250, 0.7), 0.34, d), at(puff, 0.05, d)), 0.85)


def look_zah():
    # 振り向く瞬間のタメ「ザッ…」: 布がこすれる、ざらっとした短い音が、すっと消える
    d = 0.32
    t = t_of(d)
    scrape = bandpass(noise(d), 900, 5200) * env_ar(d, 0.012, 0.28)
    grit = highpass(noise(d), 4000) * (0.5 + 0.5 * np.sin(2 * np.pi * 38 * t)) * env_ar(d, 0.01, 0.2) * 0.35
    body = thud(150, 90, 0.12, 0.04) * 0.35
    return norm(mix(scrape, grit, body), 0.85)


def found():
    # 当たり「あったー!!」: 短いファンファーレ(タタタ・ターン!)
    notes = [(midi(72), 0.0, 0.08), (midi(76), 0.08, 0.08), (midi(79), 0.16, 0.08), (midi(84), 0.26, 0.34)]
    d = 0.7
    out = np.zeros(int(d * SR))
    for f, st, ln in notes:
        out = out + at(_brass(f, ln + 0.08) * 0.8, st, d)
        out = out + at(bell(f * 2, ln + 0.1, 0.15, 0.6) * 0.25, st, d)
    return norm(out, 0.85)


def gaan():
    # ハズレ「ガーン!」: 低い鐘のような、ガーン…とひびく音
    d = 1.2
    t = t_of(d)
    strike = sum(a * np.sin(2 * np.pi * f * t) * np.exp(-t / dk) for f, a, dk in
                 [(110, 1.0, 0.6), (163, 0.6, 0.45), (233, 0.45, 0.35), (347, 0.3, 0.25), (523, 0.15, 0.18)])
    hit = click(0.03, 400, 2500, 0.01) * 0.6
    return norm(mix(strike, hit, thud(90, 50, 0.4, 0.12) * 0.5), 0.9)


def tonton():
    # 見逃し「トントン」: 肩を後ろから軽く2回たたく(服の上から、ぽすっ・ぽすっ)
    def tap(scale):
        d = 0.12
        return mix(thud(260, 170, d, 0.025), lowpass(noise(d), 2500) * env_exp(d, 0.012) * 0.6) * scale
    return norm(mix(at(tap(1.0), 0.0, 0.55), at(tap(0.85), 0.22, 0.55)), 0.8)


def chiin():
    # 見逃しの放心「チーン」: 間の抜けたラッパが、プワ〜…と下がっていき、最後に小さく「チーン」
    d = 1.6
    out = np.zeros(int(d * SR))
    for k, (f0, f1, st, ln) in enumerate([(466, 440, 0.0, 0.32), (440, 415, 0.34, 0.32), (415, 392, 0.68, 0.32), (392, 330, 1.0, 0.55)]):
        t = t_of(ln)
        f = glide(f0, f1, ln) * (1.0 + 0.012 * np.sin(2 * np.pi * 6.0 * t) * (t / ln))
        horn = lowpass(tone(f, ln, "saw"), 1400) * env_ar(ln, 0.03, 0.12)
        out = out + at(horn * 0.5, st, d)
    out = out + at(bell(midi(84), 0.6, 0.35, 0.6) * 0.25, 1.05, d)
    return norm(out, 0.85)


def vote_don():
    # 投票の発表「ドン!」: 票が一斉に飛ぶ。低く重い、どんっ
    d = 0.45
    return norm(mix(thud(150, 60, d, 0.12), lowpass(noise(d), 700) * env_exp(d, 0.03) * 0.6), 0.9)


def drumroll():
    # ため: 小太鼓のドラムロール(だんだん大きく)
    d = 0.6
    out = np.zeros(int(d * SR))
    k = 0
    tt = 0.0
    while tt < d - 0.05:
        hit = mix(bandpass(noise(0.06), 900, 5000) * env_exp(0.06, 0.02), tone(200, 0.06) * env_exp(0.06, 0.015) * 0.3)
        out = out + at(hit * (0.4 + 0.6 * tt / d) * (1.0 if k % 2 == 0 else 0.8), tt, d)
        tt += 0.035
        k += 1
    return norm(out, 0.75)


def jajaan():
    # 手下の発表「ジャジャーン!」: 短い2つの和音と、のばす和音
    d = 1.1
    out = np.zeros(int(d * SR))
    for st, ln, root in [(0.0, 0.12, 62), (0.16, 0.85, 65)]:
        for k in (0, 4, 7, 12):
            out = out + at(_brass(midi(root + k), ln) * 0.4, st, d)
    out = out + at(lowpass(noise(0.5), 3000) * env_exp(0.5, 0.15) * 0.3, 0.16, d)
    return norm(out, 0.85)


def vote_pon():
    # 点数「ポン」: 軽く高い、ぽんっ
    d = 0.22
    return norm(mix(thud(720, 420, d, 0.05), click(0.03, 1500, 5000, 0.006) * 0.4), 0.8)


def title_pon():
    # 称号が出る「ポン!」: 明るい和音のベルと、キラッ
    d = 0.7
    out = np.zeros(int(d * SR))
    out = out + at(thud(520, 380, 0.18, 0.05) * 0.5, 0.0, d)
    for k, m in enumerate((79, 83, 86, 91)):
        out = out + at(bell(midi(m), 0.5, 0.2, 0.5) * 0.28, 0.02 + k * 0.035, d)
    return norm(out, 0.8)


# --- 夜の教室 ---

def thunder():
    # 雷: 「ピシャッ」と鋭い音のあと、遠くで「ゴロゴロ…」(怖くなりすぎないように、短めでやわらかく)
    d = 2.6
    t = t_of(d)
    crack = highpass(noise(0.25), 1500) * env_exp(0.25, 0.05) * 0.7
    rumble = lowpass(noise(d), 160)
    wobble = 0.55 + 0.45 * np.sin(2 * np.pi * 2.3 * t) * np.sin(2 * np.pi * 0.7 * t + 0.5)
    rumble = rumble * wobble * env_ar(d, 0.15, 1.8)
    return norm(mix(crack, at(rumble * 1.2, 0.08, d)), 0.8)


def amb_night():
    # 夜の教室の環境音(ループ): 窓の外の虫の声(リーリー)と、ごく小さな風
    d = 12.0
    t = t_of(d)
    out = lowpass(noise(d), 500) * 0.15
    for f0, rate, phase, vol in [(4200, 18.0, 0.0, 0.18), (4700, 21.0, 1.7, 0.12), (3900, 16.0, 3.1, 0.1)]:
        chirp = np.sin(2 * np.pi * f0 * t)
        trill = (np.sin(2 * np.pi * rate * t + phase) > 0.2).astype(float)
        swell = (np.sin(2 * np.pi * t / (2.5 + phase) + phase) > -0.1).astype(float)
        out = out + lowpass(chirp * trill * swell, 6000) * vol
    fade = int(0.5 * SR)
    out[:fade] = out[:fade] * np.linspace(0, 1, fade) + out[-fade:] * np.linspace(1, 0, fade)
    return norm(out[:-fade], 0.5)


def drop_night_0():
    # ハンカチ: ほかの舞台と同じ「ふわっ」
    return drop_0()


def drop_night_1():
    # 懐中電灯「コトッ、コロコロ」: プラスチックの筒が床に当たって、少し転がる
    hit = mix(thud(420, 260, 0.1, 0.025), click(0.03, 1800, 6000, 0.006) * 0.6)
    roll = bandpass(noise(0.35), 900, 3000) * env_ar(0.35, 0.02, 0.3) * 0.25
    return norm(mix(hit, at(roll, 0.08)), 0.85)


def drop_night_2():
    # メトロノーム「ゴトッ」: 木の箱が床に置かれる音と、中の振り子がカチャッ
    body = thud(170, 95, 0.25, 0.06)
    wood = bandpass(noise(0.06), 600, 2200) * env_exp(0.06, 0.015) * 0.6
    tick = click(0.03, 2500, 7000, 0.005) * 0.4
    return norm(mix(body, wood, at(tick, 0.07)), 0.85)


def drop_night_3():
    # モナリザ(額縁)「ゴトン」: 重い額縁が床に立てかけられる、低い木の音
    body = thud(105, 50, 0.45, 0.12)
    t = t_of(0.3)
    frame = (np.sin(2 * np.pi * 190 * t) * 0.6 + np.sin(2 * np.pi * 410 * t) * 0.3) * np.exp(-t / 0.07)
    return norm(mix(body, frame, click(0.04, 700, 2600, 0.01) * 0.5), 0.9)


def drop_night_4():
    # ガイコツ「ガシャーン!」: 骨がバラバラに崩れる、カラカラした軽い木の音がたくさん
    d = 1.0
    out = mix(thud(140, 70, 0.3, 0.07) * 0.8)
    rng = np.random.default_rng(7)
    for k in range(14):
        st = 0.02 + rng.random() * 0.6 * (k / 14.0 + 0.2)
        f = 700 + rng.random() * 1500
        tt = t_of(0.12)
        clack = (np.sin(2 * np.pi * f * tt) + 0.5 * np.sin(2 * np.pi * f * 2.3 * tt)) * np.exp(-tt / 0.025)
        out = mix(out, at(clack * (0.5 + 0.5 * rng.random()) * (1.0 - k / 20.0), st, d))
    return norm(out, 0.9)


def metronome_tick():
    # メトロノーム「カチ」: 小さく乾いた音(床で鳴り続けるので、とても短く)
    tt = t_of(0.05)
    return norm(mix(click(0.05, 2500, 7000, 0.004), np.sin(2 * np.pi * 1800 * tt) * np.exp(-tt / 0.008) * 0.4), 0.8)


def flash_pasha():
    # カメラのフラッシュ「パシャッ」: シャッターのカシャッと、フラッシュのピュイーン
    d = 0.6
    shutter = mix(click(0.04, 2000, 8000, 0.006), at(click(0.05, 1500, 6000, 0.01) * 0.8, 0.06))
    whine = tone(glide(2400, 5200, 0.4, 0.6), 0.4) * env_ar(0.4, 0.05, 0.3) * 0.15
    return norm(mix(shutter, at(whine, 0.08, d)), 0.85)


# --- 夜の教室: ちょっと怖い(でもかわいい)曲 ---

def _celesta(freq, d):
    # チェレスタ(オルゴールのような、キラキラした鈴の音)
    return bell(freq, min(d + 0.4, 1.2), 0.5, 0.8)


def _theremin(f0, f1, d):
    # テルミン(おばけの「ひゅ〜」): すべる高さと、ゆったり大きなゆれ
    t = t_of(d)
    f = glide(f0, f1, d, 0.7) * (1.0 + 0.02 * np.sin(2 * np.pi * 5.5 * t))
    w = tone(f, d) + 0.25 * tone(f * 2.0, d)
    return w * env_ar(d, 0.2, 0.4) * 0.6


def _snap(d):
    # 指パッチン
    dd = min(d, 0.08)
    return mix(click(dd, 1800, 6000, 0.008), thud(900, 600, dd, 0.01) * 0.3)


def _bgm_night(level):
    # 夜の教室のラウンド中: ニ短調の、ぬき足さし足のちょっと怖い曲(怖すぎない、お化け屋敷のかわいい感じ)。
    # はじいたベースが半音ずつ動き、チェレスタがあやしいメロディ(半音のうごき)。2ラウンド目からテルミンの「ひゅ〜」、
    # 最後のラウンドは指パッチンと低い太鼓。ラウンドが進むほど少し速くなる。鬼との距離では変えない
    bpm = [92, 96, 102][level - 1]
    bars = 8
    # (ベースの音の並び: 1小節4つ)
    bass = [[50, 57, 50, 57], [46, 53, 46, 53], [43, 50, 44, 50], [45, 52, 49, 52],
            [50, 57, 50, 57], [46, 53, 47, 53], [43, 50, 45, 49], [50, 45, 50, 0]]
    melody = [74, 0, 77, 0, 81, 0, 80, 81, 82, 0, 81, 0, 77, 0, 0, 0,
              79, 0, 77, 0, 76, 0, 73, 0, 74, 76, 77, 76, 74, 0, 0, 0]
    parts = []
    for b in range(bars):
        for k, n in enumerate(bass[b]):
            if n:
                parts.append((b * 4 + k, 0.45, lambda d, n=n: pluck(midi(n - 12), d, 0.16, 0.3), 0.42))
        if level >= 2 and b % 2 == 0:
            # テルミンの「ひゅ〜」(2小節に1回、高いところからすべり下りる)
            hi = [86, 84, 86, 81][(b // 2) % 4]
            parts.append((b * 4 + 0.5, 3.0, lambda d, hi=hi: _theremin(midi(hi), midi(hi - 5), d), 0.1))
        if level >= 3:
            for k in [1, 3]:
                parts.append((b * 4 + k, 0.2, _snap, 0.22))
            parts.append((b * 4, 0.4, lambda d: thud(95, 50, min(d, 0.4), 0.12), 0.3))
    for i, n in enumerate(melody):
        if n:
            parts.append((i * 1.0, 0.5, lambda d, n=n: _celesta(midi(n), d), 0.2))
    return norm(_render_song(bpm, bars, parts), 0.75)


def bgm_night_1():
    return _bgm_night(1)


def bgm_night_2():
    return _bgm_night(2)


def bgm_night_3():
    return _bgm_night(3)


SOUNDS = {
    "drop_0": drop_0, "drop_1": drop_1, "drop_2": drop_2, "drop_3": drop_3, "drop_4": drop_4,
    "step": step, "run_step": run_step,
    "look": look, "oops": oops, "trudge": trudge, "pickup": pickup,
    "fall": fall, "banana": banana, "lap": lap, "touch": touch, "sit": sit,
    "stamp_dropped": stamp_dropped, "stamp_safe": stamp_safe, "stamp_trust": stamp_trust,
    "power_off": power_off, "power_on": power_on,
    "chime": chime, "reveal": reveal, "win": win, "lose": lose, "match_end": match_end, "ui_click": ui_click,
    "bgm_lobby": bgm_lobby, "bgm_round_1": bgm_round_1, "bgm_round_2": bgm_round_2, "bgm_round_3": bgm_round_3,
    "bgm_chase": bgm_chase,
    "amb_school": amb_school, "clock_tick": clock_tick, "curtain": curtain,
    "drop_beach_0": drop_beach_0, "drop_beach_1": drop_beach_1, "drop_beach_2": drop_beach_2,
    "drop_beach_3": drop_beach_3, "drop_beach_4": drop_beach_4,
    "step_sand": step_sand, "run_step_sand": run_step_sand, "amb_beach": amb_beach,
    "eraser_pon": eraser_pon,
    "beach_start": beach_start,
    "bgm_beach_1": bgm_beach_1, "bgm_beach_2": bgm_beach_2, "bgm_beach_3": bgm_beach_3,
    "bgm_school_1": bgm_school_1, "bgm_school_2": bgm_school_2, "bgm_school_3": bgm_school_3,
    "look_zah": look_zah, "found": found, "gaan": gaan, "tonton": tonton, "chiin": chiin,
    "thunder": thunder, "amb_night": amb_night,
    "bgm_night_1": bgm_night_1, "bgm_night_2": bgm_night_2, "bgm_night_3": bgm_night_3,
    "drop_night_0": drop_night_0, "drop_night_1": drop_night_1, "drop_night_2": drop_night_2,
    "drop_night_3": drop_night_3, "drop_night_4": drop_night_4, "metronome_tick": metronome_tick,
    "flash_pasha": flash_pasha,
    "vote_don": vote_don, "drumroll": drumroll, "jajaan": jajaan, "vote_pon": vote_pon,
    "title_pon": title_pon,
    "bgm_ending": bgm_ending, "bgm_photo": bgm_photo,
    "shh": shh, "wind_gust": wind_gust, "gull": gull,
    "water_pyuu": water_pyuu, "zazaa": zazaa, "bashaa": bashaa,
    "heartbeat": heartbeat,
    "heartbeat_a": heartbeat_a, "heartbeat_b": heartbeat_b, "heartbeat_c": heartbeat_c,
    "heartbeat_d": heartbeat_d, "heartbeat_e": heartbeat_e,
    "sigh": sigh,
    "amano_flip": amano_flip, "amano_jump": amano_jump,
    "prank_erase": prank_erase, "prank_write": prank_write, "prank_laugh": prank_laugh,
}


def write(name, x):
    x = np.clip(x, -1.0, 1.0)
    data = (x * 32767).astype(np.int16)
    with tempfile.TemporaryDirectory() as tmp:
        wav_path = os.path.join(tmp, name + ".wav")
        with wave.open(wav_path, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(data.tobytes())
        if name.startswith("bgm") or name.startswith("amb"):
            # BGM・環境音は長いので OGG(小さい)
            subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav_path, "-c:a", "libvorbis", "-q:a", "3",
                            os.path.join(OUT, name + ".ogg")], check=True)
        else:
            # 短い効果音は圧縮しない WAV(22050Hz)。鳴らすたびに OGG をほどく計算がいらないので、スマホで軽い
            subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav_path, "-ar", "22050", "-c:a", "pcm_s16le",
                            os.path.join(OUT, name + ".wav")], check=True)


def clarify_drop(x):
    """落とし物の音を、BGM に埋もれにくくする(大きさの山はそのまま):
    BGM とかぶりにくい高め(2〜5kHz)を少し足し、はじまりに短い「カッ」をつけて立ち上がりをはっきりさせる"""
    peak = np.max(np.abs(x)) if len(x) else 0.0
    if peak <= 0.0:
        return x
    hi = bandpass(x, 1800, 5000) * 0.9
    tick = bandpass(noise(0.014), 2500, 6000) * env_exp(0.014, 0.003, 0.0005) * 0.45 * peak
    y = mix(x + hi, tick)
    return y * (peak / np.max(np.abs(y)))


def main():
    os.makedirs(OUT, exist_ok=True)
    names = sys.argv[1:] or list(SOUNDS.keys())
    for name in names:
        x = SOUNDS[name]()
        if name.startswith("drop_"):
            x = clarify_drop(x)
        write(name, x)
        print("%-14s %5.2f s" % (name, len(x) / SR))


if __name__ == "__main__":
    main()

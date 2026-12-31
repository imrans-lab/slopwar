"""Synthesizes the game's sound effects into the folder given as the argument. Nothing is sampled."""
import sys
import wave
from pathlib import Path

import numpy as np
from scipy.signal import butter, sosfilt

RATE = 48000
OUT = Path(sys.argv[1])
DICE = np.random.default_rng(1985)


def clock(seconds: float) -> np.ndarray:
    return np.arange(int(seconds * RATE)) / RATE


def tone(freq: np.ndarray) -> np.ndarray:
    return np.sin(2 * np.pi * np.cumsum(freq) / RATE)


def noise(n: int, low: float, high: float) -> np.ndarray:
    out = sosfilt(butter(2, [low, high], "band", fs=RATE, output="sos"), DICE.standard_normal(n))
    return out / np.abs(out).max()


def echo(sound: np.ndarray, gap: float, amount: float, times: int) -> np.ndarray:
    """Adds fading repeats, as if heard inside a ship."""
    step = int(gap * RATE)
    out = np.pad(sound, (0, step * times))
    for i in range(1, times + 1):
        out[i * step:i * step + len(sound)] += sound * amount ** i
    return out


def whoop(low: float, seconds: float) -> np.ndarray:
    """A smooth upward slide. Music steps between notes, so a slide reads as a warning."""
    t = clock(seconds)
    part = t / seconds
    f = low * 2 ** (1.1 * part ** 1.4)
    return (tone(f) + .22 * tone(2 * f) + .10 * tone(f * 1.006)) * np.sin(np.pi * part ** .75) ** 1.2


def save(name: str, sound: np.ndarray, level: float, *, loop: bool = False) -> None:
    ends = 1 if loop else np.minimum(1, np.minimum(np.arange(len(sound)), np.arange(len(sound))[::-1]) / 150)
    sound = np.tanh(sound / np.abs(sound).max() * 1.4) * ends
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((sound / np.abs(sound).max() * level * 32767).astype("<i2").tobytes())


def main() -> None:
    t = clock(.55)  # A steady buzzing ray that lasts as long as the beam does.
    f = 620 + 500 * np.exp(-t * 30) + 14 * np.sin(2 * np.pi * 38 * t)
    save("beam", (tone(f) + .6 * tone(f * 1.505) + .5 * tone(f * .5) + .12 * noise(len(t), 2000, 9000))
         * np.minimum(1, (.55 - t) / .12), .5)
    # A soft double sweep over a short thump. Clears before the next tap at eight per second.
    t = clock(.12)
    f = 175 + 725 * np.exp(-t * 44)
    body = tone(82 + 126 * np.exp(-t * 52))
    spark = tone(f) + .24 * tone(f * 1.39)
    save("torpedo", .8 * body * np.exp(-34 * t) + spark * np.exp(-43 * t), .32)
    DICE.standard_normal(int(1.1 * RATE))  # Keep the noise sequence of the other sounds after retiring the rocket hiss.
    t = clock(.6)  # Energy splashing over a shield: a glassy crackle above the music, a thud below.
    save("hit", .8 * tone(320 + 700 * np.exp(-t * 11)) * np.exp(-t * 7) + 1.5 * noise(len(t), 2200, 9000) * np.exp(-t * 11)
         + .7 * tone(2900 + 500 * np.exp(-t * 20)) * np.exp(-t * 13) + .6 * tone(80 + 0 * t) * np.exp(-t * 9), .75)
    t = clock(.7)  # Rising rip, cut off as the window snaps shut.
    f = 90 * np.exp(t * 5.2)
    save("jump_out", (tone(f) + .6 * tone(f * 1.5)) * np.where(t < .42, (t / .42) ** .6, np.exp(-(t - .42) * 22))
         + .8 * noise(len(t), 200, 2400) * np.exp(-((t - .42) / .07) ** 2) + tone(48 + 0 * t) * (t > .42) * np.exp(-(t - .42) * 9), .7)
    t = clock(1.0)  # The same sweep falling back into normal space.
    f = 70 + 1100 * np.exp(-t * 5.5)
    save("jump_in", (tone(f) + .5 * tone(f * 1.5)) * np.minimum(1, t / .08) * np.exp(-t * 2.8)
         + .3 * noise(len(t), 300, 3000) * np.exp(-t * 5), .6)
    # The music is strongest below 500 Hz, so the alarms sit above it. Ship A is higher than ship B.
    for name, low in (("alarm_a", 1150.0), ("alarm_b", 820.0)):
        pair = np.concatenate([whoop(low, .24), np.zeros(int(.07 * RATE)), whoop(low, .24)])
        save(name, echo(pair, .11, .3, 3), .34)
        fast = np.concatenate([whoop(low * 1.12, .13), np.zeros(int(.03 * RATE))] * 3)
        save(name + "_urgent", echo(fast, .09, .25, 2), .42)
    for name, depth in (("explode_a", 1.25), ("explode_b", 1.0)):
        t = clock(3.0)
        rumble = noise(len(t), 28, 260) * np.exp(-t * 1.5) * 1.3
        crack = 1.5 * noise(len(t), 900, 9000) * (np.exp(-t * 6) + .22 * np.exp(-t * 1.6))
        save(name, rumble + crack + 1.1 * tone(depth * (38 + 95 * np.exp(-t * 6))) * np.exp(-t * 2.2), .95)
    t = clock(4.0)  # A note sinking toward stillness, like the ship's light and clock.
    f = 420 * np.exp(-t * .85) + 22
    save("horizon", (tone(f) + .6 * tone(f * 1.007) + .5 * tone(f * .5)) * (.75 + .25 * np.sin(2 * np.pi * np.cumsum(9 * np.exp(-t * .8)) / RATE))
         * np.minimum(1, t / .1) * np.exp(-t * .55), .75)
    # A little hollow drop as a torpedo crosses the horizon.
    t = clock(.24)
    f = 63 + 480 * np.exp(-t * 16)
    save("swallow", (tone(f) + .3 * tone(1.08 * f)) * np.minimum(t / .014, 1) * np.exp(-16 * t), .095)
    # A tiny pitched flick with the soft body of a plucked seed pod.
    t = clock(.095)
    sweep = 350 + 470 * np.exp(-t * 62)
    seed = .62 * tone(sweep) + .25 * tone(sweep * 1.84) + .48 * tone(170 + 90 * np.exp(-t * 55))
    save("seed", seed * np.minimum(t / .004, 1) * np.exp(-t * 43), .23)
    # Integer cycles across the whole buffer keep its join continuous.
    t = clock(1.0)
    carrier = 2 * np.pi * 176 * t + .65 * np.sin(2 * np.pi * 9 * t)
    hum = np.sin(carrier) + .31 * np.sin(2 * carrier) + .19 * np.sin(2 * np.pi * 363 * t)
    save("vine", hum * (.87 + .13 * np.cos(2 * np.pi * 4 * t)), .14, loop=True)

    t = clock(1.8)
    sweep = 33 + 174 * np.exp(-t * 4.1)
    save("story_jump", (tone(sweep) + .35 * tone(2.01 * sweep) + noise(len(t), 40, 450))
         * np.minimum(t / .12, 1) * np.exp(-2.1 * t), .62)
    t = clock(.28)
    save("story_contact", (tone(880 + 410 * t) + .3 * tone(1680 + 500 * t))
         * np.sin(np.pi * t / .28) ** 2, .25)
    t = clock(.14)
    for name, sweep in (("story_comm_open", 510 + 2900 * t), ("story_comm_close", 930 - 2900 * t)):
        save(name, (.8 * tone(sweep) + .2 * tone(2.03 * sweep)) * np.exp(-22 * t), .21)
    t = clock(.36)
    save("story_eject", (tone(110 + 190 * np.exp(-t * 17)) + .45 * noise(len(t), 370, 2200))
         * np.minimum(t / .006, 1) * np.exp(-16 * t), .40)

    t = clock(1.1)
    motor = tone(71 + 48 * t) + .32 * tone(148 + 102 * t)
    grit = noise(len(t), 110, 2100) * (.62 + .38 * np.cos(2 * np.pi * 19 * t))
    save("story_drill", (motor + .8 * grit) * np.minimum(t / .09, 1) * np.minimum((1.1 - t) / .18, 1), .35)
    t = clock(.42)
    wet = tone(56 + 150 * np.exp(-t * 13)) + .48 * noise(len(t), 95, 680)
    save("story_squelch", wet * np.minimum(t / .025, 1) * np.exp(-t * 11), .35)

    t = clock(1.0)
    hum = tone(np.full(len(t), 61)) + .29 * tone(np.full(len(t), 123)) + .13 * tone(np.full(len(t), 184))
    save("story_tractor", hum * (.90 + .10 * np.cos(2 * np.pi * 3 * t)), .24, loop=True)

main()

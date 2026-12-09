# Genera la banda sonora desoladora y adaptativa de Zombivors en sonidos/*.wav.
# Todas las piezas comparten tonalidad (Re menor / Re frigio) para que los fundidos
# cruzados y los acentos (sorpresa y salida de persecución) encajen sin choques.
# La reverberación es circular (con módulo) en los bucles: t = 0 y t = final empalman
# sin cortes ni chasquidos.
#
# Uso: python herramientas/generar_musica.py
import array
import math
import os
import random
import wave

SR = 16000  # Suficiente para atmósferas oscuras filtradas y muy ligero para Web/Windows.
TAU = math.tau
OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "sonidos")


def midi_hz(m: float) -> float:
    return 440.0 * (2.0 ** ((m - 69.0) / 12.0))


def guardar_wav(nombre: str, buf: list[float], pico: float = 0.86) -> None:
    ruta = os.path.join(OUT_DIR, nombre)
    max_v = max((abs(x) for x in buf), default=1.0)
    esc = (pico / max_v) if max_v > 1e-6 else 1.0
    pcm = array.array("h", (max(-32767, min(32767, int(x * esc * 32767.0))) for x in buf))
    with wave.open(ruta, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())
    kb = os.path.getsize(ruta) / 1024.0
    print(f"[WAV] {nombre}: {len(buf) / SR:.1f} s ({kb:.1f} KB)", flush=True)


def paso_bajo(buf: list[float], corte_hz: float, bucle: bool = True) -> list[float]:
    alpha = 1.0 - math.exp(-TAU * corte_hz / SR)
    n = len(buf)
    y = 0.0
    if bucle:
        for i in range(n - min(n, SR // 2), n):
            y += (buf[i] - y) * alpha
    out = [0.0] * n
    for i, x in enumerate(buf):
        y += (x - y) * alpha
        out[i] = y
    return out


def reverb_suave(buf: list[float], mezcla: float, bucle: bool = True) -> list[float]:
    n = len(buf)
    taps = [
        (int(0.089 * SR), 0.42),
        (int(0.149 * SR), 0.34),
        (int(0.233 * SR), 0.27),
        (int(0.359 * SR), 0.21),
        (int(0.521 * SR), 0.16),
        (int(0.739 * SR), 0.12),
        (int(1.031 * SR), 0.08),
    ]
    humedo = [0.0] * n
    for d, g in taps:
        if bucle:
            for i in range(n):
                humedo[i] += buf[(i - d) % n] * g
        else:
            for i in range(d, n):
                humedo[i] += buf[i - d] * g
    humedo = paso_bajo(humedo, 1450.0, bucle=bucle)
    seco = 1.0 - mezcla * 0.45
    return [buf[i] * seco + humedo[i] * mezcla for i in range(n)]


def agregar_piano_fieltro(buf: list[float], inicio: float, midi: float, dur: float, amp: float, bucle: bool = True) -> None:
    """Nota frágil de piano vertical con fieltro y ligera desafinación melancólica."""
    n = len(buf)
    f0 = midi_hz(midi)
    i0 = int(inicio * SR)
    largo = int(dur * SR)
    ataque = max(1, int(0.022 * SR))
    cola = max(1, int(0.18 * SR))
    inv_sr = 1.0 / SR
    for k in range(largo):
        t = k * inv_sr
        env = (k / ataque) if k < ataque else math.exp(-t * (2.2 / max(dur * 0.48, 0.35)))
        if k > largo - cola:
            env *= (largo - k) / cola
        # Suave vaivén de cinta vieja.
        wobble = 1.0 + 0.0018 * math.sin(TAU * 0.45 * t)
        f = f0 * wobble
        s = (
            math.sin(TAU * f * t) * 0.68
            + math.sin(TAU * (f * 1.0016) * t + 0.4) * 0.22
            + math.sin(TAU * (f * 2.001) * t) * 0.19 * math.exp(-t * 2.6)
            + math.sin(TAU * (f * 3.004) * t) * 0.06 * math.exp(-t * 5.0)
        )
        idx = i0 + k
        if bucle:
            buf[idx % n] += s * env * amp
        elif 0 <= idx < n:
            buf[idx] += s * env * amp


def agregar_cuerda(buf: list[float], inicio: float, midi: float, dur: float, amp: float,
                   ataque_s: float = 1.1, brillo: float = 0.28, bucle: bool = True) -> None:
    """Nota sostenida tipo chelo/pad oscuro con armónicos tibios y entrada lenta."""
    n = len(buf)
    f0 = midi_hz(midi)
    i0 = int(inicio * SR)
    largo = int(dur * SR)
    inv_sr = 1.0 / SR
    rel_s = min(ataque_s * 1.15, dur * 0.45)
    for k in range(largo):
        t = k * inv_sr
        a = min(1.0, t / max(ataque_s, 0.02))
        r = min(1.0, (dur - t) / max(rel_s, 0.02))
        env = 0.5 - 0.5 * math.cos(math.pi * min(a, r))
        vib = 1.0 + 0.0032 * math.sin(TAU * 0.35 * t + midi)
        p1 = TAU * f0 * vib * t
        p2 = TAU * f0 * 0.9968 * t + 1.1
        s = (
            math.sin(p1) * 0.55
            + math.sin(p2) * 0.35
            + math.sin(2.0 * p1) * (0.24 * brillo)
            + math.sin(3.0 * p1) * (0.14 * brillo)
            + math.sin(4.0 * p2) * (0.06 * brillo)
        )
        idx = i0 + k
        if bucle:
            buf[idx % n] += s * env * amp
        elif 0 <= idx < n:
            buf[idx] += s * env * amp


def agregar_aire(buf: list[float], amp: float, semilla: int, corte: float = 340.0, bucle: bool = True) -> None:
    rng = random.Random(semilla)
    n = len(buf)
    ruido = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    ruido = paso_bajo(paso_bajo(ruido, corte, bucle=bucle), corte * 0.85, bucle=bucle)
    for i in range(n):
        t = i / SR
        mod = 0.65 + 0.35 * math.sin(TAU * (t / (n / SR)) * 2.0)
        buf[i] += ruido[i] * amp * mod


def agregar_golpe_sordo(buf: list[float], inicio: float, f_ini: float, f_fin: float,
                        dur: float, amp: float, clic: float = 0.12, bucle: bool = True, rng=None) -> None:
    n = len(buf)
    i0 = int(inicio * SR)
    largo = int(dur * SR)
    fase = 0.0
    inv_sr = 1.0 / SR
    for k in range(largo):
        t = k * inv_sr
        frac = t / dur
        hz = f_ini + (f_fin - f_ini) * (1.0 - (1.0 - frac) ** 2.0)
        fase += TAU * hz * inv_sr
        env = min(1.0, t / 0.008) * math.exp(-t * (5.2 / dur))
        s = math.sin(fase) * 0.78 + math.sin(fase * 2.0) * 0.22
        if clic > 0.0 and rng is not None and t < 0.045:
            s += rng.uniform(-1.0, 1.0) * math.exp(-t * 95.0) * clic
        idx = i0 + k
        if bucle:
            buf[idx % n] += s * env * amp
        elif 0 <= idx < n:
            buf[idx] += s * env * amp


def hacer_menu() -> None:
    """24 s desoladores en Re menor para menú principal y menú de pausa."""
    dur = 24.0
    buf = [0.0] * int(dur * SR)
    agregar_aire(buf, 0.08, semilla=11, corte=280.0, bucle=True)

    # Colchón de chelos graves: Dm -> Bb -> Gm -> A(sin 3ra / sus4)
    acordes = [
        (0.0, 6.8, [38, 45, 53]),   # D2, A2, F3
        (6.0, 6.8, [34, 41, 50]),   # Bb1, F2, D3
        (12.0, 6.8, [31, 43, 50]),  # G1, G2, D3
        (18.0, 6.8, [33, 45, 52]),  # A1, A2, E3
    ]
    for ini, l, notas in acordes:
        for idx, m in enumerate(notas):
            agregar_cuerda(buf, ini, m, l, 0.20 if idx == 0 else 0.10, ataque_s=1.9, brillo=0.38, bucle=True)

    # Melodía lenta, rota y solitaria de piano vertical con fieltro.
    melodia = [
        (0.5, 62, 3.8, 0.28),   # D4
        (2.4, 65, 3.4, 0.23),   # F4
        (4.1, 64, 3.6, 0.21),   # E4
        (6.6, 62, 4.0, 0.26),   # D4
        (9.2, 57, 4.2, 0.22),   # A3
        (11.1, 58, 3.0, 0.18),  # Bb3
        (12.8, 67, 4.0, 0.24),  # G4 (clímax frágil)
        (14.9, 65, 3.4, 0.22),  # F4
        (16.6, 62, 3.6, 0.20),  # D4
        (18.7, 64, 4.2, 0.25),  # E4
        (21.4, 57, 4.0, 0.19),  # A3
        # Bajo suave en piano marcando el vacío
        (0.0, 50, 4.5, 0.14),
        (6.0, 46, 4.5, 0.13),
        (12.0, 43, 4.5, 0.13),
        (18.0, 45, 4.5, 0.13),
    ]
    for ini, m, l, a in melodia:
        agregar_piano_fieltro(buf, ini, m, l, a, bucle=True)

    buf = reverb_suave(buf, 0.56, bucle=True)
    buf = paso_bajo(buf, 2100.0, bucle=True)
    guardar_wav("musica_menu.wav", buf, pico=0.82)


def hacer_calma() -> None:
    """24 s ultra tenues y vacíos en Re menor: atmósfera de oficina abandonada."""
    dur = 24.0
    buf = [0.0] * int(dur * SR)
    agregar_aire(buf, 0.14, semilla=22, corte=240.0, bucle=True)

    agregar_cuerda(buf, 0.0, 38, 13.5, 0.24, ataque_s=3.4, brillo=0.18, bucle=True)   # D2
    agregar_cuerda(buf, 11.0, 38, 14.0, 0.22, ataque_s=3.6, brillo=0.16, bucle=True)  # D2
    agregar_cuerda(buf, 2.0, 45, 11.0, 0.12, ataque_s=3.2, brillo=0.20, bucle=True)   # A2
    agregar_cuerda(buf, 13.5, 41, 10.5, 0.11, ataque_s=3.2, brillo=0.18, bucle=True)  # F2
    agregar_cuerda(buf, 7.5, 52, 8.5, 0.06, ataque_s=2.8, brillo=0.15, bucle=True)    # E3 susurro lejano

    # Apenas 4 gotas de piano muy distantes para no fatigar nunca.
    notas = [
        (3.2, 62, 4.6, 0.15),
        (9.8, 65, 4.8, 0.12),
        (16.4, 60, 4.6, 0.11),
        (20.6, 57, 4.8, 0.13),
    ]
    for ini, m, l, a in notas:
        agregar_piano_fieltro(buf, ini, m, l, a, bucle=True)

    buf = reverb_suave(buf, 0.68, bucle=True)
    buf = paso_bajo(buf, 1350.0, bucle=True)
    guardar_wav("musica_calma.wav", buf, pico=0.78)


def hacer_tension() -> None:
    """16 s de inquietud contenida en Re frigio (sospecha / guardia cerca / cierre)."""
    dur = 16.0
    buf = [0.0] * int(dur * SR)
    rng = random.Random(33)
    agregar_aire(buf, 0.11, semilla=34, corte=420.0, bucle=True)

    # Fricción oscura D2 + Eb2/Eb3 muy sutil.
    agregar_cuerda(buf, 0.0, 38, 16.0, 0.24, ataque_s=1.8, brillo=0.52, bucle=True)
    agregar_cuerda(buf, 4.0, 51, 6.2, 0.09, ataque_s=2.0, brillo=0.45, bucle=True)   # Eb3
    agregar_cuerda(buf, 10.2, 58, 5.5, 0.07, ataque_s=1.8, brillo=0.35, bucle=True)  # Bb3
    agregar_cuerda(buf, 1.0, 57, 7.0, 0.07, ataque_s=2.2, brillo=0.30, bucle=True)   # A3
    # Pulso grave lento tipo reloj enfermo cada 1.0 s.
    for s in range(16):
        fuerte = 0.22 if s % 2 == 0 else 0.11
        agregar_golpe_sordo(buf, float(s), 68.0, 42.0, 0.42, fuerte, clic=0.14, bucle=True, rng=rng)

    # Pizcas tensas de piano en registro medio-bajo (D - Eb - A).
    for ini, m in [(2.0, 50), (3.5, 51), (7.5, 57), (11.0, 51), (12.5, 50), (14.5, 45)]:
        agregar_piano_fieltro(buf, ini, m, 2.2, 0.14, bucle=True)

    buf = reverb_suave(buf, 0.48, bucle=True)
    buf = paso_bajo(buf, 1550.0, bucle=True)
    guardar_wav("musica_tension.wav", buf, pico=0.84)


def hacer_persecucion() -> None:
    """12 s (120 BPM) de persecución tensa y sobria en Re frigio (sin saturar SFX)."""
    dur = 12.0
    paso = 0.25  # semicorchea lenta / corchea a 120 BPM (48 pasos exactos en 12 s)
    buf = [0.0] * int(dur * SR)
    rng = random.Random(44)

    # Drone oscuro raspado de fondo.
    agregar_cuerda(buf, 0.0, 38, 12.0, 0.20, ataque_s=0.6, brillo=0.95, bucle=True)
    agregar_cuerda(buf, 6.0, 39, 6.0, 0.12, ataque_s=0.9, brillo=0.80, bucle=True)  # Eb2

    patron = [38, 38, 41, 39, 38, 38, 45, 41, 38, 38, 46, 45, 39, 39, 41, 37]
    for i in range(48):
        t = i * paso
        m = patron[i % len(patron)]
        acento = 0.26 if i % 4 == 0 else (0.18 if i % 2 == 0 else 0.11)
        agregar_cuerda(buf, t, m, 0.29, acento, ataque_s=0.035, brillo=1.15, bucle=True)
        if i % 4 == 0:
            agregar_golpe_sordo(buf, t, 88.0, 44.0, 0.30, 0.36, clic=0.26, bucle=True, rng=rng)
        elif i % 4 == 2:
            agregar_golpe_sordo(buf, t, 125.0, 72.0, 0.16, 0.16, clic=0.35, bucle=True, rng=rng)
        if i % 8 == 0:
            nota_alta = 63 if (i // 8) % 2 == 1 else 62  # Eb4 / D4
            agregar_piano_fieltro(buf, t, nota_alta, 1.3, 0.13, bucle=True)

    buf = reverb_suave(buf, 0.34, bucle=True)
    buf = paso_bajo(buf, 1850.0, bucle=True)
    guardar_wav("musica_persecucion.wav", buf, pico=0.86)


def hacer_sorpresa() -> None:
    """2.8 s de acento oscuro y contenido cuando un humano te descubre o llega el cazador."""
    dur = 2.8
    buf = [0.0] * int(dur * SR)
    rng = random.Random(55)
    agregar_golpe_sordo(buf, 0.0, 108.0, 36.0, 0.95, 0.62, clic=0.32, bucle=False, rng=rng)
    # Disonancia breve frigia (D3 + Eb4 + A4) con ataque veloz y cola fría.
    agregar_cuerda(buf, 0.0, 50, 2.2, 0.26, ataque_s=0.04, brillo=1.1, bucle=False)
    agregar_cuerda(buf, 0.02, 63, 2.0, 0.19, ataque_s=0.05, brillo=0.95, bucle=False)
    agregar_cuerda(buf, 0.04, 69, 1.8, 0.14, ataque_s=0.06, brillo=0.85, bucle=False)
    buf = reverb_suave(buf, 0.54, bucle=False)
    buf = paso_bajo(buf, 2200.0, bucle=False)
    # Desvanecimiento limpio al final.
    cola = int(0.45 * SR)
    n = len(buf)
    for k in range(cola):
        buf[n - cola + k] *= (cola - k) / cola
    guardar_wav("stinger_sorpresa.wav", buf, pico=0.84)


def hacer_alivio() -> None:
    """4.2 s de exhalación melancólica al escapar de una persecución (Bb -> A -> F -> D)."""
    dur = 4.2
    buf = [0.0] * int(dur * SR)
    agregar_cuerda(buf, 0.0, 46, 1.9, 0.17, ataque_s=0.35, brillo=0.32, bucle=False)  # Bb2
    agregar_cuerda(buf, 0.85, 45, 2.8, 0.18, ataque_s=0.55, brillo=0.25, bucle=False)  # A2
    agregar_cuerda(buf, 1.1, 38, 2.9, 0.22, ataque_s=0.65, brillo=0.20, bucle=False)   # D2
    agregar_piano_fieltro(buf, 0.35, 69, 2.6, 0.20, bucle=False)  # A4
    agregar_piano_fieltro(buf, 1.35, 65, 2.6, 0.18, bucle=False)  # F4
    agregar_piano_fieltro(buf, 2.15, 62, 2.0, 0.16, bucle=False)  # D4
    buf = reverb_suave(buf, 0.62, bucle=False)
    buf = paso_bajo(buf, 1600.0, bucle=False)
    cola = int(0.65 * SR)
    n = len(buf)
    for k in range(cola):
        buf[n - cola + k] *= (cola - k) / cola
    guardar_wav("stinger_alivio.wav", buf, pico=0.80)


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    hacer_menu()
    hacer_calma()
    hacer_tension()
    hacer_persecucion()
    hacer_sorpresa()
    hacer_alivio()
    print("MUSICA_GENERADA", flush=True)

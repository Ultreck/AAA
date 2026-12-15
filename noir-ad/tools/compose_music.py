# Original placeholder score for the NOIR ad (no samples, no licensing). Needs: pip install numpy soundfile
# Timed to the 22.5 s cut: chord change per shot, heartbeat pulse, riser, resolve + bell on the logo.
# Original placeholder score for the NOIR ad: D minor, 60 BPM, 22.5 s, stereo 48 kHz
import numpy as np, soundfile as sf
SR = 48000; DUR = 22.5; N = int(SR * DUR)
t = np.arange(N) / SR
L = np.zeros(N); R = np.zeros(N)
rng = np.random.default_rng(7)
def hz(note):  # MIDI -> Hz
    return 440.0 * 2 ** ((note - 69) / 12)
def env(start, end, att, rel):
    e = np.zeros(N)
    a, b = int(start*SR), int(min(end, DUR)*SR)
    seg = np.arange(b - a) / SR
    e[a:b] = np.minimum(1, seg/att) * np.clip((end - start - seg) / rel, 0, 1)
    return e
def pad(notes, start, end, amp=0.06, att=1.5, rel=1.8):
    e = env(start, end + rel, att, rel)
    trem = 1 + 0.08 * np.sin(2*np.pi*0.23*t + rng.uniform(0, 6))
    for m in notes:
        f = hz(m)
        for side, det in ((0, 1.0015), (1, 0.9985)):
            x = sum((1/n) * np.exp(-n/3.5) * np.sin(2*np.pi*f*det*n*t + n*rng.uniform(0, 6)) for n in range(1, 9))
            (L if side == 0 else R)[:] += amp * e * trem * x
def thump(at, amp):
    a = int(at*SR); n = int(0.5*SR); tt = np.arange(n)/SR
    f = 48 + 30*np.exp(-tt*25)
    x = np.sin(2*np.pi*np.cumsum(f)/SR) * np.exp(-tt*9) * amp
    for c in (L, R): c[a:a+n] += x[:max(0, min(n, N-a))]
def boom(at, amp=0.55):
    a = int(at*SR); n = int(3*SR); tt = np.arange(n)/SR
    f = 34 + 40*np.exp(-tt*6)
    x = np.sin(2*np.pi*np.cumsum(f)/SR) * np.exp(-tt*1.6) * amp
    nz = rng.standard_normal(n) * np.exp(-tt*30) * 0.15
    nz = np.convolve(nz, np.ones(24)/24, "same")
    for c in (L, R): c[a:a+n] += (x + nz)[:max(0, min(n, N-a))]
def bell(at, note, amp=0.12, pan=0.0):
    a = int(at*SR); n = int(5*SR); tt = np.arange(n)/SR; f = hz(note)
    x = sum(g*np.sin(2*np.pi*f*r*tt)*np.exp(-tt/d) for r, g, d in
            ((1, 1, 3.5), (2.0, .45, 2.5), (2.76, .35, 1.6), (5.4, .15, .8), (8.93, .07, .4)))
    x *= amp * np.minimum(1, tt/0.004)
    m = max(0, min(n, N-a))
    L[a:a+m] += x[:m]*(1-pan)/1; R[a:a+m] += x[:m]*(1+pan)/1
def riser(start, end, amp=0.035):
    a, b = int(start*SR), int(end*SR); n = b - a
    nz = rng.standard_normal((2, n)); y = np.zeros((2, n))
    k = np.linspace(0.003, 0.08, n)   # one-pole lowpass coefficient rising = brightening
    for c in range(2):
        acc = 0.0
        for i in range(n):
            acc += k[i] * (nz[c, i] - acc); y[c, i] = acc
    g = amp * (np.linspace(0, 1, n) ** 3)
    L[a:b] += y[0]*g*3; R[a:b] += y[1]*g*3
# --- timeline (matches the 22.5 s cut) ---
D2, A2, D3, F3, E3 = 38, 45, 50, 53, 52
pad([D2, A2, D3, F3], 0.0, 9.3, amp=0.05, att=3.0)          # intro: D minor
pad([34, 41, 46, 50, 57], 9.15, 12.2)                       # shot1: Bb maj7 colour
pad([31, 38, 43, 46], 12.05, 15.1)                          # shot2: G minor
pad([33, 40, 45, 49], 14.95, 17.8, amp=0.065)               # shot3: A major (tension)
pad([D2, A2, D3, E3, F3, 62], 18.2, 22.5, amp=0.06, att=0.6, rel=2.5)  # end: Dm(add9)
# air + shimmer
air = np.convolve(rng.standard_normal(N), np.ones(400)/400, "same") * 0.06
air *= env(0, 22.5, 3, 2.5)
L += air; R += np.roll(air, 900)
for m, ph in ((86, 0), (93, 1.7)):
    sh = 0.012*np.sin(2*np.pi*hz(m)*t)*(0.5+0.5*np.sin(2*np.pi*0.4*t+ph))
    L += sh*(env(3, 9.3, 3, 1)+env(18.2, 22.5, 1.5, 2)); R += np.roll(sh, 400)*(env(3, 9.3, 3, 1)+env(18.2, 22.5, 1.5, 2))
# hits, pulse, riser
bell(1.0, 74, amp=0.05, pan=-0.3)
boom(9.15); bell(9.2, 81, amp=0.05, pan=0.3)
for i, at in enumerate(np.arange(12.05, 17.6, 1.0)):
    amp = 0.18 + 0.32*i/5
    thump(at, amp); thump(at+0.28, amp*0.6)
riser(15.9, 17.85)
L[int(17.85*SR):int(18.2*SR)] *= np.linspace(1, 0, int(0.35*SR))**2  # breath before resolve
R[int(17.85*SR):int(18.2*SR)] *= np.linspace(1, 0, int(0.35*SR))**2
boom(18.2, 0.45); bell(18.25, 74, amp=0.14); bell(18.65, 69, amp=0.06, pan=0.4)
# convolution reverb (2.8 s stereo decaying-noise impulse)
irn = int(2.8*SR); it = np.arange(irn)/SR
def ir():
    x = rng.standard_normal(irn)*np.exp(-it/0.7); x = np.convolve(x, np.ones(6)/6, "same"); return x/np.sqrt((x**2).sum())
def conv(x, h):
    n = len(x)+len(h); f = 1 << (n-1).bit_length()
    return np.fft.irfft(np.fft.rfft(x, f)*np.fft.rfft(h, f), f)[:len(x)]
Lw, Rw = conv(L, ir()), conv(R, ir())
L, R = 0.75*L + 0.45*Lw, 0.75*R + 0.45*Rw
# master fade + normalize to -1 dBFS
fade = np.clip((DUR - t)/1.2, 0, 1); L *= fade; R *= fade
out = np.stack([L, R], 1); out *= 10**(-1/20)/np.abs(out).max()
sf.write("music.wav", out, SR, subtype="PCM_24")  # -> drop next to your clips
print("music.wav", DUR, "s")

"""Builds the city's facade textures from the CC0 photo materials in textures/ (Poly Haven):
glass curtain walls, ribbon windows, glass with metal fins, and brick or plaster walls with
punched windows. Each tile is 4 bays x 4 floors. Writes, per style:
  facade_<style>_albedo.jpg   colour
  facade_<style>_normal.jpg   OpenGL normal map
  facade_<style>_orm.jpg      R roughness, G window mask (lit rooms at night), B metallic
Run: python3 tools/make_facades.py  (from the repo root)."""
import cv2, numpy as np

S = 1024; C = S // 4
rng = np.random.default_rng(7)

def photo(name, reps=2):
    im = cv2.imread(f"textures/{name}_albedo.jpg")[:, :, ::-1].astype(np.float32) / 255.0
    im = cv2.resize(im, (S // reps, S // reps), interpolation=cv2.INTER_AREA)
    return np.tile(im, (reps, reps, 1))

def photo_rough(name, reps=2):
    im = cv2.imread(f"textures/{name}_rough.jpg", cv2.IMREAD_GRAYSCALE).astype(np.float32) / 255.0
    im = cv2.resize(im, (S // reps, S // reps), interpolation=cv2.INTER_AREA)
    return np.tile(im, (reps, reps))

def noise(scale, seed):
    r = np.random.default_rng(seed)
    n = r.random((S // scale + 2, S // scale + 2)).astype(np.float32)
    return cv2.resize(n, (S, S), interpolation=cv2.INTER_CUBIC)[:S, :S]

def glass_pane(h, w, seed, dark=False):
    """A pane of glass reflecting the sky and the buildings across the street, sometimes with blinds."""
    r = np.random.default_rng(seed)
    y = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    top = np.array([0.42, 0.5, 0.6]) * (0.75 if dark else 1.0)
    bot = np.array([0.07, 0.09, 0.12])
    g = top[None, None, :] * (1 - y[..., None]) ** 1.6 + bot[None, None, :] * (1 - (1 - y[..., None]) ** 1.6)
    g = np.repeat(g, w, axis=1)
    # reflected buildings: soft vertical blocks
    refl = np.zeros((h, w), np.float32)
    x0 = 0
    while x0 < w:
        bw = int(r.integers(w // 6, w // 2)); bh = r.uniform(0.2, 0.8)
        refl[int(h * bh):, x0:x0 + bw] = r.uniform(-0.08, 0.05)
        x0 += bw
    refl = cv2.GaussianBlur(refl, (0, 0), 3)
    g = g + refl[..., None]
    # a diagonal sheen
    xx, yy = np.meshgrid(np.linspace(0, 1, w), np.linspace(0, 1, h))
    sheen = np.exp(-((xx * 0.7 + yy - r.uniform(0.3, 1.2)) ** 2) / 0.02) * r.uniform(0.03, 0.09)
    g = g + sheen[..., None]
    tint = 1 + r.uniform(-0.06, 0.06, 3)
    g = g * tint[None, None, :]
    if r.random() < 0.35:
        # blinds drawn partly down
        drop = int(h * r.uniform(0.15, 0.7))
        stripes = (0.55 + 0.08 * (np.arange(drop) % 6 < 3)).astype(np.float32)
        col = np.array([0.62, 0.6, 0.56]) * r.uniform(0.7, 1.0)
        g[:drop] = g[:drop] * 0.35 + (stripes[:, None, None] * col[None, None, :]) * 0.65
    return np.clip(g, 0, 1)

def finish(name, alb, height, rough, mask, metal, nstrength=4.0):
    alb = np.clip(alb, 0, 1)
    gx = cv2.Sobel(height, cv2.CV_32F, 1, 0, ksize=3); gy = cv2.Sobel(height, cv2.CV_32F, 0, 1, ksize=3)
    n = np.dstack([-gx * nstrength, gy * nstrength, np.ones_like(height)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    nm = (n * 0.5 + 0.5)
    cv2.imwrite(f"textures/facade_{name}_albedo.jpg", (alb[:, :, ::-1] * 255).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 88])
    cv2.imwrite(f"textures/facade_{name}_normal.jpg", (nm[:, :, ::-1] * 255).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 90])
    orm = np.dstack([np.clip(rough, 0, 1), np.clip(mask, 0, 1), np.clip(metal, 0, 1)])
    cv2.imwrite(f"textures/facade_{name}_orm.jpg", (orm[:, :, ::-1] * 255).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 95])
    print("wrote", name)

def curtain(name, fins=False, ribbon=False):
    metal = photo("metal", 4)
    alu = np.clip(metal.mean(axis=2, keepdims=True) * 0.5 + 0.42, 0, 1) * np.array([0.95, 0.97, 1.0])
    conc = photo("concrete", 2)
    alb = np.zeros((S, S, 3), np.float32); h = np.zeros((S, S), np.float32)
    rough = np.zeros((S, S), np.float32); mask = np.zeros((S, S), np.float32); met = np.zeros((S, S), np.float32)
    for fy in range(4):
        for bx in range(4):
            y0, x0 = fy * C, bx * C
            if ribbon:
                win_top, win_bot = 10, int(C * 0.58)
            else:
                win_top, win_bot = 6, C - 46
            # pane(s)
            panes = 2 if ribbon else 1
            pw = C // panes
            for p in range(panes):
                px0 = x0 + p * pw
                pane = glass_pane(win_bot - win_top, pw, int(rng.integers(1e9)))
                alb[y0 + win_top:y0 + win_bot, px0:px0 + pw] = pane
                mask[y0 + win_top:y0 + win_bot, px0:px0 + pw] = 1
                rough[y0 + win_top:y0 + win_bot, px0:px0 + pw] = 0.05
                met[y0 + win_top:y0 + win_bot, px0:px0 + pw] = 0.75
                h[y0 + win_top:y0 + win_bot, px0:px0 + pw] = 0.0
            # spandrel below the windows
            if ribbon:
                sp = conc[y0 + win_bot:y0 + C, x0:x0 + C] * 0.95
                alb[y0 + win_bot:y0 + C, x0:x0 + C] = sp
                rough[y0 + win_bot:y0 + C, x0:x0 + C] = 0.85; h[y0 + win_bot:y0 + C, x0:x0 + C] = 0.8
            else:
                sp = glass_pane(C - win_bot, C, int(rng.integers(1e9)), dark=True) * 0.55 + 0.02
                alb[y0 + win_bot:y0 + C, x0:x0 + C] = sp
                rough[y0 + win_bot:y0 + C, x0:x0 + C] = 0.18; met[y0 + win_bot:y0 + C, x0:x0 + C] = 0.6; h[y0 + win_bot:y0 + C, x0:x0 + C] = 0.1
            # transoms (floor line) and top frame
            for (a, b) in [(y0, y0 + win_top), (y0 + win_bot - 3, y0 + win_bot + 5), (y0 + C - 8, y0 + C)]:
                alb[a:b, x0:x0 + C] = alu[a:b, x0:x0 + C]; rough[a:b, x0:x0 + C] = 0.35; met[a:b, x0:x0 + C] = 0.8; mask[a:b, x0:x0 + C] = 0; h[a:b, x0:x0 + C] = 0.6
    # mullions
    step = C // 2 if ribbon else C
    mw = 6 if not fins else 9
    for x in range(0, S, step):
        for xx in [x]:
            a, b = max(0, xx - mw), min(S, xx + mw)
            alb[:, a:b] = alu[:, a:b]; rough[:, a:b] = 0.35; met[:, a:b] = 0.85; mask[:, a:b] = 0; h[:, a:b] = 0.7
            if xx == 0:
                alb[:, S - mw:] = alu[:, S - mw:]; rough[:, S - mw:] = 0.35; met[:, S - mw:] = 0.85; mask[:, S - mw:] = 0; h[:, S - mw:] = 0.7
    if fins:
        for x in range(0, S, C // 2):
            a, b = max(0, x - 12), min(S, x + 12)
            shade = np.linspace(0.75, 1.15, b - a)[None, :, None]
            alb[:, a:b] = np.clip(alu[:, a:b] * shade, 0, 1); h[:, a:b] = 1.0 + np.linspace(-0.3, 0.3, b - a)[None, :] * 0; mask[:, a:b] = 0; met[:, a:b] = 0.9; rough[:, a:b] = 0.3
    # weathering: subtle grime streaks
    grime = cv2.GaussianBlur(noise(8, 3), (0, 0), 1) * cv2.resize(noise(64, 4), (S, S))
    alb *= (0.92 + 0.12 * grime[..., None])
    h = cv2.GaussianBlur(h, (0, 0), 1.2)
    finish(name, alb, h, rough, mask, met, 6.0)

def punched(name, base, tintable):
    wall = photo(base, 2 if base == "brick" else 2)
    wr = photo_rough(base, 2)
    if tintable:
        wall = wall / max(1e-3, float(wall.mean())) * 0.72
    conc = photo("concrete", 4) * 1.05
    alb = wall.copy(); h = np.full((S, S), 0.8, np.float32)
    rough = wr * 0.4 + 0.55; mask = np.zeros((S, S), np.float32); met = np.zeros((S, S), np.float32)
    for fy in range(4):
        for bx in range(4):
            y0, x0 = fy * C, bx * C
            ww, wh = 116, 150
            wx0 = x0 + (C - ww) // 2; wy0 = y0 + 54
            fr = 9
            # lintel and sill
            alb[wy0 - 18:wy0, wx0 - 10:wx0 + ww + 10] = conc[wy0 - 18:wy0, wx0 - 10:wx0 + ww + 10]; h[wy0 - 18:wy0, wx0 - 10:wx0 + ww + 10] = 0.95; rough[wy0 - 18:wy0, wx0 - 10:wx0 + ww + 10] = 0.8
            alb[wy0 + wh:wy0 + wh + 14, wx0 - 12:wx0 + ww + 12] = conc[wy0 + wh:wy0 + wh + 14, wx0 - 12:wx0 + ww + 12]; h[wy0 + wh:wy0 + wh + 14, wx0 - 12:wx0 + ww + 12] = 1.0
            # frame
            frame_col = np.array([0.88, 0.88, 0.86]) if rng.random() < 0.6 else np.array([0.12, 0.13, 0.14])
            alb[wy0:wy0 + wh, wx0:wx0 + ww] = frame_col; h[wy0:wy0 + wh, wx0:wx0 + ww] = 0.45; rough[wy0:wy0 + wh, wx0:wx0 + ww] = 0.45
            # glass in two leaves
            gx0, gy0, gw, gh = wx0 + fr, wy0 + fr, ww - 2 * fr, wh - 2 * fr
            pane = glass_pane(gh, gw, int(rng.integers(1e9)))
            if rng.random() < 0.4:
                # curtains, light and warm
                cw = int(gw * rng.uniform(0.15, 0.4)); cc = np.array(rng.choice([[0.85, 0.8, 0.7], [0.7, 0.55, 0.45], [0.6, 0.65, 0.72]]))
                pane[:, :cw] = pane[:, :cw] * 0.3 + cc * 0.6
                pane[:, gw - cw:] = pane[:, gw - cw:] * 0.3 + cc * 0.6
            alb[gy0:gy0 + gh, gx0:gx0 + gw] = pane; mask[gy0:gy0 + gh, gx0:gx0 + gw] = 1; rough[gy0:gy0 + gh, gx0:gx0 + gw] = 0.05; met[gy0:gy0 + gh, gx0:gx0 + gw] = 0.6; h[gy0:gy0 + gh, gx0:gx0 + gw] = 0.2
            mx = gx0 + gw // 2
            alb[gy0:gy0 + gh, mx - 4:mx + 4] = frame_col; mask[gy0:gy0 + gh, mx - 4:mx + 4] = 0; h[gy0:gy0 + gh, mx - 4:mx + 4] = 0.45; met[gy0:gy0 + gh, mx - 4:mx + 4] = 0
            # now and then an air-conditioning unit under the window
            if rng.random() < 0.25:
                ax0 = wx0 + int(rng.uniform(0, ww - 60)); ay0 = wy0 + wh + 18
                unit = np.array([0.78, 0.79, 0.8]) * rng.uniform(0.8, 1.0)
                alb[ay0:ay0 + 40, ax0:ax0 + 60] = unit; h[ay0:ay0 + 40, ax0:ax0 + 60] = 1.2; rough[ay0:ay0 + 40, ax0:ax0 + 60] = 0.5
                for k in range(5): alb[ay0 + 6 + k * 7:ay0 + 9 + k * 7, ax0 + 6:ax0 + 54] *= 0.6
                alb[ay0 + 40:ay0 + 70, ax0 + 28:ax0 + 31] *= 0.55   # drip stain
    # a floor band
    for fy in range(4):
        y = fy * C
        alb[y:y + 6] = alb[y:y + 6] * 0.85
    h = cv2.GaussianBlur(h, (0, 0), 1.0)
    # dirt under the sills
    dirt = cv2.GaussianBlur((1 - mask), (0, 0), 6)
    alb *= (0.94 + 0.06 * dirt[..., None])
    finish(name, alb, h, rough, mask, met, 5.0)

curtain("glass")
curtain("ribbon", ribbon=True)
curtain("fins", fins=True)
punched("brick", "brick", False)
punched("plaster", "plaster", True)

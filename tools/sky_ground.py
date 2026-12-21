"""Replaces the lower half of a sky panorama (the photo's empty ground) with sunlit ground, so walls in
shade get the light bounced up from the streets, as in a real city. Run after the sky workflow:
python3 tools/sky_ground.py sky/day.jpg sky/day_2k.jpg"""
import sys, cv2, numpy as np
GROUND = np.array([0.36, 0.37, 0.36])   # sunlit asphalt, stone and grass, in sRGB (B, G, R order below)
for p in sys.argv[1:]:
    im = cv2.imread(p).astype(np.float32) / 255.0
    h, w = im.shape[:2]
    hz = h // 2
    horizon = im[hz - 3:hz].mean(axis=0)          # the colour along the horizon
    rows = np.arange(h - hz, dtype=np.float32)[:, None, None] / (h - hz)
    t = np.clip(rows / 0.12, 0, 1) ** 0.7          # horizon haze for the first few degrees, then the ground
    g = horizon[None] * (1 - t) + GROUND[::-1][None, None, :] * t
    im[hz:] = g
    cv2.imwrite(p, (np.clip(im, 0, 1) * 255).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 90])
    print("ground added", p)

"""Render the minimap frame's pictures (ZFlow/Art/*.tga).

The frame replaces the minimap's stock gold border: a crafted metal
ring in the two-grey family with an artifact-gold pinstripe, an
engraved letter band (the compass letters themselves are the game's
own font, drawn by the client — they are NOT in this art), a shadowed
groove on the frame's inner edge where the compass dots ride, and a
raised lip where the frame meets the map. SexyMap-class frames are
the standard: the depth is baked in here, because in game this file
is all there is.

The art is a height field over each shape's signed-distance field
(round: a circle; square: a rounded square), shaded from its gradient
with a light from the upper left — the same technique as
tools/make-arrow-art.py — so the bevel, the groove walls and the lip
catch and lose the light the way a made object does.

  MinimapFrame.tga        512x512, the round frame.
  MinimapFrameSquare.tga  512x512, the square frame.

Geometry, in final pixels (centre 256, the texture fills a frame
centred on the minimap with a 14-unit outset on every side, so the
texture's edge is 256 = half the frame box):
  outer edge 242, pinstripe ~232, letter band centre 219,
  dot-track groove centre 197, map opening from 178 in.
The module (UI/MinimapFrame.lua) places dots and letters from these
same numbers: track 197/256 and letters 219/256 of the frame's half.

Needs Python 3 with numpy and Pillow:  python -I tools/make-minimap-frame-art.py
"""

import os
import sys

import numpy as np
from PIL import Image, ImageFilter

SIZE = 512
SS = 4                                   # supersampling
RES = SIZE * SS
CENTRE = RES / 2.0

# Cross-section of the frame, by depth u inside the outer edge
# (final pixels; u = 242 - r for the round frame).
#   u 0..8     the outer rim's roll (crest at 4)
#   u 10.5..12.5  the gold pinstripe
#   u 14..34   the letter band, recessed (its floor)
#   u 34..38   the shoulder down to the groove
#   u 38..52   the dot-track groove (floor at 45)
#   u 52..64   the inner lip (crest at 57), then the map opening
U_OPEN = 64.0

GREY_LIGHT = np.array([0.235, 0.235, 0.267])   # #3c3c44, lit faces
GREY = np.array([0.180, 0.180, 0.204])         # #2e2e34, the card grey
CHARCOAL = np.array([0.090, 0.090, 0.106])     # #17171a, the ground
GROOVE = np.array([0.045, 0.045, 0.055])       # near #101013
GOLD = np.array([0.902, 0.800, 0.502])         # #e6cc80, artifact gold

LIGHT = np.array([-0.52, -0.60, 0.61])         # from the upper left (y down)
LIGHT = LIGHT / np.linalg.norm(LIGHT)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def height_profile(u):
    """The frame's cross-section height at depth u (0 at the opening)."""
    h = np.zeros_like(u)
    h += 1.00 * np.exp(-((u - 4.0) / 3.4) ** 2)          # outer rim crest
    h += 0.34 * smoothstep(9.0, 14.0, u)                  # down to the band
    h -= 0.10 * np.exp(-((u - 24.0) / 9.0) ** 2)          # the band's dish
    h += 0.16 * smoothstep(34.0, 39.0, u)                 # the shoulder
    h -= 0.42 * np.exp(-((u - 45.0) / 5.2) ** 2)          # the groove
    h += 0.80 * np.exp(-((u - 57.0) / 3.6) ** 2)          # the inner lip
    h *= smoothstep(U_OPEN + 1.5, U_OPEN - 2.0, u)        # falls into the opening
    return h


def base_colour(u):
    """The unlit colour across the section (bands of the design)."""
    col = np.zeros(u.shape + (3,))
    col[:] = GREY
    band = smoothstep(12.5, 15.0, u) * smoothstep(36.0, 33.0, u)
    col = col * (1 - band[..., None]) + CHARCOAL * band[..., None]
    # The band's inset edges: a shadow line where it drops in, a
    # hairline of light just inside it — a panel set into the rim.
    inset = np.exp(-((u - 14.5) / 1.1) ** 2) + np.exp(-((u - 33.5) / 1.1) ** 2)
    col = col * (1 - (inset * 0.38)[..., None])
    hair = np.exp(-((u - 16.5) / 1.0) ** 2) + np.exp(-((u - 31.5) / 1.0) ** 2)
    col = col * (1 + (hair * 0.20)[..., None])
    groove = np.exp(-((u - 45.0) / 6.5) ** 2)
    col = col * (1 - groove[..., None] * 0.85) + GROOVE * (groove * 0.85)[..., None]
    lip = np.exp(-((u - 57.0) / 4.5) ** 2)
    col = col * (1 - lip[..., None] * 0.35) + GREY_LIGHT * (lip * 0.35)[..., None]
    return col


def shade(height, u):
    """Colour the height field from its gradient, lit from the upper left."""
    step = 1.0
    gy, gx = np.gradient(height, step)
    nx, ny, nz = -gx * 2.6, -gy * 2.6, np.ones_like(height)
    norm = np.sqrt(nx * nx + ny * ny + nz * nz)
    nx, ny, nz = nx / norm, ny / norm, nz / norm
    ndl = np.clip(nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2], 0, 1)
    col = base_colour(u)
    light = 0.40 + 0.92 * ndl
    col = col * light[..., None]
    # A sheen where a crest faces the light (the rim's and lip's rolls).
    hx, hy, hz = LIGHT[0], LIGHT[1], LIGHT[2] + 1.0
    hn = np.sqrt(hx * hx + hy * hy + hz * hz)
    ndh = np.clip((nx * hx + ny * hy + nz * hz) / hn, 0, 1)
    crest = np.exp(-((u - 4.0) / 3.4) ** 2) + np.exp(-((u - 57.0) / 3.6) ** 2)
    spec = (ndh ** 30) * 0.45 * np.clip(crest, 0, 1)
    col = col + spec[..., None] * np.array([1.0, 0.98, 0.92])
    # The gold pinstripe, lit the same way.
    stripe = smoothstep(10.3, 11.2, u) * smoothstep(12.8, 11.9, u)
    gold = GOLD * (0.45 + 0.75 * ndl)[..., None]
    col = col * (1 - stripe[..., None]) + gold * stripe[..., None]
    return col


def ticks(col, ang, u):
    """Engraved ticks in the letter band, every 30 degrees but the cardinals."""
    deg = np.degrees(ang) % 360.0
    near = np.zeros_like(deg)
    for a in range(30, 360, 30):
        if a % 90 == 0:
            continue
        d = np.abs(((deg - a + 180.0) % 360.0) - 180.0)
        near = np.maximum(near, 1.0 - smoothstep(0.55, 1.15, d))
    cut = near * smoothstep(16.5, 18.5, u) * smoothstep(30.5, 28.5, u)
    col = col * (1 - (cut * 0.62)[..., None])
    twin = near * smoothstep(30.5, 31.5, u) * smoothstep(33.5, 32.5, u)
    col = col + (twin * 0.16)[..., None]
    return col


def render(dist):
    """dist: depth inside the frame's outer edge, in final pixels
    (positive inside the material, negative outside it)."""
    u = dist
    height = height_profile(u)
    col = shade(height, u)
    ang = np.arctan2(-(np.arange(RES)[:, None] - CENTRE), np.arange(RES)[None, :] - CENTRE)
    col = ticks(col, ang, u)
    # Alpha: the material, the opening, and the cast shadow outside.
    alpha = smoothstep(-0.4, 0.9, u) * smoothstep(U_OPEN + 1.2, U_OPEN - 1.2, u)
    shadow = np.exp(np.minimum(dist, 0.0) / 2.2) * 0.40 * (dist < 0)
    rgb = col * alpha[..., None]
    rgb = rgb + np.zeros_like(rgb) * 0  # shadow is black; only its alpha shows
    a = np.maximum(alpha, shadow * (1 - alpha))
    rgb = np.where((shadow > alpha)[..., None], 0.0, rgb)
    out = np.dstack([np.clip(rgb, 0, 1), np.clip(a, 0, 1)])
    img = Image.fromarray(np.uint8(out * 255), "RGBA")
    img = img.resize((SIZE, SIZE), Image.LANCZOS)
    return img


def round_frame():
    y, x = np.mgrid[0:RES, 0:RES]
    r = np.sqrt((x - CENTRE) ** 2 + (y - CENTRE) ** 2) / SS
    return render(242.0 - r)


def sd_round_box(px, py, half, corner):
    qx = np.abs(px) - (half - corner)
    qy = np.abs(py) - (half - corner)
    ax = np.maximum(qx, 0.0)
    ay = np.maximum(qy, 0.0)
    return np.sqrt(ax * ax + ay * ay) + np.minimum(np.maximum(qx, qy), 0.0) - corner


def square_frame():
    y, x = np.mgrid[0:RES, 0:RES]
    px = (x - CENTRE) / SS
    py = (y - CENTRE) / SS
    d = sd_round_box(px, py, 238.0, 72.0)
    return render(-d)


OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "ZFlow", "Art")


def save(name, img):
    path = os.path.join(OUT, name + ".tga")
    img.save(path)
    print("wrote", os.path.normpath(path), img.size[0], "x", img.size[1])


def main():
    os.makedirs(OUT, exist_ok=True)
    save("MinimapFrame", round_frame())
    save("MinimapFrameSquare", square_frame())


if __name__ == "__main__":
    main()

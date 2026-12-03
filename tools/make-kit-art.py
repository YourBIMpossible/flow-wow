"""Render the window kit's pictures (ZFlow/Art/Kit*.tga).

The owner's art pass (2026-12-02): every kit window stops being flat
fills in the game's stone frame. The game draws texture files and its
own fonts, so the modern two-grey look has to be baked into textures
ahead of time — the way tools/make-arrow-art.py made the arrow's
ArrowBody.tga, the one piece of art that looks right in game.

The set, all in the two-grey family (dark charcoal ground #17171a,
lighter grey cards #2e2e34, artifact gold #e6cc80 as the one accent):

  KitFrame.tga   256x256. A nine-slice window frame: a soft shadow
                 outside the outline, a bevelled charcoal band 24 px
                 wide with rounded corners (radius 20 px), lit from
                 the upper left. The middle is transparent — the
                 ground shows through. UI/Kit/Skin.lua holds the
                 slice geometry (slice 48, drawn at scale 0.5: a
                 12 px band and the theme's 10 px corner in game px).
  KitTitle.tga   256x64. The title strip: a charcoal gradient with a
                 lit top edge and the divider baked into its foot —
                 a dark line over one artifact-gold hairline.
  KitCard.tga    128x128. A nine-slice card face (slice 32, scale 0.5):
                 the lighter card grey with a bevelled edge, a lit top
                 and a soft inner shadow under it.
  KitButton.tga  128x64. A button face in three slices (cap 32): the
                 card grey raised one step, bevelled like the frame.
  KitButtonDown.tga  128x64. The same face pressed: darker, gradient
                 turned over, bevel lit as if sunken. (Established
                 skins give the pressed state its own texture — the
                 Masque region set: Normal, Highlight, Pushed.)
  KitGround.tga  256x256. The window ground: #17171a with a gentle
                 lightening toward the upper left and a vignette, so
                 a big window is not one flat slab.

  python -I tools/make-kit-art.py [--preview <path>]

--preview also writes a PNG of one full window composed from the very
files above (Skin.lua's plan geometry, game size 420x480), so what is
looked at before the game is the art itself, never a gloss of it.
Needs Python 3 with numpy and Pillow.
"""

import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

SS = 4  # supersampling (anti-aliasing), as the arrow tool

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "ZFlow", "Art")

# The two-grey family and the accent, 0..255.
GROUND = (23, 23, 26)        # #17171a
CARD = (46, 46, 52)          # #2e2e34
SUNK = (16, 16, 19)          # #101013
GOLD = (230, 204, 128)       # #e6cc80

LIGHT = np.array([-0.55, -0.80])  # from the upper left (y grows downward)
LIGHT = LIGHT / np.linalg.norm(LIGHT)


def grid(n):
    """Pixel-centre coordinates of an n x n sheet, and its index grids."""
    c = (np.arange(n) + 0.5)
    x, y = np.meshgrid(c, c)
    return x, y


def rounded_rect_sdf(x, y, x0, y0, x1, y1, r):
    """Signed distance to a rounded rectangle (negative inside)."""
    cx, cy = (x0 + x1) / 2.0, (y0 + y1) / 2.0
    hx, hy = (x1 - x0) / 2.0 - r, (y1 - y0) / 2.0 - r
    qx = np.abs(x - cx) - hx
    qy = np.abs(y - cy) - hy
    ax = np.maximum(qx, 0.0)
    ay = np.maximum(qy, 0.0)
    return np.sqrt(ax * ax + ay * ay) + np.minimum(np.maximum(qx, qy), 0.0) - r


def shade(height, base, strength=0.42):
    """An RGB image of `base` lit by the height field's slope."""
    gy, gx = np.gradient(height)
    lit = 1.0 - strength * (gx * LIGHT[0] + gy * LIGHT[1])
    lit = np.clip(lit, 0.55, 1.30)
    img = np.zeros(height.shape + (3,), dtype=np.float64)
    for i in range(3):
        img[..., i] = base[i] * lit
    return img


def down(img):
    """A supersampled RGBA float image -> an 8-bit PIL image."""
    h, w = img.shape[0] // SS, img.shape[1] // SS
    img = img.reshape(h, SS, w, SS, 4).mean(axis=(1, 3))
    return Image.fromarray(np.clip(img + 0.5, 0, 255).astype(np.uint8), "RGBA")


def big(n):
    return n * SS


def frame():
    n = big(256)
    x, y = grid(n)
    inset, band, radius = 16 * SS, 24 * SS, 20 * SS
    d = rounded_rect_sdf(x, y, inset, inset, n - inset, n - inset, radius)
    din = -d  # depth inside the outline
    img = np.zeros((n, n, 4), dtype=np.float64)
    # The soft shadow outside the outline.
    shadow = np.exp(-((np.maximum(d, 0.0) / (7.0 * SS)) ** 2)) * 115.0
    img[..., 3] = np.where(d > 0, shadow, 0.0)
    # The band: a rounded moulding across its width, lit from its slope.
    u = np.clip(din / band, 0.0, 1.0)
    height = np.sin(np.pi * np.clip(u, 0.0, 1.0)) ** 0.7
    height = np.where((din >= 0) & (din <= band), height, 0.0)
    base = (43, 43, 50)  # the band's charcoal, between ground and card
    rgb = shade(height, base, strength=0.55)
    # The outer dark line and the inner lip: the first and last two
    # pixels of the band, darker and lighter than the moulding.
    outer = (din >= 0) & (din < 2 * SS)
    lip = (din > band - 2 * SS) & (din <= band)
    rgb[outer] = (10, 10, 12)
    rgb[lip] = np.clip(rgb[lip] * 1.35 + 14, 0, 255)
    on = (din >= 0) & (din <= band)
    img[..., 0:3] = np.where(on[..., None], rgb, img[..., 0:3])
    img[..., 3] = np.where(on, 255.0, img[..., 3])
    return down(img)


def title():
    w, h = big(256), big(64)
    _, y = np.meshgrid((np.arange(w) + 0.5), (np.arange(h) + 0.5))
    img = np.zeros((h, w, 4), dtype=np.float64)
    top = np.array((43, 43, 50), dtype=np.float64)     # lit charcoal
    bottom = np.array((29, 29, 33), dtype=np.float64)  # toward the ground
    frac = np.clip(y / h, 0.0, 1.0) ** 0.8
    for i in range(3):
        img[..., i] = top[i] * (1 - frac) + bottom[i] * frac
    img[..., 3] = 255.0
    # The lit top edge: two bright pixels.
    img[0:2 * SS, :, 0:3] = (86, 86, 98)
    # The foot: a dark line, then the gold hairline the divider becomes.
    img[h - 4 * SS:h - 2 * SS, :, 0:3] = SUNK
    gold = np.zeros((2 * SS, w, 4), dtype=np.float64)
    gold[..., 0], gold[..., 1], gold[..., 2], gold[..., 3] = GOLD[0], GOLD[1], GOLD[2], 110
    img[h - 2 * SS:h, :] = gold * (110.0 / 255.0) + img[h - 2 * SS:h, :] * (1 - 110.0 / 255.0)
    img[h - 2 * SS:h, 3] = 255.0
    return down(img)


def card():
    n = big(128)
    x, y = grid(n)
    band, radius = 6 * SS, 12 * SS
    d = rounded_rect_sdf(x, y, 0, 0, n, n, radius)
    din = -d
    img = np.zeros((n, n, 4), dtype=np.float64)
    # The face: the card grey as a gentle vertical gradient.
    top = np.array((53, 53, 60), dtype=np.float64)
    bottom = np.array((41, 41, 47), dtype=np.float64)
    frac = np.clip(y / n, 0.0, 1.0)
    face = np.zeros((n, n, 3), dtype=np.float64)
    for i in range(3):
        face[..., i] = top[i] * (1 - frac) + bottom[i] * frac
    # A soft inner shadow just under the top edge of the face.
    inner = np.clip(1.0 - np.maximum(din - band, 0.0) / (7.0 * SS), 0.0, 1.0)
    face = face * (0.92 + 0.08 * inner[..., None])
    # The edge band: the face dropped a step, bevelled by its slope.
    u = np.clip(din / band, 0.0, 1.0)
    height = np.sin(np.pi * u) ** 0.8
    height = np.where((din >= 0) & (din <= band), height, 0.0)
    edge = shade(height, (33, 33, 38), strength=0.5)
    on = din >= 0
    bandOn = on & (din <= band)
    rgb = np.where(bandOn[..., None], edge, face)
    img[..., 0:3] = np.where(on[..., None], rgb, 0.0)
    # Anti-alias the outline.
    img[..., 3] = np.clip(-d / SS + 0.5, 0.0, 1.0) * 255.0
    return down(img)


def button():
    w, h = big(128), big(64)
    x, y = np.meshgrid((np.arange(w) + 0.5), (np.arange(h) + 0.5))
    band, radius = 5 * SS, 16 * SS
    d = rounded_rect_sdf(x, y, 0, 0, w, h, radius)
    din = -d
    img = np.zeros((h, w, 4), dtype=np.float64)
    # The face: the card grey raised one step, falling away downward.
    top = np.array((62, 62, 70), dtype=np.float64)
    bottom = np.array((43, 43, 49), dtype=np.float64)
    frac = np.clip(y / h, 0.0, 1.0) ** 0.9
    face = np.zeros((h, w, 3), dtype=np.float64)
    for i in range(3):
        face[..., i] = top[i] * (1 - frac) + bottom[i] * frac
    u = np.clip(din / band, 0.0, 1.0)
    height = np.sin(np.pi * u) ** 0.8
    height = np.where((din >= 0) & (din <= band), height, 0.0)
    edge = shade(height, (36, 36, 42), strength=0.5)
    on = din >= 0
    bandOn = on & (din <= band)
    rgb = np.where(bandOn[..., None], edge, face)
    img[..., 0:3] = np.where(on[..., None], rgb, 0.0)
    img[..., 3] = np.clip(-d / SS + 0.5, 0.0, 1.0) * 255.0
    return down(img)


def button_down():
    """The button's pressed face: the same sheet, sunken — a darker
    face, the gradient turned over, and the bevel lit as if pressed
    in (the Masque pattern: Pushed is its own texture, not a tint)."""
    w, h = big(128), big(64)
    x, y = np.meshgrid((np.arange(w) + 0.5), (np.arange(h) + 0.5))
    band, radius = 5 * SS, 16 * SS
    d = rounded_rect_sdf(x, y, 0, 0, w, h, radius)
    din = -d
    img = np.zeros((h, w, 4), dtype=np.float64)
    top = np.array((38, 38, 44), dtype=np.float64)
    bottom = np.array((48, 48, 55), dtype=np.float64)
    frac = np.clip(y / h, 0.0, 1.0) ** 0.9
    face = np.zeros((h, w, 3), dtype=np.float64)
    for i in range(3):
        face[..., i] = top[i] * (1 - frac) + bottom[i] * frac
    # An inner shadow under the top edge of the face: pressed in.
    inner = np.clip(1.0 - np.maximum(din - band, 0.0) / (6.0 * SS), 0.0, 1.0)
    face = face * (0.82 + 0.18 * inner[..., None])
    u = np.clip(din / band, 0.0, 1.0)
    height = -(np.sin(np.pi * u) ** 0.8)
    height = np.where((din >= 0) & (din <= band), height, 0.0)
    edge = shade(height, (30, 30, 36), strength=0.5)
    on = din >= 0
    bandOn = on & (din <= band)
    rgb = np.where(bandOn[..., None], edge, face)
    img[..., 0:3] = np.where(on[..., None], rgb, 0.0)
    img[..., 3] = np.clip(-d / SS + 0.5, 0.0, 1.0) * 255.0
    return down(img)


def ground():
    n = 256
    x, y = grid(n)
    img = np.zeros((n, n, 4), dtype=np.float64)
    # A gentle lightening toward the upper left, a vignette at the
    # corners, and a whisper of noise so the gradient cannot band.
    dx = (x / n - 0.32)
    dy = (y / n - 0.22)
    glow = np.exp(-(dx * dx + dy * dy) * 3.2)
    cx = (x / n - 0.5) * 2.0
    cy = (y / n - 0.5) * 2.0
    vig = 1.0 - 0.10 * np.clip(cx * cx + cy * cy - 0.55, 0.0, 1.0)
    rng = np.random.default_rng(20261202)
    noise = rng.normal(0.0, 0.55, (n, n))
    for i in range(3):
        img[..., i] = (GROUND[i] * (1.0 + 0.16 * glow) + 2.2 * glow) * vig + noise
    img[..., 3] = 255.0
    return Image.fromarray(np.clip(img + 0.5, 0, 255).astype(np.uint8), "RGBA")


def save(name, img):
    path = os.path.join(OUT, name + ".tga")
    img.save(path)
    print("wrote", path, img.size, img.mode)


def nine(dst, sheet, dx, dy, w, h, slicePx, scale):
    """Draw one nine-slice sheet onto dst at (dx, dy, w, h)."""
    corner = int(slicePx * scale)
    sw, sh = sheet.size
    src = [(0, 0), (slicePx, 0), (sw - slicePx, 0),
           (0, slicePx), (slicePx, slicePx), (sw - slicePx, slicePx),
           (0, sh - slicePx), (slicePx, sh - slicePx), (sw - slicePx, sh - slicePx)]
    srcW = [slicePx, sw - 2 * slicePx, slicePx] * 3
    srcH = [slicePx] * 3 + [sh - 2 * slicePx] * 3 + [slicePx] * 3
    dstX = [dx, dx + corner, dx + w - corner]
    dstY = [dy, dy + corner, dy + h - corner]
    dstW = [corner, w - 2 * corner, corner]
    dstH = [corner, h - 2 * corner, corner]
    for i in range(9):
        r, c = divmod(i, 3)
        piece = sheet.crop((src[i][0], src[i][1], src[i][0] + srcW[i], src[i][1] + srcH[i]))
        piece = piece.resize((max(dstW[c], 1), max(dstH[r], 1)), Image.LANCZOS)
        dst.alpha_composite(piece, (dstX[c], dstY[r]))


def preview(sheets, path):
    """One window, 420x480, composed from the art files themselves."""
    W, H = 420, 480
    img = Image.new("RGBA", (W + 24, H + 24), (12, 12, 14, 255))
    ox, oy = 12, 12
    gnd = sheets["KitGround"].resize((W, H), Image.LANCZOS)
    gnd.putalpha(235)  # the theme's fill alpha, 0.92
    img.alpha_composite(gnd, (ox, oy))
    nine(img, sheets["KitFrame"], ox - 8, oy - 8, W + 16, H + 16, 48, 0.5)
    strip = sheets["KitTitle"].resize((W - 24, 24), Image.LANCZOS)
    img.alpha_composite(strip, (ox + 12, oy))
    draw = ImageDraw.Draw(img)
    try:
        font = ImageFont.truetype("DejaVuSans.ttf", 13)
        small = ImageFont.truetype("DejaVuSans.ttf", 11)
    except OSError:
        font = ImageFont.load_default()
        small = font
    draw.text((ox + W // 2, oy + 12), "Professions", font=font, fill=GOLD + (255,), anchor="mm")
    nine(img, sheets["KitCard"], ox + 12, oy + 40, W - 24, 64, 32, 0.5)
    draw.text((ox + 24, oy + 52), "You can make now", font=font, fill=(235, 235, 240, 255))
    draw.text((ox + 24, oy + 74), "Copper Bar  x12", font=small, fill=(180, 180, 188, 255))
    nine(img, sheets["KitCard"], ox + 12, oy + 112, W - 24, 64, 32, 0.5)
    draw.text((ox + 24, oy + 124), "Needs materials", font=font, fill=(235, 235, 240, 255))
    draw.text((ox + 24, oy + 146), "Rough Stone  4 of 9", font=small, fill=(180, 180, 188, 255))
    btn = sheets["KitButton"]
    cap = 16
    left = btn.crop((0, 0, 32, 64)).resize((cap, 22), Image.LANCZOS)
    mid = btn.crop((32, 0, 96, 64)).resize((140 - 2 * cap, 22), Image.LANCZOS)
    right = btn.crop((96, 0, 128, 64)).resize((cap, 22), Image.LANCZOS)
    img.alpha_composite(left, (ox + 12, oy + H - 40))
    img.alpha_composite(mid, (ox + 12 + cap, oy + H - 40))
    img.alpha_composite(right, (ox + 12 + 140 - cap, oy + H - 40))
    draw.text((ox + 12 + 70, oy + H - 29), "Make all", font=small, fill=(235, 235, 240, 255), anchor="mm")
    img.convert("RGB").save(path)
    print("wrote", path)


def main():
    sheets = {
        "KitFrame": frame(),
        "KitTitle": title(),
        "KitCard": card(),
        "KitButton": button(),
        "KitButtonDown": button_down(),
        "KitGround": ground(),
    }
    for name, img in sheets.items():
        save(name, img)
    if "--preview" in sys.argv:
        i = sys.argv.index("--preview")
        preview(sheets, sys.argv[i + 1])


if __name__ == "__main__":
    main()

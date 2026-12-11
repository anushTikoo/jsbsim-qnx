#!/usr/bin/env python3
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


SIZE = 1024
OUTPUT = Path(__file__).resolve().parents[1] / "viewer" / "textures"
rng = np.random.default_rng(57861)


def noise(cells):
    grid = rng.random((cells, cells))
    padded = np.pad(grid, 2, mode="wrap")
    img = Image.fromarray(padded.astype("float32"))
    margin = 2 * SIZE // cells
    img = img.resize((SIZE + 2 * margin, SIZE + 2 * margin), Image.Resampling.BICUBIC)
    return np.asarray(img)[margin:margin + SIZE, margin:margin + SIZE] - 0.5


def save_gray(name, values):
    image = Image.fromarray(np.uint8(np.clip(values, 0, 255)))
    image.save(OUTPUT / name, quality=91, optimize=True)


def pavement():
    grains = rng.normal(0, 1, (SIZE, SIZE))
    pitting = np.maximum(grains - 1.5, 0)
    return 127 + 22 * noise(8) + 33 * noise(64) + 44 * noise(256) + 9 * grains - 23 * pitting


def grass():
    base = 124 + 34 * noise(16) + 36 * noise(64) + 49 * noise(256)
    blade_layer = Image.new("L", (SIZE * 3, SIZE * 3), 128)
    draw = ImageDraw.Draw(blade_layer)
    for x, y, shade in rng.integers([0, 0, 63], [SIZE, SIZE, 192], size=(38000, 3)):
        spread = int(rng.integers(-7, 8))
        length = int(rng.integers(3, 19))
        for shift_x in range(3):
            for shift_y in range(3):
                sx, sy = int(x + shift_x * SIZE), int(y + shift_y * SIZE)
                draw.line((sx, sy, sx + spread, sy - length), fill=int(shade),
                          width=int(rng.integers(1, 3)))
    blades = np.asarray(blade_layer.crop((SIZE, SIZE, SIZE * 2, SIZE * 2)), dtype=float)
    return base + (blades - 128) * 0.58


def leaf_spray():
    size = 512
    image = Image.new("RGBA", (size, size), (48, 66, 32, 0))
    draw = ImageDraw.Draw(image)
    for _ in range(125):
        while True:
            x, y = rng.uniform(-1, 1, 2)
            if (x * x + y * y) < rng.uniform(0.43, 1.0):
                break
        center = np.array([size / 2 + x * 231, size / 2 + y * 231])
        angle = np.arctan2(y, x) + rng.uniform(-1.0, 1.0)
        axis = np.array([np.cos(angle), np.sin(angle)])
        cross = np.array([-axis[1], axis[0]])
        length = rng.uniform(17, 41)
        width = length * rng.uniform(0.32, 0.51)
        t = np.linspace(-1, 1, 16)
        edge = width * np.power(np.maximum(0, 1 - t * t), 0.78)
        tip = center + t[:, None] * axis * length
        sides = np.concatenate((tip + edge[:, None] * cross, (tip - edge[:, None] * cross)[::-1]))
        tone = rng.uniform(0.73, 1.25)
        rgb = tuple(int(c * tone) for c in (83, 105, 49))
        draw.polygon([tuple(p) for p in sides], fill=(*rgb, 255))
        draw.polygon([tuple(p) for p in np.vstack([tip, (tip + edge[:, None] * cross)[::-1]])],
                     fill=(*(int(c * 0.89) for c in rgb), 255))
        draw.line([tuple(tip[2]), tuple(tip[-2])], fill=(102, 117, 65, 255), width=1)
    image.filter(ImageFilter.GaussianBlur(0.43)).save(OUTPUT / "leaf-spray.png", optimize=True)


def smoke():
    y, x = np.mgrid[-1:1:128j, -1:1:128j]
    rough = np.asarray(Image.fromarray((noise(16) + 0.5).astype("float32")).resize((128, 128)))
    radius = np.hypot(x, y)
    alpha = np.clip((0.92 - radius + (rough - 0.5) * 0.28) * 1.5, 0, 1) ** 1.25
    rgb = np.uint8(np.clip(224 + (rough - 0.5) * 68, 0, 255))
    Image.fromarray(np.dstack((rgb, rgb, rgb, np.uint8(alpha * 255)))).save(
        OUTPUT / "smoke.png", optimize=True)


if __name__ == "__main__":
    OUTPUT.mkdir(exist_ok=True)
    save_gray("asphalt.jpg", pavement())
    save_gray("grass.jpg", grass())
    save_gray("terrain.jpg", 128 + 66 * noise(16) + 74 * noise(64) + 41 * noise(256))
    bark = 121 + 78 * noise(16) + 48 * noise(64) + 30 * noise(256)
    streaks = np.repeat(rng.normal(0, 20, SIZE // 4), 4)
    save_gray("bark.jpg", bark + streaks)
    leaf_spray()
    smoke()

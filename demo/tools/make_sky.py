from pathlib import Path

import numpy as np
from PIL import Image


def smooth(low, high, value):
    scaled = np.clip((value - low) / (high - low), 0, 1)
    return scaled * scaled * (3 - 2 * scaled)


def blend(a, b, amount):
    return np.asarray(a) + (np.asarray(b) - np.asarray(a)) * amount[..., None]


def make_sky(path):
    width, height = 3072, 1536
    longitude = (np.arange(width, dtype=np.float32) + 0.5) * (2 * np.pi / width)
    latitude = np.pi / 2 - (np.arange(height, dtype=np.float32) + 0.5) * (np.pi / height)
    vertical = np.sin(latitude)[:, None]
    east = np.cos(latitude)[:, None] * np.sin(longitude)
    north = np.cos(latitude)[:, None] * np.cos(longitude)

    rng = np.random.default_rng(602)
    grid = rng.random((256, 256), dtype=np.float32)

    def noise(x, z):
        ix, iz = np.floor(x).astype(int), np.floor(z).astype(int)
        u, v = x - ix, z - iz
        u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
        row = grid[iz % 256, ix % 256] * (1 - u) + grid[iz % 256, (ix + 1) % 256] * u
        next_row = grid[(iz + 1) % 256, ix % 256] * (1 - u) + grid[(iz + 1) % 256, (ix + 1) % 256] * u
        return row * (1 - v) + next_row * v

    def density(x, z):
        field = np.zeros_like(x)
        for frequency, weight in [(1, 0.49), (2.1, 0.25), (4.67, 0.14), (9.4, 0.07), (19, 0.05)]:
            field += weight * noise(frequency * x, frequency * z + frequency * 8)
        return field

    tilt = np.maximum(vertical + 0.035, 0.052)
    x = 1.75 * east / tilt + 40.0
    z = 1.44 * north / tilt + 92.0
    cloud = density(x, z)
    offset_cloud = density(x + 0.105, z - 0.07)
    tuft = smooth(0.44, 0.74, cloud)
    lit = np.clip(0.78 + 5.1 * (cloud - offset_cloud) - 0.43 * tuft, 0, 1)
    clearings = noise(x * 0.25 + 151.0, z * 0.29 - 82.0)
    coverage = smooth(0.45, 0.65, cloud + 0.30 * (clearings - 0.5)) * smooth(0.009, 0.12, vertical)

    horizon = np.array([0.75, 0.83, 0.87])
    zenith = np.array([0.12, 0.33, 0.60])
    atmosphere = blend(horizon, zenith, smooth(0.0, 0.99, vertical) ** 0.46)
    sunward = np.clip(-0.21 * east + 0.52 * vertical - 0.83 * north, 0, 1)
    atmosphere = blend(atmosphere, [0.98, 0.88, 0.72], (sunward ** 10) * 0.46)
    wisps = smooth(0.57, 0.78, density(0.31 * x + 6.4, 0.76 * z - 81.0))
    atmosphere = blend(atmosphere, [0.83, 0.88, 0.91], wisps * smooth(0.02, 0.17, vertical) * 0.31)
    cloud_color = blend([0.48, 0.53, 0.64], [1.0, 0.976, 0.916], lit)
    cloud_color = blend(atmosphere, cloud_color, 0.96 * coverage)
    image = blend(cloud_color, [0.49, 0.58, 0.53], smooth(0.0, 0.45, -vertical))
    dither = (rng.random((height, width, 1), dtype=np.float32) - 0.5) / 255
    pixels = np.rint(np.clip(image + dither, 0, 1) * 255).astype(np.uint8)
    Image.fromarray(pixels).save(path, optimize=True)


if __name__ == "__main__":
    make_sky(Path(__file__).resolve().parents[1] / "viewer" / "sky.png")

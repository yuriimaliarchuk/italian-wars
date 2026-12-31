"""Фактури бійців: assets/battle/cloth.png, 512×512, стелиться без швів, пів метра на плитку.
r — сукно (зморшки й ворс), g — кована сталь (вм'ятини й подряпини), b — шкіра (тріщинки), a — плями бруду.
Запуск: python3 tools/gen_cloth.py (потрібні numpy і Pillow)."""
import numpy as np
from PIL import Image

N = 512
rng = np.random.default_rng(1503)
fx, fy = np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N)


def noise(lo, hi, stretch=1.0, slope=1.0):
	"""Смуга частот: від lo до hi хвиль на плитку; stretch витягує вздовж y."""
	k = np.hypot(fx, fy * stretch)
	band = np.where((k > 0.5), np.exp(-(lo / np.maximum(k, 1e-6)) ** 4) * np.exp(-(k / hi) ** 4) / np.maximum(k, 1.0) ** slope, 0)
	z = np.fft.ifft2(np.fft.fft2(rng.normal(size=(N, N))) * band).real
	return (z - z.mean()) / z.std()


def unit(z, k=2.4):
	return np.clip(z / (2 * k) + 0.5, 0, 1)


def warp(z, dx, dy):
	y, x = np.mgrid[0:N, 0:N]
	return z[(y + dy).astype(int) % N, (x + dx).astype(int) % N]


yy, xx = np.mgrid[0:N, 0:N]
# сукно: великі м'які заломи, гребені тонші за западини, зверху ткацький рубчик і ворс
crease = -np.abs(warp(noise(3, 9, 0.45), noise(2, 5) * 16, noise(2, 5) * 16))
small = -np.abs(noise(9, 26, 0.7))
twill = np.sin((xx + yy) * 2 * np.pi / 8.0) * 0.5 + np.sin((xx - yy) * 2 * np.pi / 16.0) * 0.2
cloth = unit(crease * 1.0 + small * 0.35 + 0.9 + twill * 0.10 + noise(60, 200, 1, 0.3) * 0.13, 1.7)
# сталь: пласкі вм'ятини від молотка, дрібні подряпини навсібіч
dents = noise(6, 16)
scr = np.zeros((N, N))
for i in range(420):
	x0, y0, an, ln = rng.uniform(0, N), rng.uniform(0, N), rng.uniform(0, np.pi), rng.uniform(12, 90)
	t = np.linspace(0, 1, int(ln * 1.5))
	scr[(y0 + np.sin(an) * t * ln + 3 * t * t).astype(int) % N, (x0 + np.cos(an) * t * ln).astype(int) % N] = rng.uniform(0.4, 1.0)
steel = unit(dents * 0.55 + noise(2, 5) * 0.4 - scr * 1.3 + noise(80, 220, 1, 0.2) * 0.10, 2.0)
# шкіра: сітка тріщин
cr = np.minimum(np.abs(noise(16, 40)), np.abs(noise(16, 40)))
leather = unit(np.minimum(cr, 0.5) * 4.0 - 1.0 + noise(3, 8) * 0.45 + noise(90, 200, 1, 0.2) * 0.12, 2.0)
grime = unit(noise(2, 7) * 0.8 + noise(8, 40) * 0.45, 2.0)
Image.fromarray((np.dstack([cloth, steel, leather, grime]) * 255).astype(np.uint8), "RGBA").save("assets/battle/cloth.png", optimize=True)

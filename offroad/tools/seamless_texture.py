# Обрезать чёрную рамку у картинки из Forge и сделать её бесшовной (повтор без швов).
# Нужны pillow и numpy. Запуск: python3 seamless_texture.py вход.png выход.png
import sys, numpy as np
from PIL import Image
src, dst = sys.argv[1], sys.argv[2]
im = np.asarray(Image.open(src).convert("RGB")).astype(np.float32)
# обрезать чёрную рамку
lum = im.mean(axis=2)
rows = np.where(lum.mean(axis=1) > 25)[0]; cols = np.where(lum.mean(axis=0) > 25)[0]
pad = 6
im = im[rows[0]+pad:rows[-1]-pad, cols[0]+pad:cols[-1]-pad]
s = min(im.shape[0], im.shape[1]); im = im[:s, :s]
im = np.asarray(Image.fromarray(im.astype(np.uint8)).resize((1024, 1024), Image.LANCZOS)).astype(np.float32)
n = 1024
sh = np.roll(np.roll(im, n//2, axis=0), n//2, axis=1)
t = np.abs(np.linspace(-1, 1, n))
edge = np.clip((1 - t) / 0.35, 0, 1)  # 0 у края, 1 к центру
w = np.minimum.outer(edge, edge)[..., None]
out = im * w + sh * (1 - w)
Image.fromarray(np.clip(out, 0, 255).astype(np.uint8)).save(dst)
print(dst, Image.open(dst).size)

#!/usr/bin/env python3
# Склеить превью в лист с подписями: python3 montage.py <dir> [cols] [ref.png ...]
import sys, os, glob
from PIL import Image, ImageDraw
d = sys.argv[1]; cols = int(sys.argv[2]) if len(sys.argv) > 2 else 4
refs = sys.argv[3:]
files = sorted(f for f in glob.glob(os.path.join(d, "*.png")) if not f.endswith("sheet.png"))
T = 300
items = [(Image.open(f).convert("RGB"), os.path.basename(f)[:-4]) for f in files]
items += [(Image.open(r).convert("RGB"), "REF " + os.path.basename(r)) for r in refs]
rows = (len(items) + cols - 1) // cols
sheet = Image.new("RGB", (cols * T, rows * (T + 18)), (40, 40, 48))
dr = ImageDraw.Draw(sheet)
for i, (im, n) in enumerate(items):
    im.thumbnail((T, T))
    x, y = (i % cols) * T, (i // cols) * (T + 18)
    sheet.paste(im, (x + (T - im.width) // 2, y + 18 + (T - im.height) // 2))
    dr.text((x + 4, y + 3), n, fill=(255, 255, 255))
sheet.save(os.path.join(d, "sheet.png"))
print(os.path.join(d, "sheet.png"))

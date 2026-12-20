"""Кольцо ряби для луж в лобби Grimforge (задача Л8): белое тонкое кольцо с мягким ореолом, цвет задаёт игра.
    python3 tools/draw_ripple.py --out assets/fire/ripple_ring.png
"""
import argparse
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import draw_runes as dr  # noqa: E402

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    dr.EDGE = (255, 255, 255)
    dr.CORE = (255, 255, 255)
    cv = dr.Canvas(256)
    pen = dr.Pen(cv, random.Random(1), width=5.0, wobble=0.3, glow_px=10)
    pen.circle(128, 128, 104)
    cv.png(args.out, glow_alpha=0.5)
    print("wrote", args.out)

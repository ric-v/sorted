#!/usr/bin/env python3
"""Draws the app icon for the web, Windows, macOS, iOS and Linux. Android has its own in android/app/src/main/res.

Needs Pillow. Usage: icons.py
"""
import json, math, pathlib
from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent
BACK, RING, COIN, TICK = '#12151C', '#7AA3DC', '#D6B878', '#F1F4FA'


def draw(size, corner=0.0, gap=0.0, zoom=1.35):
    """The logo on its dark ground. corner and gap are shares of the size; zoom makes the logo fill the square more than on Android."""
    n = size * 8 if size <= 64 else size * 4 if size <= 512 else size * 2
    im = Image.new('RGBA', (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    g, inner = n * gap, n * (1 - 2 * gap)
    d.rounded_rectangle((g, g, n - g - 1, n - g - 1), inner * corner, fill=BACK)
    u = inner / 108 * zoom

    def at(x, y): return n / 2 + (x - 54) * u, n / 2 + (y - 54) * u

    def dot(x, y, r, c):
        (a, b), r = at(x, y), r * u
        d.ellipse((a - r, b - r, a + r, b + r), fill=c)

    def line(points, width, c):
        for (x1, y1), (x2, y2) in zip(points, points[1:]):
            for i in range(41): dot(x1 + (x2 - x1) * i / 40, y1 + (y2 - y1) * i / 40, width / 2, c)

    line([(54 + 23 * math.cos(math.radians(a)), 56 + 23 * math.sin(math.radians(a))) for a in range(-48, 229, 3)], 7, RING)
    dot(54, 33.5, 5.5, COIN)
    line([(45.5, 56.5), (51.5, 62.5), (63, 51)], 4.5, TICK)
    return im.resize((size, size), Image.LANCZOS)


def main():
    web = ROOT / 'web'
    draw(64, .24).save(web / 'favicon.png')
    for n in (192, 512):
        draw(n, .24).save(web / 'icons' / f'Icon-{n}.png')
        draw(n, zoom=1.05).save(web / 'icons' / f'Icon-maskable-{n}.png')
    draw(256, .24).save(ROOT / 'windows/runner/resources/app_icon.ico', sizes=[(s, s) for s in (16, 24, 32, 48, 64, 128, 256)])
    draw(256, .24).save(ROOT / 'linux/sorted.png')
    for s in (16, 32, 64, 128, 256, 512, 1024): draw(s, .23, .09).save(ROOT / f'macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_{s}.png')
    ios = ROOT / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
    for i in json.loads((ios / 'Contents.json').read_text())['images']:
        if 'filename' in i: draw(round(float(i['size'].split('x')[0]) * int(i['scale'][0]))).convert('RGB').save(ios / i['filename'])


if __name__ == '__main__': main()

#!/usr/bin/env python3
"""Reduces each PNG it is given to a 256-colour palette, in place.

`screenshots.mjs` runs it on every picture it writes (Sprint 36 F1, I37):
a screenshot of the app is flat colour, text and a few charts, so a
palette of 256 keeps it legible at about a third of its size, and the set
of four variants per picture (two languages, two themes) stays small
enough for a public repository. The output is a PNG of colour type 3
(palette), which `test/portfolixir/docs_screenshots_test.exs` checks.

Usage: python3 priv/demo/quantize_screenshots.py FILE.png [FILE.png ...]

`pngquant` is used when it is installed (its palettes are a little
better); otherwise Pillow's median cut, with no dithering, so flat areas
stay flat, and with its k-means pass, without which a colour few pixels
hold goes to a larger one nearby: an amber "Attention" came out red, the
colour of a problem. Pillow is required in the second case (`pip install
Pillow`).
"""

import os
import shutil
import subprocess
import sys


def with_pngquant(path):
    subprocess.run(
        ["pngquant", "--force", "--skip-if-larger", "--output", path, "256", "--", path],
        check=False,
    )


def with_pillow(path):
    from PIL import Image

    with Image.open(path) as image:
        if image.mode == "P":
            return
        rgb = image.convert("RGB")
    palette = rgb.quantize(
        colors=256,
        method=Image.Quantize.MEDIANCUT,
        kmeans=1,
        dither=Image.Dither.NONE,
    )
    palette.save(path, "PNG", optimize=True)


def main(paths):
    reduce = with_pngquant if shutil.which("pngquant") else with_pillow
    before = after = 0
    for path in paths:
        before += os.path.getsize(path)
        reduce(path)
        # pngquant leaves a file it could not shrink as it was: fall back.
        with open(path, "rb") as handle:
            header = handle.read(26)
        if header[25] != 3:
            with_pillow(path)
        after += os.path.getsize(path)
    print(f"quantized {len(paths)} PNGs: {before} -> {after} bytes")


if __name__ == "__main__":
    main(sys.argv[1:])

#!/usr/bin/env python3
"""Cuts away the hidden insides of stacked slices, so the tablet only draws
the outer ring of each layer (much less overdraw). Writes a "tiles" list of
drawn rectangles (pixels, relative to the slice picture) for every slice.

Usage: python3 tools/trim_slices.py assets/baked
"""
import json, math, sys
import numpy as np
from PIL import Image, ImageFilter

TILE = 16
LEAN_MAX = 1.0      # most screen lean per unit of height (tilt + perspective at the edge)

def erode(mask, m):
    if m <= 0:
        return mask.copy()
    im = Image.fromarray((mask * 255).astype(np.uint8))
    size = 2 * m + 1
    # PIL's MinFilter is slow for big sizes: apply a few smaller passes
    while size > 1:
        s = min(size, 9)
        if s % 2 == 0:
            s -= 1
        im = im.filter(ImageFilter.MinFilter(s))
        size -= (s - 1)
    return np.asarray(im) > 127

def main(d):
    meta = json.load(open(f"{d}/models.json"))
    ppu = meta["ppu"]
    pages = [np.asarray(Image.open(f"{d}/atlas_{i}.png").convert("RGBA"))[:, :, 3] for i in range(meta["pages"])]
    total_before = total_after = 0
    for key, m in meta["models"].items():
        sl = m.get("slices", [])
        if len(sl) < 2:
            continue
        def alpha(s):
            p, x, y, w, h = s["img"]
            return pages[p][y:y + h, x:x + w].astype(np.float32) / 255.0
        n = len(sl)
        top = alpha(sl[-1])
        D = top > 0.9
        for i in range(n - 2, -1, -1):
            a = alpha(sl[i])
            hi = sl[i]["h"]
            lo = sl[i - 1]["h"] if i > 0 else 0.0
            mpx = int(math.ceil((hi - lo + 0.25) * LEAN_MAX * ppu)) + 1
            E = erode(D, mpx)
            H, W = a.shape
            drawn = np.zeros_like(D)
            rects = []
            for ty in range(0, H, TILE):
                run = None
                for tx in range(0, W, TILE):
                    ta = a[ty:ty + TILE, tx:tx + TILE]
                    keep = ta.max() > 0.02 and not E[ty:ty + TILE, tx:tx + TILE].all()
                    if keep:
                        drawn[ty:ty + TILE, tx:tx + TILE] = True
                        th = min(TILE, H - ty)
                        tw = min(TILE, W - tx)
                        if run is not None and run[0] + run[2] == tx:
                            run[2] += tw
                        else:
                            if run is not None:
                                rects.append(run)
                            run = [tx, ty, tw, th]
                    elif run is not None:
                        rects.append(run)
                        run = None
                if run is not None:
                    rects.append(run)
            total_before += W * H
            total_after += sum(r[2] * r[3] for r in rects)
            sl[i]["tiles"] = rects
            D = E | ((a > 0.9) & drawn)
    json.dump(meta, open(f"{d}/models.json", "w"))
    print(f"slice pixels drawn: {total_after / max(total_before, 1):.0%} of before")

if __name__ == "__main__":
    main(sys.argv[1])

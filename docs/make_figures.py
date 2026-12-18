"""Figures for the README, drawn as plain SVG from the numbers in the README (no plotting library).

    python3 docs/make_figures.py      # writes docs/figures/*.svg

Numbers: golden-model instruction counts of the U-Net block benchmark (2026-11-06, default tile:
32 input channels, 4x4 outputs, 8 output channels, 36,864 MACs), `make block-iss`.
"""
import math
from pathlib import Path

OUT = Path(__file__).resolve().parent / "figures"

SURFACE, TEXT, TEXT2, GRID = "#ffffff", "#191919", "#666666", "#e4e4e4"
CONV, REQUANT, POOL, OTHER = "#257de0", "#f47230", "#00b894", "#c8c8c8"
FONT = "font-family=\"-apple-system, 'Segoe UI', Helvetica, Arial, sans-serif\""

# build, label, total, conv, requant, pool
BLOCK = [
    ("block_ref", "RV32I", 4_522_232, 4_478_152, 42_678, 510),
    ("block_mul", "RV32IM (golden model only)", 276_558, 269_797, 5_359, 510),
    ("block_dot4", "dot4", 120_341, 76_261, 42_678, 510),
    ("block_nn", "dot4 + requant + max4", 78_503, 76_261, 1_144, 206),
    ("block_rb", "block_nn + register blocking", 33_324, 31_080, 1_146, 206),
]


def text(x, y, s, size=13, color=TEXT, anchor="start", weight="normal"):
    return (f'<text x="{x:.1f}" y="{y:.1f}" font-size="{size}" fill="{color}" text-anchor="{anchor}" '
            f'font-weight="{weight}" {FONT}>{s}</text>')


def bar(x, y, w, h, color, left_round, right_round, r=4):
    """Horizontal bar segment; rounded corners only on the ends that are data ends."""
    if w <= 0:
        return ""
    r = min(r, w / 2, h / 2)
    rl, rr = (r if left_round else 0), (r if right_round else 0)
    return (f'<path d="M{x + rl:.2f},{y:.2f} H{x + w - rr:.2f} '
            f'Q{x + w:.2f},{y:.2f} {x + w:.2f},{y + rr:.2f} V{y + h - rr:.2f} '
            f'Q{x + w:.2f},{y + h:.2f} {x + w - rr:.2f},{y + h:.2f} H{x + rl:.2f} '
            f'Q{x:.2f},{y + h:.2f} {x:.2f},{y + h - rl:.2f} V{y + rl:.2f} '
            f'Q{x:.2f},{y:.2f} {x + rl:.2f},{y:.2f} Z" fill="{color}"/>')


def block_instructions():
    W, H = 880, 560
    lx = 300            # left edge of the plot area (labels to the left)
    px1 = W - 90        # right edge of the plot area
    s = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" role="img" '
         f'aria-label="U-Net block benchmark: golden-model instructions per build, and the share of convolution, requant and pooling">',
         f'<rect width="{W}" height="{H}" fill="{SURFACE}"/>',
         text(24, 34, "U-Net block benchmark: instructions per build", 17, weight="600"),
         text(24, 56, "Golden-model instruction counts, not core cycles (one tile: 32 input channels, 4x4 outputs, "
                      "8 output channels, 36,864 MACs)", 12, TEXT2)]

    # panel A: total, log scale
    top, row, bh = 100, 34, 16
    s.append(text(24, top - 14, "Total instructions (log scale)", 14, weight="600"))
    lo, hi = 1e4, 1e7
    def xa(v):
        return lx + (math.log10(v) - math.log10(lo)) / (math.log10(hi) - math.log10(lo)) * (px1 - lx)
    bottom = top + row * len(BLOCK)
    for v, lab in ((1e4, "10k"), (1e5, "100k"), (1e6, "1M"), (1e7, "10M")):
        s.append(f'<line x1="{xa(v):.1f}" y1="{top - 4}" x2="{xa(v):.1f}" y2="{bottom - 8}" stroke="{GRID}" stroke-width="1"/>')
        s.append(text(xa(v), bottom + 6, lab, 11, TEXT2, "middle"))
    for i, (b, lab, tot, *_ ) in enumerate(BLOCK):
        y = top + i * row
        s.append(text(lx - 12, y + bh - 3, f"{b}", 13, TEXT, "end", "600"))
        s.append(text(lx - 12, y + bh + 11, lab, 11, TEXT2, "end"))
        x0 = xa(lo)
        s.append(bar(x0, y, xa(tot) - x0, bh, CONV, False, True))
        s.append(text(xa(tot) + 6, y + bh - 3, f"{tot:,}", 12, TEXT))

    # panel B: share of each phase, 100% bars
    top2 = bottom + 64
    s.append(text(24, top2 - 30, "Share of the instructions", 14, weight="600"))
    # legend
    lgx = lx
    for name, col in (("conv", CONV), ("requant", REQUANT), ("pool", POOL), ("other", OTHER)):
        s.append(f'<rect x="{lgx}" y="{top2 - 41}" width="12" height="12" rx="3" fill="{col}"/>')
        s.append(text(lgx + 18, top2 - 30, name, 12, TEXT))
        lgx += 18 + 7 * len(name) + 24
    gap = 2
    for i, (b, lab, tot, conv, req, pool) in enumerate(BLOCK):
        y = top2 + i * row
        s.append(text(lx - 12, y + bh - 3, f"{b}", 13, TEXT, "end", "600"))
        parts = [(conv, CONV), (req, REQUANT), (pool, POOL), (tot - conv - req - pool, OTHER)]
        parts = [(v, c) for v, c in parts if v > 0]
        width = px1 - lx
        x = lx
        for k, (v, c) in enumerate(parts):
            w = v / tot * width
            seg_w = w - (gap if k < len(parts) - 1 else 0)
            s.append(bar(x, y, max(seg_w, 0.8), bh, c, k == 0, k == len(parts) - 1))
            pct = v / tot * 100
            if c in (CONV, REQUANT) and seg_w > 44:
                s.append(text(x + seg_w / 2, y + bh - 3.5, f"{pct:.0f}%", 11, "#ffffff", "middle", "600"))
            x += w
        req_pct = req / tot * 100
        if req_pct < 6:
            s.append(text(px1 + 6, y + bh - 3, f"requant {req_pct:.1f}%", 11, TEXT2))
    s.append(text(24, H - 14, "Source: README, U-Net block benchmark (make block-iss, 2026-11-06). "
                              "docs/make_figures.py", 11, TEXT2))
    s.append("</svg>")
    OUT.mkdir(exist_ok=True)
    (OUT / "block_instructions.svg").write_text("\n".join(s) + "\n", encoding="utf-8")


if __name__ == "__main__":
    block_instructions()
    print("wrote", OUT / "block_instructions.svg")

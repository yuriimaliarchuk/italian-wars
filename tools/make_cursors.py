#!/usr/bin/env python3
"""Малює початкові курсори в ui/cursors/*.png (40×40). Потрібен cairosvg. Свої картинки просто клади замість цих."""
import cairosvg, os
OUT = os.path.join(os.path.dirname(__file__), "..", "ui", "cursors")
INK, PAPER, RED, GOLD, GREEN, GREY = "#2a1d12", "#efe2c0", "#b8382a", "#d9a53a", "#6f9440", "#9a9184"

def line(d, col, w=3, edge=3):
    return f'<path d="{d}" fill="none" stroke="{INK}" stroke-width="{w+edge}" stroke-linecap="round" stroke-linejoin="round"/><path d="{d}" fill="none" stroke="{col}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"/>'
def shape(d, col): return f'<path d="{d}" fill="{col}" stroke="{INK}" stroke-width="2" stroke-linejoin="round"/>'
ARROW = shape("M4 4 L4 27 L10.5 21.5 L15 31 L20 28.6 L15.6 19.6 L24 19 Z", PAPER)
def sight(col): return line("M20 9 A11 11 0 1 1 19.99 9", col, 2.6) + line("M20 3 V13 M20 27 V37 M3 20 H13 M27 20 H37", col, 2.6) + f'<circle cx="20" cy="20" r="2.2" fill="{col}" stroke="{INK}"/>'
def turn(): return line("M31 13 A13 13 0 1 0 33 22", GOLD, 3.2) + shape("M35 6 L34 17 L24.5 12 Z", GOLD)
def sword(m): return f'<g transform="{m}">' + shape("M18.4 4 L20 1.5 L21.6 4 L21.6 25 L18.4 25 Z", "#d9dde0") + line("M14 26 H26", GOLD, 2.4, 2.4) + line("M20 27 V34", "#7a4a26", 2.8, 2.4) + "</g>"
C = {
 "arrow": ARROW,
 "select": ARROW + f'<circle cx="29" cy="29" r="6" fill="{GOLD}" stroke="{INK}" stroke-width="2"/>',
 "add": ARROW + line("M29 23 V35 M23 29 H35", GREEN, 3.4),
 "button": shape("M13 5 Q15.5 2 18 5 L18 17 L20 15.5 Q22.5 14.5 23.5 17 Q26 15.4 27.4 18 Q30.4 17 31 20.5 L31 28 Q30 34 26 36 L18 36 Q14 34 11.5 29 L7 22 Q8 18.6 11.4 20.6 L13 22.6 Z", PAPER),
 "move": line("M20 4 V24", PAPER, 4) + shape("M20 36 L10 22 L20 26 L30 22 Z", GREEN),
 "attack": sword("rotate(45 20 20)") + sword("rotate(-45 20 20)"),
 "shoot": sight(RED), "far": sight(GREY),
 "no": line("M20 7 A13 13 0 1 1 19.99 7", RED, 4) + line("M11 11 L29 29", RED, 4),
 "carry": line("M20 6 V34 M6 20 H34", GOLD, 3) + "".join(f'<g transform="rotate({a} 20 20)">' + shape("M20 1.5 L26 9.5 H14 Z", GOLD) + "</g>" for a in (0, 90, 180, 270)),
 "turn": turn(),
 "box": line("M7 15 V7 H15 M25 7 H33 V15 M33 25 V33 H25 M15 33 H7 V25", PAPER, 3) + line("M20 16 V24 M16 20 H24", PAPER, 2),
}
os.makedirs(OUT, exist_ok=True)
for k, v in C.items():
    cairosvg.svg2png(bytestring=f'<svg xmlns="http://www.w3.org/2000/svg" width="40" height="40">{v}</svg>'.encode(), write_to=os.path.join(OUT, k + ".png"))

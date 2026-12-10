# run: python3 tools/make_ui_textures.py ui/textures
# generates the Windows 98 style 9-slice textures and caption-button glyphs.
import sys
from PIL import Image
out = sys.argv[1]
W, LG, G, DG, K = (255,255,255,255), (223,223,223,255), (192,192,192,255), (128,128,128,255), (0,0,0,255)
T = (0,0,0,0)

def bevel(name, size, outer_tl, outer_br, inner_tl, inner_br, fill=G):
    im = Image.new("RGBA", (size, size), fill)
    for i in range(size):
        # inner ring first so the outer ring wins the corners
        im.putpixel((i, 1), inner_tl); im.putpixel((1, i), inner_tl)
        im.putpixel((i, size-2), inner_br); im.putpixel((size-2, i), inner_br)
    for i in range(size):
        im.putpixel((i, 0), outer_tl); im.putpixel((0, i), outer_tl)
        im.putpixel((i, size-1), outer_br); im.putpixel((size-1, i), outer_br)
    # bottom-left / top-right corner pixels belong to the dark edge
    im.putpixel((0, size-1), outer_br); im.putpixel((size-1, 0), outer_br)
    im.putpixel((1, size-2), inner_br); im.putpixel((size-2, 1), inner_br)
    im.save(f"{out}/{name}.png")

bevel("button_normal", 8, W, K, LG, DG)
bevel("button_pressed", 8, K, W, DG, LG)
bevel("window_frame", 8, LG, K, W, DG)
bevel("frame_sunken", 8, DG, W, K, LG)

# shallow sunken (taskbar clock): 1px grey top-left, white bottom-right
im = Image.new("RGBA", (6, 6), G)
for i in range(6):
    im.putpixel((i, 0), DG); im.putpixel((0, i), DG)
    im.putpixel((i, 5), W); im.putpixel((5, i), W)
im.putpixel((5, 0), W); im.putpixel((0, 5), W)
im.save(f"{out}/status_sunken.png")

# taskbar: light line, white line, then grey
im = Image.new("RGBA", (4, 4), G)
for x in range(4):
    im.putpixel((x, 0), LG); im.putpixel((x, 1), W)
im.save(f"{out}/taskbar.png")

# dotted focus rectangle, inset 3px
im = Image.new("RGBA", (10, 10), T)
for i in range(3, 7):
    if i % 2 == 1:
        for (x, y) in [(i, 3), (i, 6), (3, i), (6, i)]:
            im.putpixel((x, y), K)
im.save(f"{out}/focus.png")

def glyph(name, w, h, pixels):
    im = Image.new("RGBA", (w, h), T)
    for p in pixels: im.putpixel(p, K)
    im.save(f"{out}/{name}.png")

glyph("glyph_minimize", 8, 7, [(x, y) for x in range(1, 7) for y in (5, 6)])
box = lambda x0, y0, x1, y1: [(x, y) for x in range(x0, x1+1) for y in range(y0, y1+1)
    if x in (x0, x1) or y in (y0, y1, y0+1)]
glyph("glyph_maximize", 9, 9, box(0, 0, 8, 8))
back = box(2, 0, 7, 4)
front = box(0, 3, 5, 7)
front_area = {(x, y) for x in range(0, 6) for y in range(3, 8)}
glyph("glyph_restore", 8, 8, [p for p in back if p not in front_area] + front)
xs = []
for i in range(7):
    xs += [(i, i), (i+1, i), (6-i, i), (7-i, i)]
glyph("glyph_close", 8, 7, xs)

# slider thumb: a small raised button
im = Image.new("RGBA", (9, 16), G)
for x in range(9):
    im.putpixel((x, 0), W); im.putpixel((x, 1), LG if 0 < x < 8 else im.getpixel((x, 1)))
    im.putpixel((x, 15), K); im.putpixel((x, 14), DG if 0 < x < 8 else im.getpixel((x, 14)))
for y in range(16):
    im.putpixel((0, y), W if y < 15 else K); im.putpixel((8, y), K)
    if 0 < y < 15:
        im.putpixel((1, y), LG if y < 14 else DG); im.putpixel((7, y), DG)
im.save(f"{out}/slider_thumb.png")

# speaker icon, with sound waves (on) or a red x (muted)
Y, R = (255, 255, 0, 255), (255, 0, 0, 255)
def speaker():
    im = Image.new("RGBA", (16, 16), T)
    for y in range(6, 10):
        for x in range(1, 5):
            im.putpixel((x, y), K if x in (1,) or y in (6, 9) else G)
    for i, x in enumerate(range(5, 9)):
        for y in range(5 - i, 11 + i):
            im.putpixel((x, y), K if y in (5 - i, 10 + i) or x == 8 else Y)
    return im
im = speaker()
for (x, y) in [(10, 6), (10, 7), (10, 8), (10, 9), (12, 4), (13, 5), (13, 6), (13, 7), (13, 8), (13, 9), (13, 10), (12, 11)]:
    im.putpixel((x, y), K)
im.save(f"{out}/speaker.png")
im = speaker()
for i in range(6):
    im.putpixel((10 + i, 5 + i), R); im.putpixel((15 - i, 5 + i), R)
im.save(f"{out}/speaker_muted.png")

# white sunken panel (list views, email bodies)
bevel("frame_sunken_white", 8, DG, W, K, LG, fill=W)

# thumbs up: green fill, black outline, darker finger lines
GR, GD, GL = (40, 200, 60, 255), (20, 120, 30, 255), (140, 240, 140, 255)
N = 24
mask = set()
def rect(x0, y0, x1, y1):
    for x in range(x0, x1 + 1):
        for y in range(y0, y1 + 1):
            mask.add((x, y))
rect(2, 11, 6, 21)      # sleeve
rect(8, 10, 20, 21)     # fist
rect(9, 3, 13, 10)      # thumb
rect(10, 2, 12, 2)      # thumb tip
rect(14, 8, 15, 10)     # thumb joint
mask.discard((8, 10)); mask.discard((20, 10)); mask.discard((20, 21)); mask.discard((8, 21))
im = Image.new("RGBA", (N, N), T)
for (x, y) in mask:
    im.putpixel((x, y), GR)
for (x, y) in list(mask):
    for dx, dy in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
        p = (x + dx, y + dy)
        if p not in mask and 0 <= p[0] < N and 0 <= p[1] < N:
            im.putpixel(p, K)
# gap between sleeve and fist
for y in range(11, 22):
    im.putpixel((7, y), K)
# finger lines on the fist
for y in (13, 16, 19):
    for x in range(15, 21):
        im.putpixel((x, y), GD)
# highlights
for y in range(4, 10):
    im.putpixel((10, y), GL)
for x in range(9, 14):
    im.putpixel((x, 11), GL)
for y in range(12, 21):
    im.putpixel((3, y), GL)
im.save(f"{out}/thumbs_up.png")

# 16x16 trash can icon
def from_art(name, art, colors):
    rows = art.strip("\n").split("\n")
    im = Image.new("RGBA", (16, 16), T)
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch in colors:
                im.putpixel((x, y), colors[ch])
    im.save(f"{out}/{name}.png")


TRASH = """
......####......
.....#....#.....
.##############.
.#wwwwwwwwwwww#.
.##############.
..#wgwgwgwgwg#..
..#wgwgwgwgwg#..
..#wgwgwgwgwg#..
..#wgwgwgwgwg#..
..#wgwgwgwgwg#..
..#wgwgwgwgwg#..
..#wgwgwgwgwg#..
..#wgwgwgwgwg#..
..#gggggggggg#..
...##########...
................
"""
from_art("icon_trash", TRASH, {"#": K, "w": W, "g": DG})

# toggle switch, 40x20: a sunken track with a raised thumb. off = thumb left on grey, on = thumb right on green
def toggle(name, on):
    w, h = 40, 20
    im = Image.new("RGBA", (w, h), G)
    fill = (0, 160, 0, 255) if on else W
    for x in range(w):
        for y in range(h):
            if x in (0,) or y in (0,):
                c = DG
            elif x == w - 1 or y == h - 1:
                c = W
            elif x == 1 or y == 1:
                c = K
            elif x == w - 2 or y == h - 2:
                c = LG
            else:
                c = fill
            im.putpixel((x, y), c)
    x0 = 20 if on else 2
    tw, th = 18, 16
    for x in range(tw):
        for y in range(th):
            px, py = x0 + x, 2 + y
            if x == tw - 1 or y == th - 1:
                c = K
            elif x == 0 or y == 0:
                c = W
            elif x == tw - 2 or y == th - 2:
                c = DG
            elif x == 1 or y == 1:
                c = LG
            else:
                c = G
            im.putpixel((px, py), c)
    # grip lines on the thumb
    for gx in (x0 + 6, x0 + 9, x0 + 12):
        for gy in range(6, 14):
            im.putpixel((gx, gy), DG)
            im.putpixel((gx + 1, gy), W)
    im.save(f"{out}/{name}.png")
toggle("toggle_off", False)
toggle("toggle_on", True)

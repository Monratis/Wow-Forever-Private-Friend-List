"""Draws the screens dumped by tools/layout.lua (dist/layout/*.json) as pictures: dist/layout/png/<language>.png,
one sheet per language with every window. Not the game's real art - boxes, texts and colors in the right places and
sizes, to see at a glance that everything has its place. Needs Pillow (pip install pillow).
Run from the addon folder: python tools/render_layout.py"""
import glob
import json
import os
import re

from PIL import Image, ImageDraw, ImageFont

STATES = ["list", "settings", "menu", "picker", "suggest", "toasts", "invite"]
FONT_FILE = next((f for f in ["C:/Windows/Fonts/arial.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"]
                  if os.path.exists(f)), None)
_fonts = {}


def font(size):
    if size not in _fonts:
        _fonts[size] = ImageFont.truetype(FONT_FILE, size) if FONT_FILE else ImageFont.load_default()
    return _fonts[size]


def runs(text):
    """'|cffRRGGBBred|r rest' -> [(text, color)], textures shown as a small square."""
    text = re.sub(r"\|T.-\|t", "\u25a0", text)
    text = re.sub(r"\|T[^|]*\|t", "\u25a0", text)
    out, color, pos = [], None, 0
    for m in re.finditer(r"\|c([0-9a-fA-F]{8})|\|r", text):
        if m.start() > pos:
            out.append((text[pos:m.start()], color))
        color = ("#" + m.group(1)[2:]) if m.group(1) else None
        pos = m.end()
    if pos < len(text):
        out.append((text[pos:], color))
    return out


def draw_sheet(lang):
    pieces = []
    for state in STATES:
        path = "dist/layout/%s-%s.json" % (lang, state)
        if not os.path.exists(path):
            continue
        items = json.load(open(path, encoding="utf-8"))
        boxes = [i for i in items if "l" in i]
        if not boxes:
            continue
        x0 = min(i["l"] for i in boxes) - 10
        x1 = max(i["r"] for i in boxes) + 10
        y1 = max(i["t"] for i in boxes) + 10
        y0 = min(i["b"] for i in boxes) - 10
        popup = [i for i in items if i.get("kind") == "Popup"]
        extra = 110 if popup else 0
        w, h = int(x1 - x0), int(y1 - y0) + 24 + extra
        img = Image.new("RGB", (max(w, 420), h), "#26313a")
        d = ImageDraw.Draw(img)
        d.text((8, 4), "%s - %s" % (lang, state), fill="#9aa1ad", font=font(13))

        def box(i):
            return (i["l"] - x0, y1 - i["t"] + 24, i["r"] - x0, y1 - i["b"] + 24)

        # windows first (largest boxes), then controls, then texts
        order = {"Frame": 0, "Texture": 1, "Button": 2, "CheckButton": 2, "EditBox": 2, "Slider": 2, "FontString": 3}
        for i in sorted(boxes, key=lambda i: (order.get(i["kind"], 1), -(i["r"] - i["l"]) * (i["t"] - i["b"]))):
            b = box(i)
            if b[2] - b[0] < 1 or b[3] - b[1] < 1:
                continue
            k, tex = i["kind"], i.get("texture") or ""
            if k == "Frame" and (b[2] - b[0]) > 150 and (b[3] - b[1]) > 20 and i.get("win") and not i.get("text"):
                if (b[2] - b[0]) * (b[3] - b[1]) > 6000:
                    d.rectangle(b, fill="#0c0d10", outline="#9e8f70")
            elif k == "Button" and i.get("text"):
                d.rectangle(b, fill="#5e0e08", outline="#c9a24a")
            elif k == "EditBox":
                d.rectangle(b, fill="#000000", outline="#7a6a4a")
            elif k == "CheckButton":
                s = min(b[2] - b[0], b[3] - b[1], 16)
                cy = (b[1] + b[3]) / 2
                r = (b[0] + 2, cy - s / 2 + 2, b[0] + s, cy + s / 2)
                d.rectangle(r, fill="#ffd100" if i.get("checked") else "#111111", outline="#8a7a5a")
            elif k == "Slider":
                cy = (b[1] + b[3]) / 2
                d.rectangle((b[0], cy - 3, b[2], cy + 3), fill="#111111", outline="#555555")
            elif k == "Texture" and ("StatusIcon" in tex):
                color = {"Online": "#3ad04f", "Away": "#f2c018", "DnD": "#e43a2a"}.get(
                    next((c for c in ["Online", "Away", "DnD"] if c in tex), ""), "#6f6f6f")
                d.ellipse(b, fill=color)
            elif k == "Texture" and "Classes-Circles" in tex:
                d.ellipse(b, fill="#c8b48a", outline="#000000")
            if i.get("text") and k in ("FontString", "Button"):
                size = int(i.get("size") or 12) + 1
                tx = b[0] if k == "FontString" else b[0] + 6
                ty = b[1] if k == "FontString" else (b[1] + b[3]) / 2 - size / 2 - 1
                maxw = b[2] - tx
                col = "#ffffff" if k == "FontString" else "#ffd100"
                if i.get("color"):
                    c = i["color"]
                    col = "#%02x%02x%02x" % tuple(int(max(0, min(1, v)) * 255) for v in c[:3])
                xpos, line = tx, 0
                for t, c in runs(i["text"]):
                    for word in re.split(r"(\s+)", t):
                        wlen = d.textlength(word, font=font(size))
                        if xpos + wlen > tx + maxw + 1 and xpos > tx and k == "FontString" and (b[3] - b[1]) > size * 1.6:
                            xpos, line = tx, line + 1
                        d.text((xpos, ty + line * (size + 2)), word, fill=c or col, font=font(size))
                        xpos += wlen
                if i.get("cut"):
                    d.rectangle(b, outline="#ff3030")
        if popup:
            py = h - extra + 5
            d.rectangle((10, py, img.width - 10, h - 8), fill="#0c0d10", outline="#9e8f70")
            for n, line in enumerate(popup[0]["text"].split("\n")):
                d.text((20, py + 8 + n * 16), line, fill="#ffffff", font=font(13))
        pieces.append(img)
    if not pieces:
        return None
    width = max(p.width for p in pieces)
    sheet = Image.new("RGB", (width, sum(p.height for p in pieces) + 10 * len(pieces)), "#1b2229")
    y = 0
    for p in pieces:
        sheet.paste(p, (0, y))
        y += p.height + 10
    os.makedirs("dist/layout/png", exist_ok=True)
    out = "dist/layout/png/%s.png" % lang
    sheet.save(out)
    return out


if __name__ == "__main__":
    langs = sorted({os.path.basename(p).split("-")[0] for p in glob.glob("dist/layout/*.json")})
    for lang in langs:
        print(draw_sheet(lang))

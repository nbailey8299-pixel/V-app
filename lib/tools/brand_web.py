"""Brands the generated Flutter web files: name, colours and V icons.

Run after `flutter create --platforms web` and before `flutter build web`.
Needs Pillow (pip install pillow). Usage: python3 tools/brand_web.py
"""
import json
import os
import re

from PIL import Image, ImageDraw

WEB = "web"
ASPECT = 1.5519
COLOR = (237, 237, 235)

SHAPES = [
    [
        (0.0000, 0.0024), (0.0473, 0.0296), (0.0932, 0.0703),
        (0.1348, 0.1238), (0.1745, 0.1917), (0.2120, 0.2764),
        (0.3937, 0.7292), (0.4678, 0.9241), (0.4931, 0.9992),
        (0.5543, 0.8554), (0.6541, 0.6470), (0.8791, 0.2117),
        (0.7514, 0.2572), (0.7478, 0.2612), (0.6238, 0.5439),
        (0.4956, 0.8594), (0.2187, 0.0016),
    ],
    [
        (0.9995, 0.0008), (0.7808, 0.0016), (0.7174, 0.1246),
        (0.5347, 0.4617), (0.6083, 0.4265), (0.7324, 0.1965),
        (0.9192, 0.1278),
    ],
]


def make_icon(size, logo_frac, path):
    scale = 4
    big = size * scale
    img = Image.new("RGB", (big, big), (0, 0, 0))
    draw = ImageDraw.Draw(img)
    w = big * logo_frac
    h = w / ASPECT
    x0 = (big - w) / 2
    y0 = (big - h) / 2
    for shape in SHAPES:
        draw.polygon([(x0 + x * w, y0 + y * h) for x, y in shape], fill=COLOR)
    img.resize((size, size), Image.LANCZOS).save(path)


def patch_manifest():
    path = os.path.join(WEB, "manifest.json")
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    data["name"] = "V"
    data["short_name"] = "V"
    data["description"] = "V - your social gaming app"
    data["background_color"] = "#000000"
    data["theme_color"] = "#000000"
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2)


def patch_index():
    path = os.path.join(WEB, "index.html")
    with open(path, encoding="utf-8") as f:
        html = f.read()
    html = re.sub(r"<title>.*?</title>", "<title>V</title>", html)
    html = re.sub(
        r'(<meta name="apple-mobile-web-app-title" content=")[^"]*(")',
        r"\1V\2", html)
    html = re.sub(
        r'(<meta name="description" content=")[^"]*(")',
        r"\1V - your social gaming app\2", html)
    if "name=\"theme-color\"" not in html:
        extra = (
            '<meta name="theme-color" content="#000000">\n'
            '  <style>html,body{background:#000;}</style>\n'
        )
        html = html.replace("</head>", "  " + extra + "</head>", 1)
    with open(path, "w", encoding="utf-8") as f:
        f.write(html)


def main():
    icons = os.path.join(WEB, "icons")
    os.makedirs(icons, exist_ok=True)
    make_icon(192, 0.62, os.path.join(icons, "Icon-192.png"))
    make_icon(512, 0.62, os.path.join(icons, "Icon-512.png"))
    make_icon(192, 0.46, os.path.join(icons, "Icon-maskable-192.png"))
    make_icon(512, 0.46, os.path.join(icons, "Icon-maskable-512.png"))
    make_icon(64, 0.70, os.path.join(WEB, "favicon.png"))
    patch_manifest()
    patch_index()
    print("Branded web files: name V, black theme, V icons.")


if __name__ == "__main__":
    main()
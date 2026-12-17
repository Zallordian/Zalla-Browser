#!/usr/bin/env python3
"""Recolors the Z ribbon from the Jungle icon into Sahara, Lantern, and Monsoon app icons."""
import os
from PIL import Image, ImageDraw

ROOT = os.path.join(os.path.dirname(__file__), "..", "Zalla", "Assets.xcassets")
SOURCE = os.path.join(ROOT, "AppIconJungle.appiconset", "zalla-jungle-1024.png")


def ribbon_mask(image):
    pixels = image.load()
    width, height = image.size
    mask = Image.new("L", image.size, 0)
    out = mask.load()
    shade = Image.new("L", image.size, 0)
    tones = shade.load()
    for y in range(height):
        for x in range(width):
            r, g, b = pixels[x, y][:3]
            if g > 40 and g > r + 8 and g > b + 8:
                out[x, y] = 255
                tones[x, y] = min(255, int(g * 1.15))
    return mask, shade


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def background(size, top, bottom):
    image = Image.new("RGB", (size, size))
    draw_px = image.load()
    for y in range(size):
        t = y / (size - 1)
        color = lerp(top, bottom, t)
        for x in range(size):
            draw_px[x, y] = color
    return image


def paint(name, top, bottom, shadow, highlight, decorate, behind=True):
    source = Image.open(SOURCE).convert("RGB")
    mask, shade = ribbon_mask(source)
    canvas = background(1024, top, bottom)
    if behind:
        decorate(ImageDraw.Draw(canvas, "RGBA"))
    ribbon = Image.new("RGB", source.size)
    tones = shade.load()
    px = ribbon.load()
    for y in range(1024):
        for x in range(1024):
            t = tones[x, y] / 255
            px[x, y] = lerp(shadow, highlight, t)
    canvas.paste(ribbon, mask=mask)
    if not behind:
        decorate(ImageDraw.Draw(canvas, "RGBA"))
    icon_dir = os.path.join(ROOT, f"AppIcon{name}.appiconset")
    os.makedirs(icon_dir, exist_ok=True)
    canvas.save(os.path.join(icon_dir, f"zalla-{name.lower()}-1024.png"))
    preview = os.path.join(ROOT, f"IconPreview{name}.imageset")
    os.makedirs(preview, exist_ok=True)
    canvas.resize((120, 120), Image.Resampling.LANCZOS).save(os.path.join(preview, f"icon-preview-{name.lower()}-2x.png"))
    canvas.resize((180, 180), Image.Resampling.LANCZOS).save(os.path.join(preview, f"icon-preview-{name.lower()}-3x.png"))
    contents = """{
  "images": [
    {
      "filename": "zalla-%s-1024.png",
      "idiom": "universal",
      "platform": "ios",
      "size": "1024x1024"
    }
  ],
  "info": { "author": "xcode", "version": 1 }
}
""" % name.lower()
    with open(os.path.join(icon_dir, "Contents.json"), "w") as handle:
        handle.write(contents)
    preview_json = """{
  "images": [
    { "idiom": "universal", "filename": "icon-preview-%s-2x.png", "scale": "2x" },
    { "idiom": "universal", "filename": "icon-preview-%s-3x.png", "scale": "3x" }
  ],
  "info": { "author": "xcode", "version": 1 }
}
""" % (name.lower(), name.lower())
    with open(os.path.join(preview, "Contents.json"), "w") as handle:
        handle.write(preview_json)


def sahara(draw):
    draw.ellipse((760, 90, 980, 310), fill=(243, 197, 110, 90))
    draw.polygon([(0, 760), (280, 620), (560, 790), (1024, 680), (1024, 1024), (0, 1024)], fill=(212, 160, 78, 70))


def lantern(draw):
    for x, y in ((78, 78), (860, 86), (850, 820)):
        draw.rounded_rectangle((x, y, x + 64, y + 96), radius=22, fill=(255, 196, 110, 210))


def monsoon(draw):
    for index in range(14):
        x = 40 + index * 70
        y = 80 + (index % 5) * 90
        draw.line((x, y, x + 28, y + 70), fill=(190, 210, 235, 110), width=4)


if __name__ == "__main__":
    paint("Sahara", (92, 58, 28), (28, 16, 10), (120, 68, 28), (255, 224, 160), sahara)
    paint("Lantern", (90, 32, 22), (22, 10, 8), (140, 58, 28), (255, 214, 150), lantern, behind=False)
    paint("Monsoon", (28, 48, 92), (8, 14, 28), (70, 96, 150), (214, 228, 246), monsoon)

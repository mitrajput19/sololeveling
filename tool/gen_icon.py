"""Draws ARISE's original app icon (glowing gate + rising blade).
Run: python tool/gen_icon.py  (needs Pillow). Writes iOS + Android icons."""
import math, os
from PIL import Image, ImageDraw, ImageFilter

S = 1024
ROOT = os.path.join(os.path.dirname(__file__), "..")

def layer():
    return Image.new("RGBA", (S, S), (0, 0, 0, 0))

def glow(img, r):
    return img.filter(ImageFilter.GaussianBlur(r))

# Background: deep navy radial wash.
bg = Image.new("RGB", (S, S), (5, 7, 13))
wash = layer(); d = ImageDraw.Draw(wash)
for i in range(60, 0, -1):
    r = S * 0.75 * i / 60
    a = int(110 * (1 - i / 60) ** 1.6)
    d.ellipse([S/2-r, S*0.48-r, S/2+r, S*0.48+r], fill=(40, 30, 140, a))
bg.paste(wash, (0, 0), wash)

c = (S / 2, S * 0.5)
R = S * 0.33

def ring(width, color):
    l = layer(); d = ImageDraw.Draw(l)
    d.ellipse([c[0]-R, c[1]-R, c[0]+R, c[1]+R], outline=color, width=width)
    return l

# Gate ring: wide soft glow + bright core.
for blur, w, col in [(40, 50, (61, 139, 255, 200)), (14, 22, (90, 160, 255, 255)),
                     (0, 8, (210, 235, 255, 255))]:
    l = ring(w, col)
    if blur: l = glow(l, blur)
    bg.paste(l, (0, 0), l)

# Inner runes: tick marks around the ring.
l = layer(); d = ImageDraw.Draw(l)
for i in range(36):
    a = i / 36 * 2 * math.pi
    r0, r1 = R * 0.80, R * (0.86 if i % 3 else 0.9)
    d.line([c[0]+math.cos(a)*r0, c[1]+math.sin(a)*r0,
            c[0]+math.cos(a)*r1, c[1]+math.sin(a)*r1],
           fill=(120, 180, 255, 200), width=5)
bg.paste(l, (0, 0), l)

# Rising blade / chevron "A" breaking out of the gate.
def blade(fill):
    l = layer(); d = ImageDraw.Draw(l)
    top = (c[0], S * 0.12)
    d.polygon([top, (c[0]+S*0.07, S*0.62), (c[0], S*0.56), (c[0]-S*0.07, S*0.62)],
              fill=fill)
    # chevron wings
    w = S * 0.05
    for side in (-1, 1):
        d.polygon([(c[0]+side*S*0.10, S*0.60), (c[0]+side*S*0.24, S*0.80),
                   (c[0]+side*(S*0.24-w), S*0.80), (c[0]+side*(S*0.10-w*0.2), S*0.66)],
                  fill=fill)
    return l

g = glow(blade((140, 110, 255, 255)), 30); bg.paste(g, (0, 0), g)
b = blade((235, 245, 255, 255)); bg.paste(b, (0, 0), b)

# Sparks.
l = layer(); d = ImageDraw.Draw(l)
import random; random.seed(3)
for _ in range(40):
    x, y = random.uniform(S*0.15, S*0.85), random.uniform(S*0.15, S*0.9)
    r = random.uniform(2, 7)
    d.ellipse([x-r, y-r, x+r, y+r], fill=(170, 210, 255, random.randint(90, 220)))
g = glow(l, 2); bg.paste(g, (0, 0), g)

ios = os.path.join(ROOT, "ios/Runner/Assets.xcassets/AppIcon.appiconset")
for f in os.listdir(ios):
    if f.endswith(".png"):
        px = float(f.split("-")[2].split("x")[0])
        mult = int(f.split("@")[1][0])
        bg.resize((round(px*mult),)*2, Image.LANCZOS).save(os.path.join(ios, f))
res = os.path.join(ROOT, "android/app/src/main/res")
for name, px in [("mdpi", 48), ("hdpi", 72), ("xhdpi", 96), ("xxhdpi", 144), ("xxxhdpi", 192)]:
    p = os.path.join(res, f"mipmap-{name}", "ic_launcher.png")
    if os.path.isdir(os.path.dirname(p)):
        bg.resize((px, px), Image.LANCZOS).save(p)
bg.save(os.path.join(ROOT, "tool/icon_preview.png"))

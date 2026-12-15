#!/usr/bin/env python3
"""Generate ExposeKit's app icon. Original artwork, no third-party assets."""
import subprocess
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
ICONSET = ROOT / "Resources" / "AppIcon.iconset"
ICNS = ROOT / "Resources" / "AppIcon.icns"
SIZE = 1024


def lerp(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(4))


def make_icon() -> Image.Image:
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)

    # Rounded background with a vertical gradient.
    top = (34, 38, 58, 255)
    bottom = (13, 15, 24, 255)
    for y in range(SIZE):
        draw.line([(0, y), (SIZE, y)], fill=lerp(top, bottom, y / SIZE))

    mask = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, SIZE - 1, SIZE - 1], radius=224, fill=255)
    img.putalpha(mask)

    # Soft glow behind the cards.
    glow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([120, 180, 904, 900], fill=(76, 132, 255, 34))
    img.alpha_composite(glow)

    def card(box, fill, outline=None, radius=34):
        shadow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
        sd = ImageDraw.Draw(shadow)
        sd.rounded_rectangle(
            [box[0] + 8, box[1] + 14, box[2] + 8, box[3] + 14],
            radius=radius,
            fill=(0, 0, 0, 90),
        )
        img.alpha_composite(shadow)
        d = ImageDraw.Draw(img)
        d.rounded_rectangle(box, radius=radius, fill=fill, outline=outline, width=4)

    # Three Mission Control-style thumbnails.
    card([150, 214, 590, 600], (250, 251, 255, 246), (150, 180, 255, 255))
    card([628, 214, 890, 420], (250, 251, 255, 220))
    card([150, 634, 890, 820], (250, 251, 255, 220))

    # A tiny blue accent bar inside the large card.
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([190, 254, 550, 268], radius=7, fill=(122, 162, 255, 235))
    d.rounded_rectangle([190, 300, 500, 314], radius=7, fill=(36, 43, 66, 40))
    d.rounded_rectangle([190, 338, 530, 352], radius=7, fill=(36, 43, 66, 28))
    d.rounded_rectangle([190, 376, 470, 390], radius=7, fill=(36, 43, 66, 22))

    # White close circle straddling the top-left corner of the large card.
    cx, cy, r = 150, 214, 74
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(255, 255, 255, 255))
    d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=(0, 0, 0, 20), width=3)
    arm = 26
    grey = (105, 110, 120, 255)
    d.line([(cx - arm, cy - arm), (cx + arm, cy + arm)], fill=grey, width=13)
    d.line([(cx - arm, cy + arm), (cx + arm, cy - arm)], fill=grey, width=13)
    for x, y in [(cx - arm, cy - arm), (cx + arm, cy + arm), (cx - arm, cy + arm), (cx + arm, cy - arm)]:
        d.ellipse([x - 6.5, y - 6.5, x + 6.5, y + 6.5], fill=grey)

    return img


def main():
    base = make_icon()
    ICONSET.mkdir(parents=True, exist_ok=True)
    for name, size in {
        "icon_16x16.png": 16,
        "icon_16x16@2x.png": 32,
        "icon_32x32.png": 32,
        "icon_32x32@2x.png": 64,
        "icon_128x128.png": 128,
        "icon_128x128@2x.png": 256,
        "icon_256x256.png": 256,
        "icon_256x256@2x.png": 512,
        "icon_512x512.png": 512,
        "icon_512x512@2x.png": 1024,
    }.items():
        base.resize((size, size), Image.LANCZOS).save(ICONSET / name)
    base.save(ROOT / "Resources" / "AppIcon-1024.png")
    subprocess.run(["iconutil", "-c", "icns", str(ICONSET), "-o", str(ICNS)], check=True)
    print(f"wrote {ICONSET}")
    print(f"wrote {ICNS}")
    print(f"wrote {ROOT / 'Resources/AppIcon-1024.png'}")


if __name__ == "__main__":
    main()

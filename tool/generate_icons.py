from PIL import Image, ImageDraw, ImageFont
from pathlib import Path

root = Path(r"C:\Dev\MNEMO\mnemo_app")
font_path = root / "assets" / "fonts" / "Manrope-Bold.ttf"
green = (22, 107, 90, 255)
green_dark = (14, 79, 67, 255)


def gradient(size):
    img = Image.new("RGBA", (size, size), green)
    top = Image.new("RGBA", (size, size), green)
    bottom = Image.new("RGBA", (size, size), green_dark)
    mask = Image.new("L", (size, size))
    mask_draw = ImageDraw.Draw(mask)
    for y in range(size):
        mask_draw.line((0, y, size, y), fill=int(255 * y / max(1, size - 1)))
    img = Image.composite(bottom, top, mask)
    return img


def icon(size, maskable=False, radius_ratio=0.225):
    base = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    shape = gradient(size)
    mask = Image.new("L", (size, size), 0)
    md = ImageDraw.Draw(mask)
    if maskable:
        md.rectangle((0, 0, size, size), fill=255)
    else:
        md.rounded_rectangle((0, 0, size - 1, size - 1), radius=int(size * radius_ratio), fill=255)
    base.paste(shape, (0, 0), mask)

    draw = ImageDraw.Draw(base)
    scale = 0.46 if maskable else 0.58
    font = ImageFont.truetype(str(font_path), int(size * scale))
    draw.text((size * 0.5, size * 0.485), "m", font=font, fill=(255, 255, 255, 255), anchor="mm")
    # petit point sable : rappelle la couleur d'accent de l'application
    dot = size * (0.032 if maskable else 0.038)
    cx, cy = size * (0.735 if maskable else 0.745), size * (0.295 if maskable else 0.27)
    draw.ellipse((cx - dot, cy - dot, cx + dot, cy + dot), fill=(231, 185, 107, 255))
    return base


sizes = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
for name, px in sizes.items():
    icon(px * 4).resize((px, px), Image.LANCZOS).save(
        root / "android" / "app" / "src" / "main" / "res" / f"mipmap-{name}" / "ic_launcher.png"
    )

icon(1024).save(root / "store_icon.png")

web = root / "web"
(web / "icons").mkdir(exist_ok=True)
icon(192).save(web / "icons" / "Icon-192.png")
icon(512).save(web / "icons" / "Icon-512.png")
icon(192, maskable=True).save(web / "icons" / "Icon-maskable-192.png")
icon(512, maskable=True).save(web / "icons" / "Icon-maskable-512.png")
icon(64).save(web / "favicon.png")
print("icons written")

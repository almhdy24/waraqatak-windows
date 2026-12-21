"""Restore the alpha of the white-matted launcher corners with Pillow."""
from pathlib import Path
from PIL import Image

root = Path(__file__).resolve().parent.parent
image = Image.open(root / "assets/icon/app_icon.png").convert("RGBA")
width, height = image.size
assert width == height
# Only the exterior of the rounded tile has a white matte. The paper stays white.
base = image.getpixel((width // 2, 5))[:3]
for y in range(width // 4):
    for x in range(width // 4):
        for i, j in ((x, y), (width-1-x, y), (x, height-1-y), (width-1-x, height-1-y)):
            red = image.getpixel((i, j))[0]
            alpha = min(255, round((255-red)*255/(255-base[0])))
            image.putpixel((i, j), (*base, alpha))
target = root / "windows/runner/resources/app_icon.ico"
sizes = [(n,n) for n in (16,24,32,48,64,128,256)]
image.save(target, sizes=sizes)
icon = Image.open(target).ico
assert icon.sizes() == set(sizes)
for size in sizes:
    assert icon.getimage(size).getchannel("A").getextrema() == (0, 255)

"""Draws the app icon and writes Resources/AppIcon.icns. Needs Pillow."""
from pathlib import Path

from PIL import Image, ImageDraw

SCALE = 2  # drawn larger, then reduced for smooth edges
SIZE = 1024 * SCALE


def box(left, top, right, bottom):
    return [value * SCALE for value in (left, top, right, bottom)]


image = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
draw = ImageDraw.Draw(image)
draw.rounded_rectangle(box(100, 100, 924, 924), radius=185 * SCALE, fill=(200, 40, 45, 255))

white = (255, 255, 255, 255)
line = 40 * SCALE
# Speech on the left becomes lines of text on the right.
draw.rounded_rectangle(box(250, 255, 410, 545), radius=80 * SCALE, fill=white)
draw.arc(box(190, 345, 470, 635), start=0, end=180, fill=white, width=line)
draw.rounded_rectangle(box(310, 620, 350, 740), radius=20 * SCALE, fill=white)
draw.rounded_rectangle(box(240, 720, 420, 760), radius=20 * SCALE, fill=white)
for top, right in [(330, 820), (430, 760), (530, 820), (630, 700)]:
    draw.rounded_rectangle(box(550, top, right, top + 44), radius=22 * SCALE, fill=white)

image = image.resize((1024, 1024), Image.LANCZOS)
target = Path(__file__).parent.parent / "Resources" / "AppIcon.icns"
target.parent.mkdir(exist_ok=True)
image.save(target, sizes=[(n, n) for n in (16, 32, 64, 128, 256, 512, 1024)])

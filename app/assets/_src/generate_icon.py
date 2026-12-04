"""Process Insight Toolの透過PNGとWindows用ICOを、Pillowで生成する。"""

from pathlib import Path

from PIL import Image, ImageDraw


SIZE = 256
SCALE = 4
ICO_SIZES = (16, 24, 32, 48, 64, 128, 256)
NAVY_TOP = (28, 57, 91)
NAVY_BOTTOM = (14, 32, 59)
FRAME = (48, 79, 112, 255)
AXES = (49, 81, 113, 255)
SIGNAL = (113, 228, 224, 255)
INSIGHT = (241, 255, 254, 255)


def pixels(*coordinates):
    return tuple(round(coordinate * SCALE) for coordinate in coordinates)


def draw_tile():
    side = SIZE * SCALE
    mask = Image.new("L", (side, side))
    ImageDraw.Draw(mask).rounded_rectangle(pixels(7, 7, 249, 249), 57 * SCALE, fill=255)

    tile = Image.new("RGBA", (side, side))
    draw = ImageDraw.Draw(tile)
    for y in range(side):
        fraction = y / (side - 1)
        color = tuple(round(top + (bottom - top) * fraction) for top, bottom in zip(NAVY_TOP, NAVY_BOTTOM))
        draw.line((0, y, side, y), fill=(*color, 255))
    tile.putalpha(mask)
    return tile


def draw_dot(draw, center, radius, color):
    x, y = center
    draw.ellipse(pixels(x - radius, y - radius, x + radius, y + radius), fill=color)


def render_icon():
    tile = draw_tile()
    draw = ImageDraw.Draw(tile)
    draw.rounded_rectangle(pixels(9, 9, 247, 247), 55 * SCALE, outline=FRAME, width=3 * SCALE)
    draw.line([pixels(51, 64), pixels(51, 202), pixels(205, 202)], fill=AXES, width=5 * SCALE, joint="curve")

    points = [(66, 168), (103, 124), (137, 145), (184, 82)]
    draw.line([pixels(*point) for point in points], fill=SIGNAL, width=16 * SCALE, joint="curve")
    for point in points[:-1]:
        draw_dot(draw, point, 12, SIGNAL)
    draw_dot(draw, points[-1], 27, SIGNAL)
    draw_dot(draw, points[-1], 16, NAVY_TOP + (255,))
    draw_dot(draw, points[-1], 7.5, INSIGHT)
    return tile


def main():
    asset_folder = Path(__file__).resolve().parent.parent
    artwork = render_icon()
    png = artwork.resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    png.save(asset_folder / "pitool-icon.png", optimize=True)
    png.save(asset_folder / "pitool-icon.ico", sizes=[(size, size) for size in ICO_SIZES])


if __name__ == "__main__":
    main()

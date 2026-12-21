"""Parse everything under art/: sprites, pixel fonts, ridge profiles, masks."""
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / "art"

# char -> palette index (see art/PALETTE.txt)
CHARS = {
    "O": 0, "S": 1, "J": 2, "j": 3, "P": 4,
    "K": 5, "B": 6, "b": 7, "H": 8, "W": 9, "R": 10,
    "M": 11, "C": 12, "c": 13, "Y": 14,
}

# Placeholder palette, mirrored in source/Palette.mc. Index 2/3 are replaced at
# runtime by the user's theme colour and its shadow.
PALETTE = [
    0x14181A,  # 0 outline
    0xE8C49C,  # 1 skin
    0xEDE6D2,  # 2 jacket (theme)
    0xB3AD9B,  # 3 jacket shadow
    0x8A9A94,  # 4 trousers
    0x3A3028,  # 5 boots
    0xC9C2AC,  # 6 backpack
    0xE6E0CC,  # 7 backpack highlight
    0xEDE6D2,  # 8 hat
    0xDCE8E4,  # 9 snow
    0xD52B1E,  # 10 Swiss red
    0xA8B2BC,  # 11 steel (ice axe)
    0x2E6FA8,  # 12 rope
    0x6BA6D8,  # 13 rope, lit side
    0xF0B040,  # 14 sun
]


def _lines(name):
    out = []
    for line in (ART / name).read_text().split("\n"):
        if line.startswith("#"):
            continue
        out.append(line)
    while out and out[-1].strip() == "":
        out.pop()
    return out


def load(name):
    """A sprite, as a list of equal-length strings."""
    rows = _lines(name)
    width = max(len(r) for r in rows)
    return [r.ljust(width, ".") for r in rows]


def runs(rows):
    """Run-length encode a sprite -> [(x, y, w, palette_index), ...].

    One draw call per horizontal colour run instead of one per cell.
    """
    out = []
    for y, row in enumerate(rows):
        x = 0
        while x < len(row):
            c = row[x]
            if c == ".":
                x += 1
                continue
            if c not in CHARS:
                raise ValueError("unknown art char %r on row %d" % (c, y))
            w = 1
            while x + w < len(row) and row[x + w] == c:
                w += 1
            out.append((x, y, w, CHARS[c]))
            x += w
    return out


def rects(rows):
    """Merge the run-length rows into 2D rectangles -> [(x, y, w, h, ci)].

    A run that repeats on the next row at the same place and colour is the
    same rectangle, and one rectangle is one draw call instead of two. The
    height goes in three bits of the packed Number, so a rectangle stops at
    eight rows: a fourth bit would push the literal past the signed 32-bit
    range Monkey C allows.
    """
    pending = {}
    out = []
    for (x, y, w, ci) in runs(rows):
        key = (x, w, ci)
        open_rect = pending.get(key)
        if open_rect is not None and open_rect[1] + open_rect[3] == y \
                and open_rect[3] < 8:
            open_rect[3] += 1
            continue
        if open_rect is not None:
            out.append(open_rect)
        pending[key] = [x, y, w, 1, ci]
    out += pending.values()
    return [tuple(r) for r in out]


def size(rows):
    return len(rows[0]), len(rows)


def load_font(name):
    """A pixel font -> {char: (width, [(x, y, w), ...])}, single colour."""
    glyphs = {}
    for line in _lines(name):
        line = line.strip()
        if not line.startswith("@"):
            continue
        char, bits = line[1:].split(" ", 1)
        if char == "_":
            char = " "
        rows = bits.split("/")
        width = max(len(r) for r in rows)
        rl = []
        for y, row in enumerate(rows):
            x = 0
            while x < len(row):
                if row[x] != "1":
                    x += 1
                    continue
                w = 1
                while x + w < len(row) and row[x + w] == "1":
                    w += 1
                rl.append((x, y, w))
                x += w
        glyphs[char] = (width, rl)
    return glyphs


def font_height(glyphs):
    return max(max((y for _, y, _ in rl), default=0) for _, rl in glyphs.values()) + 1


def load_profile(name):
    """A ridge silhouette -> [(x, y), ...] control points, 0..1."""
    pts = []
    for line in _lines(name):
        line = line.strip()
        if not line:
            continue
        x, y = line.split(",")
        pts.append((float(x), float(y)))
    return pts


def profile_at(pts, fx):
    """Linearly interpolated height of a profile at horizontal fraction fx."""
    if fx <= pts[0][0]:
        return pts[0][1]
    for i in range(1, len(pts)):
        if fx <= pts[i][0]:
            x0, y0 = pts[i - 1]
            x1, y1 = pts[i]
            if x1 == x0:
                return y1
            return y0 + (y1 - y0) * (fx - x0) / (x1 - x0)
    return pts[-1][1]


def load_mask(name, char):
    """One tone of a face mask -> [(x, y, w), ...] runs in mask coordinates,
    plus the mask's own size."""
    rows = [l for l in _lines(name) if l.strip()]
    out = []
    for y, row in enumerate(rows):
        x = 0
        while x < len(row):
            if row[x] != char:
                x += 1
                continue
            w = 1
            while x + w < len(row) and row[x + w] == char:
                w += 1
            out.append((x, y, w))
            x += w
    return out, len(rows[0]), len(rows)


SYNODIC_DAYS = 29.530588853
MOON_SHAPES = ["moon_crescent.txt", "moon_half.txt", "moon_gibbous.txt", "moon_full.txt"]


def moon_phase(days_since_reference):
    """-> (sprite index 0-3, mirrored). Waxing is lit on the right.

    Eight phases: new, waxing crescent, first quarter, waxing gibbous, full,
    waning gibbous, last quarter, waning crescent. New draws nothing.
    """
    age = days_since_reference % SYNODIC_DAYS
    eighth = int(age / SYNODIC_DAYS * 8 + 0.5) % 8
    if eighth == 0:
        return None, False
    if eighth <= 4:
        return [None, 0, 1, 2, 3][eighth], False
    return [None, None, None, None, None, 2, 1, 0][eighth], True


def outline(rows, lit="1"):
    """Hollow out a glyph: keep only lit cells touching an unlit one.

    Always-on rendering needs features one cell thick, so that a shift of two
    cells clears every pixel it lit the minute before.
    """
    h = len(rows)
    w = max(len(r) for r in rows)
    out = []
    for y, row in enumerate(rows):
        line = []
        for x in range(w):
            c = row[x] if x < len(row) else "."
            if c != lit:
                line.append(".")
                continue
            edge = False
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if not (0 <= ny < h and 0 <= nx < len(rows[ny])) or rows[ny][nx] != lit:
                    edge = True
                    break
            line.append(lit if edge else ".")
        out.append("".join(line))
    return out

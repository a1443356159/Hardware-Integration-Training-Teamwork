"""Build the FPGA ROMs from the indexed PNG and the editable wave table."""

import csv
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets"


def export_sprites():
    with Image.open(ASSETS / "sprites.png") as sheet:
        if sheet.mode != "P" or sheet.size != (128, 128) or sheet.getextrema()[1] > 15:
            raise ValueError("Expected a 128x128 indexed PNG with indices 0 through 15")
        values = []
        for row in range(4):
            for frame in range(4):
                tile = sheet.crop((32 * frame, 32 * row, 32 * frame + 32, 32 * row + 32))
                values.extend(tile.getdata())
    (ASSETS / "sprites.mem").write_text(
        "".join(" ".join(f"{value:x}" for value in values[i:i+32]) + "\n"
                for i in range(0, len(values), 32)),
        encoding="ascii",
    )


def export_waves():
    kinds = {"scout": 0, "wing": 1, "elite": 2}
    words = []
    previous_frame = -1
    with (ASSETS / "waves.csv").open(newline="", encoding="utf-8-sig") as source:
        for row in csv.DictReader(source):
            frame, x = int(row["frame"]), int(row["x"])
            if not previous_frame < frame < 1800 or not 72 <= x <= 247:
                raise ValueError(f"Invalid or out-of-order wave: {row}")
            words.append((frame << 10) | (x << 2) | kinds[row["kind"]])
            previous_frame = frame
    if not words or len(words) > 31:
        raise ValueError("The wave table must contain 1 to 31 entries")
    words.extend([2047 << 10] * (32 - len(words)))
    (ASSETS / "waves.mem").write_text(
        "".join(f"{word:06x}\n" for word in words), encoding="ascii"
    )


if __name__ == "__main__":
    export_sprites()
    export_waves()

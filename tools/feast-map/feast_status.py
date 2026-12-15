"""Report which Feast client data patches a game installation has.

Prints one word: `none` (neither patch), `map` (the territory row, but not
all of the duty rows) or `duty` (everything). A game update can replace some
patched pages and keep others, which shows as `map`. Changes nothing.
"""
import argparse
from pathlib import Path

import feast_map as archive
from prepare_feast_duty import read_value

TERRITORY = 745
INSTANCE_CONTENT = 40022
DUTY = 476


def row_value(game, sheet, page, row, column):
    header = archive.unpack_standard(archive.read_slot(game, f"exd/{sheet}.exh")[0])
    data = archive.unpack_standard(archive.read_slot(game, f"exd/{page}")[0])
    return read_value(header, data, row, column)


def status(game):
    archive.require((game / "ffxivgame.ver").read_text().strip() == archive.BUILD,
                    "Unsupported client build")
    if not row_value(game, "territorytype", "territorytype_1.exd", TERRITORY, 1):
        return "none"
    duty = (row_value(game, "territorytype", "territorytype_1.exd", TERRITORY, 10) == DUTY
            and row_value(game, "instancecontent", "instancecontent_0.exd",
                          INSTANCE_CONTENT, 8) == DUTY
            and all(row_value(game, "contentfindercondition",
                              f"contentfindercondition_0_{lang}.exd", DUTY, 1) == TERRITORY
                    for lang in ["en", "ja", "de", "fr"]))
    return "duty" if duty else "map"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game", type=Path, required=True)
    print(status(parser.parse_args().game))

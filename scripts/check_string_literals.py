#!/usr/bin/env python3

# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

"""Check that app copy and the String Catalogs agree.

Copy lives under semantic keys in the area catalogues and is read through
generated symbols (see doc/localisation.md). Two things drift without anyone
noticing, so this reports both:

- A literal such as `Text("Foo")` still compiles and shows English, but never
  reaches a catalogue, so it would ship untranslated. The compiler records every
  such literal in the build's .stringsdata.
- Xcode doesn't track manual keys, so a key no code uses any more stays in the
  catalogue and keeps being sent to translators.

It can't see English passed to a plain `String` parameter (AppKit titles,
`NSAlert`, a helper's `label: String`); review and doc/localisation.md cover those.

Usage: check_string_literals.py <DerivedData path of a Debug or test build>
"""

import glob
import json
import os
import re
import sys
from pathlib import Path

APP = Path(__file__).resolve().parents[1] / "TransmissionSwift"
# App Intents extracts parameter summaries itself; they can't take a key.
ALLOWED = {("Localizable", "Get torrents on ${server}")}
# Keyed App Intents metadata carries its own table and default value.
KEYED_TABLES = {"Intents"}


def extracted_literals(derived_data: str) -> set[str] | None:
    pattern = os.path.join(
        derived_data, "**/TransmissionSwift.build/**/arm64/*.stringsdata"
    )
    files = [
        p
        for p in glob.glob(pattern, recursive=True)
        if not Path(p).stem.startswith("GeneratedStringSymbols_")
    ]
    if not files:
        return None
    found = set()
    for path in files:
        data = json.loads(Path(path).read_text(encoding="utf-8"))
        for table, entries in data["tables"].items():
            if table in KEYED_TABLES or table == "AppShortcuts":
                continue
            for entry in entries:
                if (table, entry["key"]) not in ALLOWED:
                    line = entry.get("location", {}).get("startingLine", "?")
                    found.add(f"{Path(path).stem}.swift:{line}: {entry['key']!r}")
    return found


def symbol_name(key: str) -> str:
    head, *tail = [part for part in re.split(r"[^A-Za-z0-9]+", key) if part]
    return (
        head[0].lower()
        + head[1:]
        + "".join(part[0].upper() + part[1:] for part in tail)
    )


def unused_keys() -> list[str]:
    source = "\n".join(p.read_text(encoding="utf-8") for p in APP.rglob("*.swift"))
    unused = []
    for catalogue in sorted(APP.glob("*.xcstrings")):
        table = catalogue.stem
        if table == "Localizable":
            continue
        for key, entry in json.loads(catalogue.read_text(encoding="utf-8"))[
            "strings"
        ].items():
            if entry.get("extractionState") != "manual":
                continue
            by_symbol = re.search(
                rf"\.{table}\.{re.escape(symbol_name(key))}\b", source
            )
            by_key = f'"{key}"' in source  # keyed App Intents metadata
            if not by_symbol and not by_key:
                unused.append(f"{table}: {key}")
    return unused


def main(derived_data: str) -> int:
    literals = extracted_literals(derived_data)
    if literals is None:
        print(f"No .stringsdata under {derived_data}; build the app (Debug) first.")
        return 2
    unused = unused_keys()
    if literals:
        print(
            "English literals that never reach a catalogue:",
            *sorted(literals),
            sep="\n  ",
        )
        print(
            "Add each to an area catalogue and use the generated symbol, or use Text(verbatim:) for data.\n"
        )
    if unused:
        print("Catalogue keys no code uses:", *unused, sep="\n  ")
        print("Delete them, or use them where the copy belongs.")
    return 1 if literals or unused else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))

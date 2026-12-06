"""Diagnose a PNAD year whose person file fails validation.

Usage (from the project folder):
    python scripts/diagnose_layout.py 2004

Prints the layout files found in the ZIP, the column positions used for the key fields,
the value counts of sex and the unusual age values, and the first raw line of the data file.
"""
import importlib.util
import sys
import zipfile
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("prep", ROOT / "scripts" / "01_prepare_pnad.py")
prep = importlib.util.module_from_spec(spec)
spec.loader.exec_module(prep)

year = int(sys.argv[1]) if len(sys.argv) > 1 else 2004
raw = ROOT / "data" / "raw"
path = prep.select_archive(raw, year)
print(f"Archive: {path}")
with zipfile.ZipFile(path) as archive:
    data, candidates = prep.find_record(archive, year, "person")
    print(f"Data file: {data.filename} ({data.file_size:,} bytes)")
    print("Layout candidates:", [c.filename for c in candidates])
    for entry in candidates:
        layout = prep.parse_layout(archive.read(entry))
        hit = len(set(layout) & set(prep.PERSON_CODES))
        print(f"  {entry.filename}: {len(layout)} fields parsed, {hit} of {len(prep.PERSON_CODES)} needed")
    layouts = [prep.parse_layout(archive.read(entry)) for entry in candidates]
    layout = max(layouts, key=lambda item: len(set(item) & set(prep.PERSON_CODES)), default={})
    for code in ["V0101", "V0102", "V0103", "V0301", "V0302", "V8005", "V0402", "V4729"]:
        print(f"  {code}: positions (0-based start, end) = {layout.get(code)}")
    with archive.open(data) as handle:
        first = handle.readline().decode("latin-1").rstrip("\r\n")
    print(f"First data line (length {len(first)}):\n{first}")

# Read only the fields we need, without the validation step.
with zipfile.ZipFile(path) as archive:
    data, candidates = prep.find_record(archive, year, "person")
    layouts = [prep.parse_layout(archive.read(entry)) for entry in candidates]
    layout = max(layouts, key=lambda item: len(set(item) & set(prep.PERSON_CODES)))
    cols = {"V0302": "sex", "V8005": "age"}
    with archive.open(data) as handle:
        frame = pd.read_fwf(handle, colspecs=[layout[c] for c in cols], names=list(cols.values()),
                            header=None, dtype=str, encoding="latin-1")
frame = frame.apply(pd.to_numeric, errors="coerce")
print("\nSex value counts:\n", frame["sex"].value_counts(dropna=False).head(10))
bad = frame.loc[~frame["age"].between(0, 120), "age"]
print(f"\nAges outside 0-120: {len(bad)} of {len(frame):,} ({len(bad) / len(frame):.4%})")
print(bad.value_counts(dropna=False).head(10))
print("\nAge summary:\n", frame["age"].describe())

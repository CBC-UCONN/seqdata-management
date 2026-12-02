#!/usr/bin/env python3
"""
Match bcl-convert Top_Unknown_Barcodes.csv rows against a database of known indexes.
i7 and i5 are looked up INDEPENDENTLY (they need not belong to the same known ID).

Known-index CSVs (any *.csv in the database directory) must have columns: id,i7,i5

Override cycles (optional, e.g. "I8N2;I8N2" or "Y151;I8N2;I8N2;Y151"):
  Only the segments containing 'I' are used; the first is treated as index 1 (i7),
  the second as index 2 (i5). Within a segment, I = keep base, N/U/Y = skip base.
  The known indexes are reduced to the 'I' positions before comparing.
  Without --override-cycles, the first <observed index length> bases of each known
  index are used.

Output: rows from the undetermined file where i7 and/or i5 matched a known index,
sorted by '# Reads' (descending), with these columns appended:
  matched_on      i7, i5, or both
  i7_matched_ids  known IDs whose i7 matches (';' separated)
  i5_matched_ids  known IDs whose i5 matches (';' separated)
  i5_match_type   as-is or revcomp (only when i5 matched)
  same_id         yes/no/'' - for 'both' matches, whether i7 and i5 share a known ID
"""

import argparse
import csv
import re
import sys
from pathlib import Path

COMPLEMENT = str.maketrans("ACGTNacgtn", "TGCANtgcan")
TOKEN_RE = re.compile(r"([A-Za-z])(\d+)")


def revcomp(seq: str) -> str:
    return seq.translate(COMPLEMENT)[::-1]


def parse_override_cycles(pattern: str):
    """Return (mask_i7, mask_i5) as lists of (op, length); mask_i5 may be None."""
    index_masks = []
    for segment in pattern.split(";"):
        segment = segment.strip()
        if not segment:
            continue
        if re.sub(r"[A-Za-z]\d+", "", segment):
            sys.exit(f"Invalid override cycles segment: '{segment}'")
        tokens = [(op.upper(), int(n)) for op, n in TOKEN_RE.findall(segment)]
        if any(op == "I" for op, _ in tokens):
            index_masks.append(tokens)
    if not index_masks:
        sys.exit("Override cycles pattern contains no index (I) reads")
    if len(index_masks) > 2:
        sys.exit("Override cycles pattern contains more than two index reads")
    return index_masks[0], (index_masks[1] if len(index_masks) > 1 else None)


def mask_length(mask) -> int:
    return sum(n for op, n in mask if op == "I")


def apply_mask(seq: str, mask):
    """Keep only the 'I' positions; return None if seq is too short for the mask."""
    pos, out = 0, []
    for op, n in mask:
        if pos + n > len(seq):
            return None
        if op == "I":
            out.append(seq[pos:pos + n])
        pos += n
    return "".join(out)


def load_database(db_dir: Path, recursive: bool):
    files = sorted(db_dir.rglob("*.csv") if recursive else db_dir.glob("*.csv"))
    if not files:
        sys.exit(f"No CSV files found in {db_dir}")
    entries = []  # (id, i7, i5)
    for f in files:
        with open(f, newline="", encoding="utf-8-sig") as fh:
            reader = csv.DictReader(fh)
            if not reader.fieldnames:
                continue
            cols = {c.strip().lower(): c for c in reader.fieldnames}
            if not {"id", "i7", "i5"} <= cols.keys():
                print(f"Skipping {f.name}: missing id/i7/i5 columns", file=sys.stderr)
                continue
            for row in reader:
                entries.append((
                    row[cols["id"]].strip(),
                    row[cols["i7"]].strip().upper(),
                    row[cols["i5"]].strip().upper(),
                ))
    print(f"Loaded {len(entries)} known indexes from {len(files)} file(s)", file=sys.stderr)
    return entries


def build_lookup(entries, field: int, mask):
    """Map masked index sequence -> list of ids. field: 1 = i7, 2 = i5."""
    lookup = {}
    for entry in entries:
        key = apply_mask(entry[field], mask)
        if key is None:
            continue
        ids = lookup.setdefault(key, [])
        if entry[0] not in ids:
            ids.append(entry[0])
    return lookup


def check_length(name, observed, mask):
    if mask_length(mask) != len(observed):
        sys.exit(f"{name} '{observed}' has length {len(observed)} but the mask "
                 f"gives {mask_length(mask)} index bases")


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("undetermined", type=Path, help="Top_Unknown/Undetermined_Barcodes.csv")
    ap.add_argument("-d", "--db-dir", type=Path, required=True,
                    help="Directory of known-index CSVs (id,i7,i5)")
    ap.add_argument("-o", "--output", type=Path, help="Output CSV (default: stdout)")
    ap.add_argument("-c", "--override-cycles", help='e.g. "I8N2;I8N2"')
    ap.add_argument("-r", "--recursive", action="store_true",
                    help="Search the database directory recursively")
    ap.add_argument("--check-revcomp-i5", action="store_true",
                    help="If the observed i5 doesn't match as-is, also try its reverse complement")
    ap.add_argument("--require-both", action="store_true",
                    help="Only output rows where BOTH i7 and i5 match a known index "
                         "(not necessarily the same one)")
    args = ap.parse_args()

    entries = load_database(args.db_dir, args.recursive)
    fixed_masks = parse_override_cycles(args.override_cycles) if args.override_cycles else None

    with open(args.undetermined, newline="", encoding="utf-8-sig") as fh:
        reader = csv.DictReader(fh)
        fieldnames = list(reader.fieldnames or [])
        for required in ("index", "# Reads"):
            if required not in fieldnames:
                sys.exit(f"Undetermined file is missing column '{required}'")
        has_i2 = "index2" in fieldnames
        rows = list(reader)

    i7_cache, i5_cache = {}, {}
    hits = []
    for row in rows:
        obs1 = row["index"].strip().upper()
        obs2 = (row.get("index2") or "").strip().upper() if has_i2 else ""

        if fixed_masks:
            mask1, mask2 = fixed_masks
        else:
            mask1 = [("I", len(obs1))]
            mask2 = [("I", len(obs2))] if obs2 else None

        check_length("Index", obs1, mask1)
        if obs2:
            if mask2 is None:
                sys.exit("Observed index2 present but override cycles has no second index read")
            check_length("Index2", obs2, mask2)

        # i7
        k1 = tuple(mask1)
        if k1 not in i7_cache:
            i7_cache[k1] = build_lookup(entries, 1, mask1)
        i7_ids = i7_cache[k1].get(obs1, [])

        # i5
        i5_ids, i5_type = [], ""
        if obs2 and mask2 is not None:
            k2 = tuple(mask2)
            if k2 not in i5_cache:
                i5_cache[k2] = build_lookup(entries, 2, mask2)
            i5_ids = i5_cache[k2].get(obs2, [])
            if i5_ids:
                i5_type = "as-is"
            elif args.check_revcomp_i5:
                i5_ids = i5_cache[k2].get(revcomp(obs2), [])
                if i5_ids:
                    i5_type = "revcomp"

        if not i7_ids and not i5_ids:
            continue
        if args.require_both and not (i7_ids and i5_ids):
            continue

        same_id = ""
        if i7_ids and i5_ids:
            same_id = "yes" if set(i7_ids) & set(i5_ids) else "no"

        out = dict(row)
        out["matched_on"] = "both" if (i7_ids and i5_ids) else ("i7" if i7_ids else "i5")
        out["i7_matched_ids"] = ";".join(i7_ids)
        out["i5_matched_ids"] = ";".join(i5_ids)
        out["i5_match_type"] = i5_type
        out["same_id"] = same_id
        hits.append(out)

    hits.sort(key=lambda r: int(r["# Reads"]), reverse=True)

    out_fields = fieldnames + ["matched_on", "i7_matched_ids", "i5_matched_ids",
                               "i5_match_type", "same_id"]
    out_fh = open(args.output, "w", newline="") if args.output else sys.stdout
    try:
        writer = csv.DictWriter(out_fh, fieldnames=out_fields, lineterminator="\n")
        writer.writeheader()
        writer.writerows(hits)
    finally:
        if args.output:
            out_fh.close()

    print(f"{len(hits)} of {len(rows)} undetermined barcodes matched a known i7 and/or i5",
          file=sys.stderr)


if __name__ == "__main__":
    main()
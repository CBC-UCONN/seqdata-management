#!/usr/bin/env python3
"""
Reverse-complement the index2 column in a bcl-convert samplesheet.
Outputs a new samplesheet with '_rc_index2' appended to the filename.

Usage: python rc_index2.py <samplesheet.csv>
"""

import sys
import csv
import os

COMPLEMENT = str.maketrans("ACGTacgt", "TGCAtgca")


def reverse_complement(seq):
    return seq.translate(COMPLEMENT)[::-1]


def rc_index2(input_path):
    output_path = os.path.splitext(input_path)[0] + "_rc_index2.csv"

    with open(input_path, newline="") as infile, open(output_path, "w", newline="") as outfile:
        # Pass through any header lines before [Data] section
        pre_data_lines = []
        data_lines = []
        in_data = False

        for line in infile:
            if line.strip().startswith("[Data]"):
                in_data = True
                pre_data_lines.append(line)  # keep [Data] line in pre-data section
                continue
            if in_data:
                data_lines.append(line)
            else:
                pre_data_lines.append(line)

        for line in pre_data_lines:
            outfile.write(line)

        reader = csv.DictReader(data_lines)
        if "index2" not in reader.fieldnames:
            print("ERROR: 'index2' column not found in samplesheet.")
            sys.exit(1)

        writer = csv.DictWriter(outfile, fieldnames=reader.fieldnames, lineterminator="\n")
        writer.writeheader()

        for row in reader:
            original = row["index2"]
            row["index2"] = reverse_complement(original)
            print(f"{row['Sample_ID']}: {original} -> {row['index2']}")
            writer.writerow(row)

    print(f"\nCorrected samplesheet written to: {output_path}")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print(f"Usage: {sys.argv[0]} <samplesheet.csv>")
        sys.exit(1)
    rc_index2(sys.argv[1])

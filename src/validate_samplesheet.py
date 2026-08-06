#!/usr/bin/env python3
import argparse
import csv
from pathlib import Path

script_dir = Path(__file__).resolve().parent

def parse_metadata(metadata_path):
    with open(metadata_path) as fh:
        reader = csv.DictReader(line for line in fh if line.strip())
        required_cols = {"Project_ID"}
        missing = required_cols - set(reader.fieldnames)
        if missing:
            raise ValueError(
                f"Metadata file missing required columns {sorted(missing)}: {metadata_path}")
        return list(reader)

def parse_samplesheet(samplesheet_path):
    with open(samplesheet_path) as fh:
        # Skip to the [Data] section
        for line in fh:
            if line.strip().startswith("[Data]"):
                break
        # Read the data section
        reader = csv.DictReader(line for line in fh if line.strip())
        required_cols = {"Sample_ID", "Sample_Project", "index", "index2"}
        missing = required_cols - set(reader.fieldnames)
        if missing:
            raise ValueError(
                f"Sample sheet missing required columns {sorted(missing)}: {samplesheet_path}")
        return list(reader)


def parse_indexes(indexes):
    valid_indexes = {
        "IDT_for_Illumina_UD_Indexes_Set_1",
        "IDT_for_Illumina_UD_Indexes_Set_2",
        "IDT_for_Illumina_UD_Indexes_Set_3",
        "IDT_for_Illumina_UD_Indexes_Set_4"}
    if indexes not in valid_indexes:
        raise ValueError(f"Invalid indexes: {indexes}. Must be one of {valid_indexes}.")
    path = f"{script_dir}/../indexes/{indexes}.csv"
    with open(path) as fh:
        reader = csv.DictReader(fh)
        rows = list(reader)
        ids = [row["id"] for row in rows]
        i7s = [row["i7"] for row in rows]
        i5s = [row["i5"] for row in rows]
        return {"id": ids, "i7": i7s, "i5": i5s}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Validate a sample sheet CSV file.")
    parser.add_argument("samplesheet", help="Path to the sample sheet CSV file.")
    parser.add_argument("proj_metadata", help="Path to the project metadata CSV file.")
    args = parser.parse_args()

    projects = parse_metadata(args.proj_metadata)
    samples = parse_samplesheet(args.samplesheet)

    indexes = set() 
    for proj in projects:
        if proj["Indexes"]:
            indexes.add(proj["Indexes"])

    index_sequences = dict() 
    for i in indexes:
        index_sequences[i] = parse_indexes(i)

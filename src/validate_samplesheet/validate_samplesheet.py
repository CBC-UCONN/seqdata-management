#!/usr/bin/env python3
import argparse
import csv
from pathlib import Path
import os
from itertools import combinations
from collections import defaultdict
import warnings

script_dir = Path(__file__).resolve().parent

def parse_info(info_path):
    projects = {}
    with open(info_path) as fh:
        reader = csv.DictReader(line for line in fh if line.strip())
        # TODO: Make column checks not case sensitive.
        required_cols = {"Sample_Project", "PI", "Emails", "Merge_Paths", "Index_Set"}
        missing = required_cols - set(reader.fieldnames)
        if missing:
            raise ValueError(
                f"Metadata file missing required columns {sorted(missing)}: {info_path}")
        for row in reader:
            project_id = row["Sample_Project"]
            if project_id in projects:
                raise ValueError(f"Duplicate Sample_Project found: {project_id}")
            projects[project_id] = row
        return projects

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

def parse_indexes():
    """Parse all known index sets and their valid sequences from the indexes directory."""
    index_sequences = {}
    for i in os.listdir(f"{script_dir}/indexes"):
        if i.endswith(".csv"):
            index_set = i.strip(".csv")
            set_sequences = {}
            with open(f"{script_dir}/indexes/{i}") as fh:
                reader = csv.DictReader(fh)
                for row in reader:
                    set_sequences[row["id"]] = {"i7": row["i7"], "i5": row["i5"]}
            index_sequences[index_set] = set_sequences
    return index_sequences

def index_set_validation(samples, projects):
    """
    Validate index sequences against known valid sequences for the index set specified in the project info.
    samples: List of sample dictionaries from the sample sheet.
    projects: Dictionary of project info keyed by Sample_Project.
    """

    # TODO: Allow multiple sets for a project. Within a single lane? How to handle this? What are possibilities? 

    # Parse all known index sets and their valid sequences
    index_sets = parse_indexes()

    for sample in samples:
        project_id = sample["Sample_Project"]
        sample_id = sample["Sample_ID"]
        sample_i7_id = sample["I7_Index_ID"]
        sample_i5_id = sample["I5_Index_ID"]
        sample_i7_seq = sample["index"]
        sample_i5_seq = sample["index2"]
        index_set = projects[project_id]["Index_Set"]
        if index_set and index_set != "Custom":
            if index_set not in index_sets:
                raise ValueError(f"Index set {index_set} not found in known index sets.")
            valid_indexes = index_sets[index_set]
            if sample_i7_id not in valid_indexes:
                raise ValueError(f"Sample {sample_id} has invalid I7_Index_ID {sample_i7_id} for index set {index_set}.")
            if sample_i5_id not in valid_indexes:
                raise ValueError(f"Sample {sample_id} has invalid I5_Index_ID {sample_i5_id} for index set {index_set}.")
            valid_i7_seq = valid_indexes[sample_i7_id]["i7"]
            valid_i5_seq = valid_indexes[sample_i5_id]["i5"]
            if sample_i7_seq != valid_i7_seq:
                raise ValueError(f"Sample {sample_id} has mismatched I7 sequence. Expected: {valid_i7_seq}, Found: {sample_i7_seq}")
            if sample_i5_seq != valid_i5_seq:
                raise ValueError(f"Sample {sample_id} has mismatched I5 sequence. Expected: {valid_i5_seq}, Found: {sample_i5_seq}")

def edit_distance(seq1, seq2):
    if len(seq1) < len(seq2):
        seq1, seq2 = seq2, seq1
    previous = list(range(len(seq2) + 1))
    for i, c1 in enumerate(seq1, 1):
        current = [i]
        for j, c2 in enumerate(seq2, 1):
            current.append(min(
                current[j - 1] + 1,       # insertion
                previous[j] + 1,          # deletion
                previous[j - 1] + (c1 != c2)  # substitution
            ))
        previous = current
    return previous[-1]

def check_index_collisions(rows, min_distance=3):
    """
    Check for index collisions within the same lane. A collision is defined as two indexes having an edit distance less than min_distance.
    rows: List of sample dictionaries from the sample sheet.
    """
    collisions = []
    # Group rows by lane
    lanes = defaultdict(list)
    for row in rows:
        lanes[row["Lane"]].append(row)
    for lane, lane_rows in lanes.items():
        # Check i7 indexes
        i7_indexes = [(row["index"], row["Sample_ID"]) for row in lane_rows]
        for (index1, sample1), (index2, sample2) in combinations(i7_indexes, 2):
            distance = edit_distance(index1, index2)
            if distance < min_distance:
                collisions.append(f"Lane {lane}, i7 index collision: {sample1} <-> {sample2}")
        # Check i5 indexes
        i5_indexes = [(row["index2"], row["Sample_ID"]) for row in lane_rows]
        for (index1, sample1), (index2, sample2) in combinations(i5_indexes, 2):
            distance = edit_distance(index1, index2)
            if distance < min_distance:
                collisions.append(f"Lane {lane}, i5 index collision: {sample1} <-> {sample2}")
    if collisions:
        collision_msg = "\n  ".join(collisions)
        raise ValueError(f"Index collisions found:\n  {collision_msg}")

def check_lengths(rows):
    """
    Check that all index sequences are of the same length within sample sheet.
    rows: List of sample dictionaries from the sample sheet.
    """
    i7_length = len(rows[0]["index"])
    i5_length = len(rows[0]["index2"])
    variable_i7 = False
    variable_i5 = False
    for row in rows:
        if len(row["index"]) != i7_length:
            variable_i7 = True
        if len(row["index2"]) != i5_length:
            variable_i5 = True
    if variable_i7:
        warnings.warn("Sample sheet contains variable i7 index lengths.")
    if variable_i5:
        warnings.warn("Sample sheet contains variable i5 index lengths.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Validate a sample sheet CSV file.")
    parser.add_argument("--sample-sheet", dest="sample_sheet", 
            help="Path to the sample sheet CSV file.", required=True)
    parser.add_argument("--proj-info", dest="proj_info", 
            help="Path to the project info CSV file.", required=True)
    args = parser.parse_args()

    # Parse sample sheet and project info
    samples = parse_samplesheet(args.sample_sheet)
    projects = parse_info(args.proj_info)

    # Check index sequences against valid sequences for the index set specified in the project info
    index_set_validation(samples, projects)

    # Check for index collisions within lanes
    check_index_collisions(samples)

    # Check for variable index lengths within sample sheet 
    check_lengths(samples)
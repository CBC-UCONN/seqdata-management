#!/usr/bin/env python3
import csv
import re
import yaml
import argparse
import warnings


# Define some global, compiled regex patterns for parsing
FASTQ_PATTERN = re.compile(r"""
(?:
    (?P<sample>.+)
    _GT\d{2}-\d+
    (?:_[ATGC]+-[ATGC]+)?
  |
    (?P<sample_undetermined>Undetermined)
)
_S\d+
_L(?P<lane>\d+)
_(?P<read>[RI]\d+)
_(?P<chunk>\d+)
\.fastq\.gz
""", re.VERBOSE)

# Pattern to strip optional index barcode from fastq filenames so they match
# files on disk, which are delivered without barcode sequences in their names.
BARCODE_PATTERN = re.compile(r'_[ATGC]+-[ATGC]+(?=_S\d+_)')

SEPARATOR_PATTERN = re.compile(r'-+,+')


def is_sep(line: str) -> bool:
    """
    Identify if line consists only of "----" with possible trailing commas.
    """
    return SEPARATOR_PATTERN.fullmatch(line) is not None

def parse_data(path: str, kind: str) -> tuple[dict, list[dict]]:
    """
    Parse a JAX or CGI data files.
    Returns meta data as dictionary.
    Returns sample data as list of dictionaries.
    """
    with open(path) as fh:
        lines = [l.rstrip() for l in fh.readlines()]

    pos = 0 # Starting line for CGI data files.
    # Skip over top section if JAX data file.
    if kind == "JAX":
        # Check for presence of first block of separators
        if not is_sep(lines[5]) and is_sep(lines[6]) and is_sep(lines[7]):
            bad_lines = '\n'.join(lines[5:8])
            raise ValueError(f"Expected separator lines at lines 6, 7, 8 in {path}, but got {bad_lines}")
        pos = 8

    # Parse project metadata, splitting on ':' for JAX and ',' for CGI. 
    # Stop when the separator line is reached.
    if kind == "JAX":
        sep_char = ':'
    elif kind == "CGI":
        sep_char = ','
    proj_data = {}
    while True:
        if is_sep(lines[pos]):
            pos += 1
            break
        elif lines[pos].strip().startswith("Sample Name"):
            if kind == "CGI":
                break
        if pos >= len(lines):
            raise ValueError(f"Invalid data file {path}: reached end of file before finding separator line.")
        else:
            line = lines[pos].rstrip(',')
            split = line.split(sep_char, 1)
            if len(split) > 2:
                raise ValueError(f"Invalid data file {path}: expected exactly one '{sep_char}' character in line {pos+1}, but got {line}")
            if len (split) == 1:
                key = split[0].rstrip(':')
                val = ""
            else:
                key, val = split
            proj_data[key.rstrip(':').strip()] = val.strip()    
            pos += 1
    
    # Parse CSV
    csv_lines = lines[pos:]
    # Get rid of empty lines that are just commas
    csv_lines = [l for l in csv_lines if l.strip(',').strip()]
    sample_data = list(csv.DictReader(csv_lines))

    # Rename some columns to be more interpretable.
    if kind == "JAX":
        for row in sample_data:
            row["fastq"] = row.pop("Sample_Name")
    
    return proj_data, sample_data

def merge_sample_data(cgi_samples: list[dict], jax_samples: list[dict]) -> bool:
    """
    Validate sample data from JAX and CGI sample data.

    Rules:
    - CGI rows may match multiple JAX rows
    - Each JAX row may match only one CGI row
    - Error if an CGI row has no matches
    - Error if a JAX row matches multiple CGI rows
    - Warning if a JAX row has no matches
    """

    merged_samples = []

    jax_match_counts = [0] * len(jax_samples)
    cgi_match_counts = [0] * len(cgi_samples)

    for j, jax_row in enumerate(jax_samples):
        jax_fastq = jax_row["fastq"]

        # Parse JAX sample name into parts with regex.
        match = FASTQ_PATTERN.match(jax_fastq)
        if not match:
            raise ValueError(f"Invalid JAX sample name: {jax_fastq}")
        name_parts = match.groupdict()
        # Normalise: merge the Undetermined branch back into 'sample'.
        if name_parts.get("sample") is None:
            name_parts["sample"] = name_parts["sample_undetermined"]
        del name_parts["sample_undetermined"]

        for i, cgi_row in enumerate(cgi_samples):
            cgi_sample_name = cgi_row["Sample Name"]
            if cgi_sample_name == name_parts["sample"]:

                jax_match_counts[j] += 1
                cgi_match_counts[i] += 1

                if jax_match_counts[j] > 1:
                    raise ValueError(f"JAX sample data entry matched more than once to CGI sample data entry: {jax_fastq}")
                # Strip index barcode from filename so it matches files as delivered on disk.
                fastq_on_disk = BARCODE_PATTERN.sub('', jax_fastq)
                merged_samples.append({**cgi_row, "fastq": fastq_on_disk, **name_parts})

    # check CGI rows with no matches
    for i, count in enumerate(cgi_match_counts):
        if count == 0:
            raise ValueError(f"CGI sample data entry had no matching JAX sample data entries: {cgi_samples[i]['Sample Name']}")

    # check JAX rows with no matches
    for j, count in enumerate(jax_match_counts):
        if count == 0:
            warnings.warn(f"JAX sample data entry had no matching CGI sample data entry: {jax_samples[j]['fastq']}")

    return merged_samples

def sample_data_to_csv(rows: list[dict], filepath: str):
    """
    Write sample data to CSV file.
    """
    if not rows:
        raise ValueError("No rows to write")
    fieldnames = rows[0].keys()
    with open(filepath, "w") as fh:
        writer = csv.DictWriter(fh, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Merge CGI and JAX sample sheets.")
    parser.add_argument("--cgi-data", required=True, help="Path to CGI metadata")
    parser.add_argument("--jax-data", required=True, help="Path to JAX metadata")
    parser.add_argument("--project-data-out", required=True, help="Output path for merged project metadata (YAML)")
    parser.add_argument("--sample-data-out", required=True, help="Output path for merged sample metadata (CSV)")

    args = parser.parse_args()
    jax_proj, jax_sample_data = parse_data(args.jax_data, "JAX")
    cgi_proj, cgi_sample_data = parse_data(args.cgi_data, "CGI")

    # Write merged project data to JSON file.
    proj_data = {**jax_proj, **cgi_proj}
    with open(args.project_data_out, "w") as fh:
        yaml.dump(proj_data, fh)



    # # Write merged sample data to CSV file.
    sample_data = merge_sample_data(cgi_sample_data, jax_sample_data)
    sample_data_to_csv(sample_data, args.sample_data_out)
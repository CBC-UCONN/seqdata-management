#!/usr/bin/env python3
import csv
import re
import yaml
import argparse

def is_sep(line: str) -> bool:
    return re.fullmatch(r'-+,+', line) is not None

def parse_samplesheet(path: str, kind: str) -> tuple[dict, list[dict]]:
    """
    Parse a JAX or CGI samplesheet files.
    Returns meta data as dictionary.
    Returns sample data as list of dictionaries.
    """
    with open(path) as fh:
        lines = [l.rstrip() for l in fh.readlines()]

    pos = 0 # Starting line for CGI samplesheet files.
    # Skip over top section if JAX samplesheet file.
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
        elif pos >= len(lines):
            raise ValueError(f"Invalid samplesheet {path}: reached end of file before finding separator line.")
        else:
            line = lines[pos].rstrip(',')
            split = line.split(sep_char, 1)
            if len(split) > 2:
                raise ValueError(f"Invalid samplesheet {path}: expected exactly one '{sep_char}' character in line {pos+1}, but got {line}")
            if len (split) == 1:
                key = split[0]
                val = ""
            else:
                key, val = split
            proj_data[key.strip()] = val.strip()    
            pos += 1
    
    # Parse CSV
    csv_lines = lines[pos:] 
    sample_data = list(csv.DictReader(csv_lines))
    
    return proj_data, sample_data


def match_sample_names(cgi_sample_name: str, jax_sample_name: str) -> bool:
    """
    Determine if the CGI sample name matches the JAX sample name.
    This is a very naive implementation that just checks if the JAX sample name starts with the CGI sample name.
    """
    # TODO: Write extensive tests for this if it becomes permanent
    exp = rf"{cgi_sample_name}_GT26-\d{{5}}_[ATGC]+-[ATGC]+_S\d{{3}}_L\d{{3}}_R\d_\d{{3}}\.fastq\.gz"
    return bool(re.fullmatch(exp, jax_sample_name))


def merge_samplesheets(cgi_samples: list[dict], jax_samples: list[dict]) -> list[dict]:
    """
    Merge sample data from JAX and CGI samplesheets.

    Rules:
    - CGI rows may match multiple JAX rows
    - Each JAX row may match only one CGI row
    - Error if an CGI row has no matches
    - Error if a JAX row matches multiple CGI rows
    - Error if a JAX row has no matches
    """

    merged_samples = []

    jax_match_counts = [0] * len(jax_samples)
    cgi_match_counts = [0] * len(cgi_samples)

    for i, cgi_row in enumerate(cgi_samples):
        cgi_sample_name = cgi_row["Sample Name"]

        for j, jax_row in enumerate(jax_samples):
            jax_sample_name = jax_row["Sample_Name"]

            if match_sample_names(cgi_sample_name, jax_sample_name):

                jax_match_counts[j] += 1
                cgi_match_counts[i] += 1

                if jax_match_counts[j] > 1:
                    raise ValueError(
                        f"JAX samplesheet entry matched more than once to CGI samplesheet entry: {jax_sample_name}"
                    )

                merged_samples.append({**cgi_row, **jax_row})

    # check CGI rows with no matches
    for i, count in enumerate(cgi_match_counts):
        if count == 0:
            raise ValueError(
                f"CGI samplesheet entry had no matching JAX samplesheet entries: {cgi_samples[i]['Sample Name']}"
            )

    # check JAX rows with no matches
    for j, count in enumerate(jax_match_counts):
        if count == 0:
            raise ValueError(
                f"JAX sample had no matching CGI row: {jax_samples[j]['Sample_Name']}"
            )

    return merged_samples

def sample_data_to_csv(rows: list[dict], filepath: str):
    if not rows:
        raise ValueError("No rows to write")
    fieldnames = rows[0].keys()
    with open(filepath, "w") as fh:
        writer = csv.DictWriter(fh, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Merge CGI and JAX sample sheets.")
    parser.add_argument("--cgi-samplesheet", required=True, help="Path to CGI samplesheet")
    parser.add_argument("--jax-samplesheet", required=True, help="Path to JAX samplesheet")
    parser.add_argument("--project-out", required=True, help="Output path for merged project metadata (YAML)")
    parser.add_argument("--sample-out", required=True, help="Output path for merged sample data (CSV)")

    args = parser.parse_args()
    jax_proj, jax_sample_data = parse_samplesheet(args.jax_samplesheet, "JAX")
    cgi_proj, cgi_sample_data = parse_samplesheet(args.cgi_samplesheet, "CGI")

    # Write merged project data to JSON file.
    proj_data = {**jax_proj, **cgi_proj}
    with open(args.project_out, "w") as fh:
        yaml.dump(proj_data, fh)

    # Write merged sample data to CSV file.
    sample_data = merge_samplesheets(cgi_sample_data, jax_sample_data)
    sample_data_to_csv(sample_data, args.sample_out)

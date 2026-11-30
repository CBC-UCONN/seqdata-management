#!/usr/bin/env python3
import argparse
import base64
import csv
import json
import re
import sys
import unicodedata
from datetime import date
from pathlib import Path


FIELDS = {
    "Project Name": "project_name",
    "PI Name": "pi_name",
    "PI Email": "pi_email",
    "Other Email": "other_email",
    "HPC Group Name": "hpc_group_name",
}


def last_name(full):
    name = unicodedata.normalize("NFKD", full.strip().split()[-1])
    return re.sub(r"[^a-z0-9_-]", "", name.encode("ascii", "ignore").decode().lower()).lstrip("-")


def build_mapping(csv_path, output_dir):
    today = date.today()
    day = today.strftime("%Y-%m-%d")
    pattern = re.compile(rf"^{re.escape(day)}-(\d{{3,}})-.+$")
    numbers = []
    existing = {}
    if output_dir.exists():
        for directory in output_dir.iterdir():
            if not directory.is_dir():
                continue
            match = pattern.match(directory.name)
            if match:
                numbers.append(int(match.group(1)))
            metadata = directory / "project_metadata.yml"
            if metadata.is_file():
                for line in metadata.read_text(encoding="utf-8").splitlines():
                    if line.startswith("project_name: "):
                        value = line.partition(": ")[2]
                        try:
                            project = json.loads(value)
                        except json.JSONDecodeError:
                            project = value.strip()
                        if project in existing and existing[project] != directory.name:
                            raise ValueError(f"Project {project!r} has multiple output directories")
                        existing[project] = directory.name
                        break

    next_number = max(numbers, default=0) + 1
    result = {}
    with csv_path.open(newline="", encoding="utf-8-sig") as source:
        reader = csv.DictReader(source)
        missing = set(FIELDS) - set(reader.fieldnames or [])
        if missing:
            raise ValueError(f"Missing CSV columns: {', '.join(sorted(missing))}")
        for row in reader:
            values = {key: (row[column] or "").strip() for column, key in FIELDS.items()}
            project = values["project_name"]
            if not project or not values["pi_name"]:
                raise ValueError(f"Project Name and PI Name are required on CSV line {reader.line_num}")
            if project in result:
                raise ValueError(f"Duplicate project name in CSV: {project}")
            surname = last_name(values["pi_name"])
            if not surname:
                raise ValueError(f"Cannot determine a directory name for PI: {values['pi_name']}")
            directory = existing.get(project)
            if not directory:
                directory = f"{day}-{next_number:03d}-{surname}"
                next_number += 1
            result[project] = {
                "directory": directory,
                "metadata": "".join(f"{key}: {json.dumps(value, ensure_ascii=True)}\n" for key, value in values.items()),
                "merge": (row.get("merge") or "").strip(),
            }
    if not result:
        raise ValueError("Project metadata CSV contains no projects")
    return result


def main():
    parser = argparse.ArgumentParser(description="Assign project output directories and generate metadata")
    parser.add_argument("csv", type=Path)
    parser.add_argument("output_dir", type=Path)
    parser.add_argument("--format", choices=("json", "csv"), default="json")
    args = parser.parse_args()
    try:
        mapping = build_mapping(args.csv, args.output_dir)
        if args.format == "csv":
            writer = csv.writer(sys.stdout, lineterminator="\n")
            writer.writerow(("project", "directory", "merge", "metadata"))
            for project, info in mapping.items():
                encoded = base64.b64encode(info["metadata"].encode("utf-8")).decode("ascii")
                writer.writerow((project, info["directory"], info["merge"], encoded))
        else:
            print(json.dumps(mapping))
    except (OSError, ValueError) as exc:
        parser.exit(1, f"{exc}\n")


if __name__ == "__main__":
    main()
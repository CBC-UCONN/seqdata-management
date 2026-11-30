import base64
import csv
import importlib.util
import io
import json
import subprocess
import sys
import tempfile
import unittest
from datetime import date
from pathlib import Path
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[1] / "src" / "outdir-name.py"
SPEC = importlib.util.spec_from_file_location("outdir_name", SCRIPT)
outdir_name = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(outdir_name)


class OutputDirectoryTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.csv_path = self.root / "projects.csv"
        self.output = self.root / "results"
        self.output.mkdir()
        self.date_patch = patch.object(outdir_name, "date")
        mocked_date = self.date_patch.start()
        mocked_date.today.return_value = date(2026, 11, 25)
        self.addCleanup(self.date_patch.stop)

    def write_csv(self, rows, fields=None):
        with self.csv_path.open("w", newline="", encoding="utf-8") as target:
            writer = csv.DictWriter(target, fieldnames=fields or outdir_name.FIELDS)
            writer.writeheader()
            writer.writerows(rows)

    def test_names_metadata_and_existing_reuse(self):
        self.write_csv([
            {"Project Name": "Project A", "PI Name": "Rachel O'Neill", "PI Email": "a@example.com", "Other Email": "a@example.com:b@example.com", "HPC Group Name": "oneilllab"},
            {"Project Name": "Project B", "PI Name": "Breno Fragomeni", "PI Email": "b@example.com", "Other Email": "", "HPC Group Name": "fragomenilab"},
        ])
        (self.output / "2026-11-020-other").mkdir()
        (self.output / "2026-11-24-008-other").mkdir()
        (self.output / "2026-11-25-005-other").mkdir()
        mapping = outdir_name.build_mapping(self.csv_path, self.output)
        self.assertEqual(mapping["Project A"]["directory"], "2026-11-25-006-oneill")
        self.assertEqual(mapping["Project B"]["directory"], "2026-11-25-007-fragomeni")
        metadata = dict(line.split(": ", 1) for line in mapping["Project A"]["metadata"].splitlines())
        self.assertEqual(json.loads(metadata["other_email"]), "a@example.com:b@example.com")
        directory = self.output / mapping["Project A"]["directory"]
        directory.mkdir()
        (directory / "project_metadata.yml").write_text(mapping["Project A"]["metadata"])
        repeated = outdir_name.build_mapping(self.csv_path, self.output)
        self.assertEqual(repeated["Project A"]["directory"], directory.name)
        self.assertEqual(repeated["Project B"]["directory"], "2026-11-25-007-fragomeni")

    def test_reuses_legacy_directory(self):
        self.write_csv([{"Project Name": "Project A", "PI Name": "Jane Doe"}])
        directory = self.output / "2026-11-005-doe"
        directory.mkdir()
        (directory / "project_metadata.yml").write_text('project_name: "Project A"\n')
        mapping = outdir_name.build_mapping(self.csv_path, self.output)
        self.assertEqual(mapping["Project A"]["directory"], directory.name)

    def test_rejects_duplicate_projects_and_missing_columns(self):
        row = {"Project Name": "Project A", "PI Name": "Jane Doe"}
        self.write_csv([row, row])
        with self.assertRaisesRegex(ValueError, "Duplicate project"):
            outdir_name.build_mapping(self.csv_path, self.output)
        self.write_csv([row], fields=["Project Name", "PI Name"])
        with self.assertRaisesRegex(ValueError, "Missing CSV columns"):
            outdir_name.build_mapping(self.csv_path, self.output)

    def test_optional_merge_paths(self):
        row = {"Project Name": "Project A", "PI Name": "Jane Doe", "merge": "/data/one:/data/two"}
        self.write_csv([row], fields=[*outdir_name.FIELDS, "merge"])
        result = outdir_name.build_mapping(self.csv_path, self.output)["Project A"]
        self.assertEqual(result["merge"], "/data/one:/data/two")
        self.assertNotIn("merge:", result["metadata"])

    def test_csv_process_output(self):
        row = {"Project Name": "Project, A", "PI Name": "Jane Doe", "merge": "/data/one:/data/two"}
        self.write_csv([row], fields=[*outdir_name.FIELDS, "merge"])
        result = subprocess.run(
            [sys.executable, str(SCRIPT), str(self.csv_path), str(self.output), "--format", "csv"],
            check=True, capture_output=True, text=True,
        )
        rows = list(csv.DictReader(io.StringIO(result.stdout)))
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]["project"], "Project, A")
        self.assertEqual(rows[0]["merge"], row["merge"])
        metadata = base64.b64decode(rows[0]["metadata"]).decode("utf-8")
        self.assertIn('project_name: "Project, A"', metadata)


if __name__ == "__main__":
    unittest.main()
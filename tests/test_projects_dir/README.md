# Project-directory test data

Project1 contains SampleA and SampleB; Project2 contains SampleC and SampleD.
Each sample has paired reads from two lanes, with 20 reads per FASTQ. Existing
reads for SampleA and SampleC exercise merging, and SampleE is existing-only.

Run from the repository root:

```bash
# Generate data due to csv file containing aboslute paths
bash tests/test_projects_dir/data/generate_test_data.sh
sbatch ./run_illumina.sh \
  -p "tests/test_projects_dir/data/new_data" \
  -i "tests/test_projects_dir/data/project_info.csv" \
  test/work test/out
```
# Illumina test data

`fastqs/` contains two lanes, with paired reads for SampleA and SampleB in
Project1 and SampleC and SampleD in Project2. Each FASTQ has 20 synthetic reads.
`existing/` contains paired reads for SampleA and SampleC to merge, plus an
existing-only SampleE in Project1. Each existing FASTQ also has 20 reads.

Run the pipeline from the repository root:

```bash
bash tests/test_fastqs_dir/generate_test_data.sh
nextflow run illumina.nf --fastqs_dir "$PWD/tests/test_fastqs_dir/fastqs" \
  --proj_info "$PWD/tests/test_fastqs_dir/project_info.csv" -output-dir "$PWD/tests/test_fastqs_dir/results"
```

The project metadata contains absolute paths. After moving the directory,
regenerate the data and metadata with `bash tests/test_fastqs_dir/generate_test_data.sh`.
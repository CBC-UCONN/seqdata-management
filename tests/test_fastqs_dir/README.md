# Illumina test data

`fastqs/` contains two lanes, with paired reads for SampleA and SampleB in
Project1 and SampleC and SampleD in Project2. Each FASTQ has 20 synthetic reads.
`existing/` contains paired reads for SampleA and SampleC to merge, plus an
existing-only SampleE in Project1. Each existing FASTQ also has 20 reads.

Run the pipeline from the repository root:

```bash
nextflow run illumina.nf --fastqs_dir "$PWD/tmp2/fastqs" \
  --proj_info "$PWD/tmp2/project_info.csv" -output-dir "$PWD/tmp2/results"
```

The project metadata contains absolute paths. After moving the directory,
regenerate the data and metadata with `bash tmp2/generate_test_data.sh`.
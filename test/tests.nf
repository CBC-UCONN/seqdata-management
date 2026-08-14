#!/usr/bin/env nextflow

include { test_concatenation } from './test_illumina_wf/concatenation/test_concatenate.nf'

process assert_files_equal {
  tag "${name}"

  input:
  tuple val(name), path(actual, stageAs: 'actual/*'), path(expected, stageAs: 'expected/*')

  script:
  """
  if diff <(zcat ${actual}) <(zcat ${expected}) > /dev/null 2>&1; then
    echo "PASS: ${name}"
  else
    echo "FAIL: ${name} - content mismatch"
    exit 1
  fi
  """
}

workflow {
  actual_ch = test_concatenation()
    | map { project_id, sample, fastq -> tuple(fastq.name, fastq) }

  expected_ch = Channel
    .fromPath("${projectDir}/concatenation/expected_output/*.fastq.gz")
    .map { f -> tuple(f.name, f) }

  actual_ch
    .join(expected_ch)
    | assert_files_equal
}

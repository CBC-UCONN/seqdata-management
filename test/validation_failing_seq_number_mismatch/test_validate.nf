#!/usr/bin/env nextflow
//
// Test workflow for the `validate` process imported from illumina.nf.
//
// Scans params.data_dir for FASTQ.gz files whose names match the post-
// concatenation convention ({SAMPLE}_{READ}.fastq.gz), groups them by
// sample, and runs the validate process on each group.
//
// Results are written to {params.outdir}/results.tsv with columns:
//   sample  exit_code  fastq_names
//
// Usage (via run_test.sh):
//   nextflow run test_validate.nf \
//     -c nextflow.config \
//     --data_dir data/ \
//     --outdir output/

include { validate } from '../../illumina.nf'

workflow {
  if (!params.data_dir) error "Please provide --data_dir"
  if (!params.outdir)   error "Please provide --outdir"

  data_dir = file(params.data_dir).toAbsolutePath().toString()

  reads_ch = Channel
    .fromPath("${data_dir}/*.fastq.gz")
    .map { f ->
      def m = (f.name =~ /^(.+)_([RI]\d+)\.fastq\.gz$/)
      if (!m) error "Cannot parse FASTQ filename: ${f.name}"
      tuple("test_project", m[0][1], f)
    }
    .groupTuple(by: [0, 1])
    .map { project_id, sample, files ->
      tuple(project_id, sample, files.sort { it.name })
    }

  validated = reads_ch | validate

  validated
    .collectFile(name: 'results.tsv', newLine: true, storeDir: params.outdir) { project_id, sample, exit_code, fastq_names ->
      "${sample}\t${exit_code}\t${fastq_names}"
    }
}

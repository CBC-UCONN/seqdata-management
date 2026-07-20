#!/usr/bin/env nextflow
//
// Test workflow for the `concatenate` process imported from illumina.nf.
//
// Scans params.data_dir for FASTQ.gz files whose names match the BCL-Convert
// convention ({SAMPLE}_{S#}_{LANE}_{READ}_{CHUNK}.fastq.gz), groups them by
// (sample, read), and runs the concatenate process on each group.
//
// Results are published to params.outdir.
//
// Usage (via run_test.sh):
//   nextflow run test_concatenate.nf \
//     -c nextflow.config \
//     --data_dir data/ \
//     --outdir output/

include { concatenate } from '../../illumina.nf'


workflow {
  if (!params.data_dir) error "Please provide --data_dir"
  if (!params.outdir)   error "Please provide --outdir"

  data_dir = file(params.data_dir).toAbsolutePath().toString()

  reads_ch = Channel
    .fromPath("${data_dir}/*.fastq.gz")
    .map { f ->
      def m = (f.name =~ /^(.+)_S\d+_(L\d+)_([RI]\d+)_\d+\.fastq\.gz$/)
      if (!m) error "Cannot parse FASTQ filename: ${f.name}"
      tuple("test_project", m[0][1], m[0][3], f)
    }
    .groupTuple(by: [0, 1, 2])
    .map { project_id, sample, read, files ->
      tuple(project_id, sample, read, files.sort { it.name })
    }

  concatenated = reads_ch | concatenate

  publish:
  concatenated_files = concatenated
}

output {
  concatenated_files {
    path { project_id, sample, fastq -> params.outdir }
    mode 'copy'
  }
}

#!/usr/bin/env nextflow

include { concatenate } from '../../workflows/illumina.nf'

def parseFastq = { f, id, pat ->
  def m = (f.name =~ pat)
  if (!m) error "Cannot parse FASTQ filename: ${f.name}"
  tuple(id, m[0][1], m[0][2], f)
}

workflow test_concatenation {
  main:
  def pat = ~/^(.+)_S\d+_L\d+_([RI]\d+)_\d+\.fastq\.gz$/

  Channel
    .fromPath("${moduleDir}/data/*.fastq.gz")
    .map { f -> parseFastq(f, "TestProject", pat) }
    .groupTuple(by: [0, 1, 2])
    .map { project_id, sample, read, files ->
      tuple(project_id, sample, read, files.sort { it.name })
    }
    | concatenate

  emit:
  concatenate.out
}

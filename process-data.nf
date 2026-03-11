
process parse_metadata {
  publishDir "results", mode: "copy"

  input:
  path cgi_samplesheet
  path jax_samplesheet

  output:
  path "project-data.yaml", emit: project_data
  path "sample-data.csv", emit: sample_data

  script:
  """
  python3 ${workflow.projectDir}/src/parse_metadata.py \
    --cgi-samplesheet ${cgi_samplesheet} \
    --jax-samplesheet ${jax_samplesheet} \
    --project-out project-data.yaml \
    --sample-out sample-data.csv
  """
}


process read_qc {}
  input

workflow {
  metadata = parse_metadata(file(params.cgi_samplesheet), file(params.jax_samplesheet))

  // Group into groups of read pairs and technical replicates
  reads_pairs = metadata.sample_data.splitCsv(header: true, quote: '"')
    .map{ row -> [ row.sample_id, row.lane, row.chunk, row.Sample_Name ] }
    .groupTuple(by: [0, 1, 2]) // Group by sample_id, lane, chunk
    .view()


}
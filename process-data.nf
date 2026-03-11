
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


process pair_qc {
  input:
  tuple val(sample_id), val(lane), val(chunk), val(filename)

  output:
  path "${sample_id}_${lane}_${chunk}_qc.txt"

  script:
  """
  # Run QC here, should consider falco
  touch ${sample_id}_${lane}_${chunk}_qc.txt
  """
}

process multiqc {
  publishDir "results", mode: "copy"

  input:
  path qc_results

  output:
  // MultiQC Output here
  path "pair_multiqc_report.html"

  script:
  """
  # Run MultiQC here
  touch pair_multiqc_report.html
  """
}

// process concatenate {
//   input:
//   tuple val(sample_id), val(lane), val(chunk), val(filename)

//   // output:
//   // Concatenated files here

//   script:
//   """"
//   # Run concatenation here, should consider falco
//   """
// }

workflow {
  metadata = parse_metadata(file(params.cgi_samplesheet), file(params.jax_samplesheet))

  // Group into groups of read pairs and technical replicates
  read_pairs = metadata.sample_data.splitCsv(header: true, quote: '"')
    .map{ row -> [ row.sample_id, row.lane, row.chunk, row.Sample_Name ] } // TODO: in python script, change Sample_Name to filename for better clarity
    .groupTuple(by: [0, 1, 2]) // Group by sample_id, lane, chunk
    .view()

  pair_qc_results = pair_qc(read_pairs).collect()
  multiqc(pair_qc_results)


}
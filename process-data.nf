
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

// process concatenate {
//     // TODO: handle situations where reads are not paired, single end or techinical reads. 

//     input: 
//     val sample
//     val read1 // List of read1 files in correct order
//     val read2 // List of read2 files in correct order

//     output:
//     // // TODO: What to do with non-paired
//     // path "${sample}_R1.fastq.gz", emit: read1
//     // path "${sample}_R2.fastq.gz", emit: read2

//     // script:
//     // // TODO: Add conditional logic to handle single end or technical reads.
//     // """
//     // cat ${read1} > ${sample}_R1.fastq.gz
//     // cat ${read2} > ${sample}_R2.fastq.gz
//     // """
// }

workflow {
    metadata = parse_metadata(file(params.cgi_samplesheet), file(params.jax_samplesheet))

    reads_pairs = metadata.sample_data.splitCsv(header: true, quote: '"')
      .map{ row -> [ row.sample_id, row.lane, row.chunk, row.Sample_Name ] }
      .groupTuple(by: [0, 1, 2]) // Group by sample_id, lane, chunk
      .view()


}
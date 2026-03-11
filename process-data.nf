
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


process read_qc {
  tag "${sample}_${lane}_${read}"

  input:
  tuple val(sample), val(lane), val(read), val(chunks), path(fastqs)

  output:
  path "falco_output/*"

  script:
  """
  mkdir -p falco_output
  falco --outdir falco_output ${fastqs.join(' ')}
  """
}


process read_multiqc {
  input:
  path qc_files

  output:
  path "read_multiqc_report.html"

  script:
  """
  multiqc .
  """
}

process concatenate_fastqs {
  tag "${sample}_${read}"

  input:
  tuple val(sample), val(read), val(lanes), val(chunks), path(fastqs)

  output:
  tuple val(sample), val(read), path("${sample}_${read}.fastq.gz")

  script:
  """
  cat ${fastqs.join(' ')} > ${sample}_${read}.fastq.gz
  """
}


workflow {
  metadata = parse_metadata(file(params.cgi_samplesheet), file(params.jax_samplesheet))

  reads = metadata.sample_data.splitCsv(header: true, quote: '"')
    // .map{ row -> [ row.sample, row.lane, row.read, row.chunk, file("${params.fastq_dir}/" + row.Sample_Name] }  // TODO: Turn into path like this once we are working with fastq files 
    .map{ row -> [ row.sample, row.lane, row.read, row.chunk, row.Sample_Name ] } // TODO: in python script, change Sample_Name to fastq for better clarity

  read_chunks = reads
    .groupTuple(by: [0, 1, 2])  // group by sample, lane, read
    .map { sample, lane, read, chunks, fastqs ->
      // sort chunks and fastqs together based on chunk number
      def (sorted_chunks, sorted_fastqs) = [chunks, fastqs].transpose()
        .sort { a, b -> a[0] <=> b[0] }
        .transpose()
      [sample, lane, read, sorted_chunks, sorted_fastqs]
    }
  
  // TODO: 
  // Add error check ensuring same number of chunks for every read pair for each lane
  // Add error check to make sure that the same number of reads are present for every lane for each sample.
  // Would be easier to do in the python script? What is better for readability and maintainability?
 
  sample_reads = reads
    .groupTuple(by: [0, 2])  // group by sample and read
    .map { sample, lanes, read, chunks, fastqs ->
      // sort lanes, chunks, and fastqs together based on lane number and chunk number
      def (sorted_lanes, sorted_chunks, sorted_fastqs) = [lanes, chunks, fastqs].transpose()
        .sort { a, b -> a[0] <=> b[0] ?: a[1] <=> b[1] }
        .transpose()
      [sample, read, sorted_lanes, sorted_chunks, sorted_fastqs]
    }

  ///////////////////////
  // Run pipeline steps
  // read_qc(read_chunks).collect() 
  //   | multiqc()
  // concatenated = concatenate_fastqs(sample_reads).collect()
  
  // TODO: Process concatenated reads


}


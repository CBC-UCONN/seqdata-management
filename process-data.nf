
process parse_metadata {
  executor "local"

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
    --cgi-data ${cgi_samplesheet} \
    --jax-data ${jax_samplesheet} \
    --project-data-out project-data.yaml \
    --sample-data-out sample-data.csv
  """
}


// Can't take stdin, so using fastqc instead of falco for now unless we want to use Kerry's untested fork.
// process read_qc {
//   // Using Falco, can't take multiple fastqc files as input
//   tag "${sample}_${lane}_${read}"

//   input:
//   tuple val(sample), val(lane), val(read), val(chunks), path(fastqs)

//   output:
//   path "${sample}_${lane}_${read}_falco_output"

//   script:
//   """
//   module load falco
//   mkdir -p ${sample}_${lane}_${read}_falco_output
//   zcat ${fastqs.join(' ')} | falco --outdir ${sample}_${lane}_${read}_falco_output stdin:${sample}_${lane}_${read}
//   """
// }

process read_qc {
  // Using fastqc
  tag "${sample}_${lane}_${read}"

  input:
  tuple val(sample), val(lane), val(read), val(chunks), path(fastqs)

  output:
  path "${sample}_${lane}_${read}_fastqc_output"

  script:
  """
  module load fastqc
  mkdir -p ${sample}_${lane}_${read}_fastqc_output
  zcat ${fastqs.join(' ')} | fastqc --outdir ${sample}_${lane}_${read}_fastqc_output stdin:${sample}_${lane}_${read}
  """
}


process read_multiqc {
  input:
  path qc_files

  output:
  path "read_multiqc_report.html"

  script:
  """
  module load MultiQC

  multiqc --filename read_multiqc_report.html .
  """
}

process concatenate_fastqs {
  publishDir "results", mode: "copy"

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
  // Parse metadate files and merge
  metadata = parse_metadata(file("${params.input_directory}/cgi-data.csv"), file("${params.input_directory}/jax-data.csv"))

  // Get relevant information from metadata for processing reads
  reads = metadata.sample_data.splitCsv(header: true, quote: '"')
    .map{ row -> [ row.sample, row.lane, row.read, row.chunk, file("${params.input_directory}/" + row.fastq) ] }

  // Prepare inputs for QC
  read_chunks = reads
    .groupTuple(by: [0, 1, 2])  // group by sample, lane, read
    .map { sample, lane, read, chunks, fastqs ->
      // sort chunks and fastqs together based on chunk number
      def (sorted_chunks, sorted_fastqs) = [chunks, fastqs].transpose()
        .sort { a, b -> a[0] <=> b[0] }
        .transpose()
      [sample, lane, read, sorted_chunks, sorted_fastqs]
    }

  // Prepare inputs for concatenation 
  sample_reads = reads
    .groupTuple(by: [0, 2])  // group by sample and read
    .map { sample, lanes, read, chunks, fastqs ->
      // sort lanes, chunks, and fastqs together based on lane number and chunk number
      def (sorted_lanes, sorted_chunks, sorted_fastqs) = [lanes, chunks, fastqs].transpose()
        .sort { a, b -> a[0] <=> b[0] ?: a[1] <=> b[1] }
        .transpose()
      [sample, read, sorted_lanes, sorted_chunks, sorted_fastqs]
    }
    .view()

  ///////////////////////
  // Run pipeline steps
  read_qc(read_chunks).collect() 
    | read_multiqc

  concatenated = concatenate_fastqs(sample_reads).collect()
  // TODO: Process concatenated reads


}


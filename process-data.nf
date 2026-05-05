
process parse_metadata {
  executor "local"
  publishDir "${params.output_directory}", mode: "copy"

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
  tuple val(sample), val(lane), val(read), path(fastqs)

  output:
  path "${sample}_${lane}_${read}_fastqc_output"

  script:
  """
  mkdir -p ${sample}_${lane}_${read}_fastqc_output
  zcat ${fastqs.join(' ')} | fastqc --outdir ${sample}_${lane}_${read}_fastqc_output stdin:${sample}_${lane}_${read}
  """
}


process read_multiqc {
  publishDir "${params.output_directory}", mode: "copy"

  input:
  path qc_files

  output:
  path "read_multiqc_report.html"

  script:
  """
  multiqc --filename read_multiqc_report.html .
  """
}


process concatenate_fastqs {
  tag "${sample}_${read}"
  publishDir "${params.output_directory}", mode: "copy"

  input:
  tuple val(sample), val(read), path(fastqs)

  output:
  tuple val(sample), val(read), path("${sample}_${read}.fastq.gz")

  script:
  """
  cat ${fastqs.join(' ')} > ${sample}_${read}.fastq.gz
  """
}


process validate {
  executor "local"
  tag "${sample}"

  input:
  tuple val(sample), path(fastqs, arity: "1..*") // arity needed to prevent Nextflow from flattening the list of fastqs when only one is present

  output:
  tuple val(sample), path("${sample}_validation_report.txt"), env(EXIT_CODE)

  script:
  if (fastqs.size() == 1)
    """
    java -jar \
      ${workflow.projectDir}/src/validatefastq-assembly-0.1.1.jar \
      -i ${fastqs[0]} \
      > ${sample}_validation_report.txt 2>&1 || EXIT_CODE=\$?
    EXIT_CODE=\${EXIT_CODE:-0}
    """
  else if (fastqs.size() == 2)
    """
    java -jar \
      ${workflow.projectDir}/src/validatefastq-assembly-0.1.1.jar \
      -i ${fastqs[0]} \
      -j ${fastqs[1]} \
      > ${sample}_validation_report.txt 2>&1 || EXIT_CODE=\$?
    EXIT_CODE=\${EXIT_CODE:-0}
    """
  else
    error "Sample ${sample} has ${fastqs.size()} reads — expected 1 or 2"
  
}


process validation_summary {
  executor "local"
  publishDir "${params.output_directory}", mode: "copy"

  input:
  val items  // sorted list of [sample, report, exit_code] tuples

  output:
  path "validation_report.txt"

  script:
  def failures = items.findAll { sample, report, exit_code -> exit_code != '0' }
  if (failures.isEmpty())
    """
    echo 'All fastq files passing validation' > validation_report.txt
    """
  else
    """
    ${failures.collect { sample, report, exit_code ->
      "echo '------------------------------------' >> validation_report.txt\n" +
      "echo '${sample}' >> validation_report.txt\n" +
      "cat ${report} >> validation_report.txt"
    }.join('\n')}
    """
}

workflow {
  // Parse metadate files and merge
  metadata = parse_metadata(file("${params.input_directory}/${params.cgi_meta}"), file("${params.input_directory}/${params.jax_meta}"))

  // Get relevant information from metadata for processing reads
  reads = metadata.sample_data.splitCsv(header: true, quote: '"')
    .map{ row -> [ row.sample, row.lane, row.read, file("${params.input_directory}/" + row.fastq) ] }

  // Prepare inputs for QC
  read_chunks = reads
    .groupTuple(by: [0, 1, 2])  // group by sample, lane, read
    .map { sample, lane, read, fastqs -> [sample, lane, read, fastqs.sort()] }

  // Prepare inputs for concatenation 
  sample_reads = reads
    .groupTuple(by: [0, 2])  // group by sample and read
    .map { sample, lane, read, fastqs -> [sample, read, fastqs.sort()] }

  // Run read QC
  read_qc(read_chunks).collect() 
    | read_multiqc

  // Concatenate reads
  concatenated = concatenate_fastqs(sample_reads)
    .groupTuple(by: 0)  // group by sample
    .map { sample, reads, fastqs ->
      def pairs = [reads, fastqs].transpose().sort { it[0] } // sort by read number
      [sample, pairs.collect { it[1] }]
    }

  // // Validate concatenated reads and summarize
  // validate(concatenated).toSortedList { it[0] }
  //   | validation_summary

}


outputDir = params.output_dir

process read_qc {
  tag "${sample} - ${fastq.name}"

  input:
  tuple val(sample), path(fastq)

  output:
  path "${fastq.simpleName}_fastqc_output"

  script:
  """
  mkdir -p ${fastq.simpleName}_fastqc_output
  fastqc --outdir ${fastq.simpleName}_fastqc_output ${fastq}
  """
}


process read_multiqc {

  input:
  path qc_files

  output:
  path "read_multiqc_report.html"

  script:
  """
  multiqc --filename read_multiqc_report.html .
  """
}


process concatenate {
  tag "${sample}_${read}"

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
  tuple val(sample), env(EXIT_CODE), env(FASTQ_NAMES)

  script:
  if (fastqs.size() == 1)
    """
    java -jar \
      ${workflow.projectDir}/src/validatefastq-assembly-0.1.1.jar \
      -i ${fastqs[0]} \
      > ${sample}_validation_report.txt 2>&1 || EXIT_CODE=\$?
    EXIT_CODE=\${EXIT_CODE:-0}
    FASTQ_NAMES="${fastqs[0]}"
    """
  else if (fastqs.size() == 2)
    """
    java -jar \
      ${workflow.projectDir}/src/validatefastq-assembly-0.1.1.jar \
      -i ${fastqs[0]} \
      -j ${fastqs[1]} \
      > ${sample}_validation_report.txt 2>&1 || EXIT_CODE=\$?
    EXIT_CODE=\${EXIT_CODE:-0}
    FASTQ_NAMES="${fastqs[0]}, ${fastqs[1]}"
    """
  else
    error "Sample ${sample} has ${fastqs.size()} reads — expected 1 or 2"
  
}


process validation_summary {
  executor "local"
  debug true

  input:
  val items  // sorted list of [sample, exit_code, fastq_names] tuples

  script:
  def failures = items.findAll { sample, exit_code, fastq_names -> exit_code != '0' }
  if (failures.isEmpty())
    """
    echo 'All fastq files passed validation'
    """
  else
    """
    echo 'The following samples failed validation:'
    echo ''
    ${failures.collect { sample, exit_code, fastq_names ->
      "echo 'Sample: ${sample}'\n" +
      "echo 'Files:  ${fastq_names}'\n" +
      "echo ''"
    }.join('\n')}
    exit 1
    """
}

workflow {
  Channel
      .fromPath("${params.input_dir}/*.fastq.gz")
      .map { file ->
          def name = file.getName()
          def m = (name =~ /^(?:(.+)_GT\d{2}-\d+(?:_[ATGC]+-[ATGC]+)?|(Undetermined))_S\d+_L\d+_([RI]\d+)_\d+\.fastq\.gz$/)
          if (!m) error "Cannot parse FASTQ filename: ${name}"
          def match = m[0]
          def sample = match[1] ?: match[2]
          def read   = match[3]
          tuple(sample, read, file)
      }
      .set { fastq_ch }

  // Run FastQC on each individual file
  fastq_ch
      .map { sample, read, file -> tuple(sample, file) }
      | read_qc

    read_multiqc(read_qc.out.collect())

  // Group by sample+read and concatenate, sorting files by filename for consistent order
  fastq_ch
    .groupTuple(by: [0, 1])
    .map { sample, read, files ->
      tuple(sample, read, files.sort { it.name })
    }
    | concatenate

  // Group concatenated reads by sample and validate
  concatenate.out
      .map { sample, read, file -> tuple(sample, file) }
      .groupTuple()
      .map { sample, files -> tuple(sample, files.sort { it.name }) }
      | validate

  validate.out
      .toSortedList { a, b -> a[0] <=> b[0] }
      | validation_summary

  publish:
  read_multiqc_out = read_multiqc.out
  concatenate_out = concatenate.out
  

}

workflow.onComplete {
  file("${params.input_dir}/*.csv").each { it.copyTo("${params.output_dir}/${it.name}") }
}

output {
 concatenate_out  { path "${params.output_dir}" }
 read_multiqc_out { path "${params.output_dir}" }
}

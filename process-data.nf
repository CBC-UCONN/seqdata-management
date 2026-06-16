#!/usr/bin/env nextflow

process fastqc {
  tag "${basename} - ${sample} - ${fastq.name}"

  input:
  tuple val(basename), val(sample), path(fastq)

  output:
  path "${basename}_${fastq.simpleName}_fastqc_output"

  script:
  """
  outdir="${basename}_${fastq.simpleName}_fastqc_output"
  mkdir -p \$outdir
  fastqc --outdir \$outdir ${fastq}
  """
}

process multiqc {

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
  tuple val(sample), path("${sample}_${read}.fastq.gz")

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
  main:
  if (!params.inputDirs) error "Please provide --input-dirs"

  // Directory paths channel
  dirs_ch = Channel
    .of(params.inputDirs.tokenize(','))
    .flatten()
    .map { it.trim() }
    .map { dir -> tuple(file(dir).name, dir) }

  // Fastq files channel with files matching expected pattern and excluding "Undetermined" files
  // If files don't match expected pattern, an error will be thrown
  reads_ch = dirs_ch
    .flatMap { basename, dir ->
      file("${dir}/*.fastq.gz").collect { f -> tuple(basename, f) }
    }
    .filter { basename, f -> !f.getName().startsWith("Undetermined") }
    .map { basename, f ->
      def name = f.getName()
      def m = (name =~ /^(.+)_S\d+_L\d+_([RI]\d+)_\d+\.fastq\.gz$/)
      if (!m) error "Cannot parse FASTQ filename: ${name}"
      def match = m[0]
      def sample = match[1]
      def read   = match[2]
      tuple(basename, sample, read, f)
    }

  // FastQC on all reads
  fastqc_ch = reads_ch
    .map { basename, sample, read, f -> tuple(basename, sample, f) }
    | fastqc

  // MultiQC on all FastQC outputs
  multiqc_report = fastqc_ch.collect() | multiqc

  // Group reads by sample and read and concatenate
  concatenated = reads_ch
    .groupTuple(by: [1, 2])  // group by sample and read
    .map { basename, sample, read, files ->
      tuple(sample, read, files.sort { it.name })
    }
    | concatenate

  // Group concatenated reads by sample and validate
  concatenated
    .groupTuple()
    .map { sample, files -> tuple(sample, files.sort { it.name }) }
    | validate

  // Summarize validation results
  validate.out
    .toSortedList { a, b -> a[0] <=> b[0] }
    | validation_summary
  
  publish:
  concatenated_fastqs = concatenated
  multiqc_report = multiqc_report

}

output {
  concatenated_fastqs {}
  multiqc_report {}
} 
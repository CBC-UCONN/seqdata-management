process RENAME_SINGLE {
  tag "${project}/${sample}_${read}"
  executor "local"

  input:
  tuple val(project), val(sample), val(read), path(fastq, stageAs: 'renamed/*')

  output:
  tuple val(project), val(sample), val(read), path("${sample}_${read}.fastq.gz")

  script:
  """
  ln -s ${fastq} ${sample}_${read}.fastq.gz
  """
}

process CONCATENATE {
  tag "${project}/${sample}_${read}"

  input:
  tuple val(project), val(sample), val(read), path(fastqs)

  output:
  tuple val(project), val(sample), val(read), path("${sample}_${read}.fastq.gz")

  script:
  """
  cat ${fastqs.sort { it.name }.join(' ')} > ${sample}_${read}.fastq.gz
  """
}

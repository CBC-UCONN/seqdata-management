// Compares the other lanes' reads against a variant sketch built from the target (best-quality) reads.
process PISAD {
  tag "${project}/${sample}_${read}"

  input:
  tuple val(project), val(sample), val(read), path(target, stageAs: 'target/*'), path(others, stageAs: 'other_?/*')

  output:
  tuple val(project), val(sample), val(read), path("${sample}_${read}.pisad.tsv")

  script:
  def others_args = others instanceof List ? others : [others]
  """
  run.sh -i ${target} -m 0 -t ${task.cpus} -o target_snps
  create -i \$(ls target_snps*.snp | head -n 1) -o target_sketch
  pisadCount -s \$(ls target_sketch*.fa | head -n 1) -t ${task.cpus} -o eval.txt ${others_args.collect { "'${it}'" }.join(' ')}
  pisadEval eval.txt > '${sample}_${read}.pisad.tsv'
  """
}

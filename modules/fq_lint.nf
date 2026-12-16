process FQ_LINT {
	tag "${project}/${sample}"

	input:
	tuple val(project), val(sample), path(fastqs, arity: '1..2')

	output:
	tuple val(project), val(sample), path("${sample}.fq_lint.txt")

	script:
	"""
	fq lint ${fastqs.sort { it.name }.collect { "'${it}'" }.join(' ')} > '${sample}.fq_lint.txt' 2>&1 || {
	  cat '${sample}.fq_lint.txt' >&2
	  exit 1
	}
	"""
}

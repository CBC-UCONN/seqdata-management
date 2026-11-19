process SEQUALI {
	tag "${project}/${sample}"

	input:
	tuple val(project), val(sample), val(pair_id), path(fastqs, arity: '1..2')

	output:
	tuple val(project), val(sample), val(pair_id), path("${fastqs[0].name}.json")

	script:
	"""
	sequali --threads ${task.cpus} --json '${fastqs[0].name}.json' ${fastqs.collect { "'${it}'" }.join(' ')}
	"""
}

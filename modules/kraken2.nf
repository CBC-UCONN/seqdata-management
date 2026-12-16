process KRAKEN2 {
	tag "${project}/${sample}"

	input:
	tuple val(project), val(sample), val(pair_id), path(fastqs, arity: '1..2')
	path(db)

	output:
	tuple val(project), val(sample), path("${pair_id}.kraken2.report.txt")

	script:
	def paired = fastqs instanceof List && fastqs.size() == 2 ? "--paired" : ""
	"""
	kraken2 \\
	  --db ${db} \\
	  --threads ${task.cpus} \\
	  --gzip-compressed \\
	  ${paired} \\
	  --report '${pair_id}.kraken2.report.txt' \\
	  --output /dev/null \\
	  ${fastqs.collect { "'${it}'" }.join(' ')}
	"""
}

process KRAKENTOOLS {
	tag "${project}/${sample}"

	input:
	tuple val(project), val(sample), path(reports, arity: '2..*')

	output:
	tuple val(project), val(sample), path("${sample}.kraken2.report.txt")

	script:
	"""
	combine_kreports.py -r ${reports.sort { it.name }.collect { "'${it}'" }.join(' ')} -o '${sample}.kraken2.report.txt'
	"""
}

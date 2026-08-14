

process ont_basecall_dorado_chunk {
	tag "${project_id} - chunk_${chunk_id}"

	input:
	tuple val(project_id), val(chunk_id), path(raw_files, arity: "1..*")

	output:
	tuple val(project_id), val(chunk_id), path("${project_id}_chunk${chunk_id}.cram")

	script:
	def model = params.ont_dorado_model ?: 'hac'
	def read_args = raw_files.collect { it.toString() }.join(' ')
	def ref_arg = params.ont_reference ? "-T ${file(params.ont_reference)}" : ''
	def cram_format = params.ont_reference ? 'cram,version=3.0' : 'cram,version=3.0,no_ref=1'

	"""
	dorado basecaller \
		${model} \
		${read_args} \
		--emit-sam \
		--threads ${task.cpus} \
	| samtools view \
			-@ ${task.cpus} \
			-O ${cram_format} \
			${ref_arg} \
			-o ${project_id}_chunk${chunk_id}.cram \
			-
	"""
}

workflow ONT_WORKFLOW {

	if (!params.ont_input_dir)  error "Missing argument --ont_input_dir"
	if (!params.ont_chunk_size) error "Missing argument --ont_chunk_size"

	def chunk_size = params.ont_chunk_size as Integer
	if (chunk_size < 1) error "--ont_chunk_size must be >= 1"

	def project_id = params.ont_project_id ?: file(params.ont_input_dir).name

	chunked_input = Channel
		.fromPath([
			"${params.ont_input_dir}/**/*.pod5",
			"${params.ont_input_dir}/**/*.fast5"
		])
		.collect()
		.flatMap { files ->
			if (!files || files.isEmpty()) {
				error "No POD5/FAST5 files found in --ont_input_dir ${params.ont_input_dir}"
			}

			files
				.sort { a, b -> a.name <=> b.name }
				.collate(chunk_size)
				.withIndex()
				.collect { chunk_files, idx ->
					tuple(project_id, idx + 1, chunk_files)
				}
		}

	basecalled_chunks = chunked_input | ont_basecall_dorado_chunk

	emit:
	ont_cram_chunks = basecalled_chunks

}
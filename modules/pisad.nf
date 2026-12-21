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
  if run.sh -i ${target} -m 0 -t ${task.cpus} -o target_snps > run.log 2>&1; then
    cat run.log
  else
    run_status=\$?
    cat run.log >&2
    if grep -Eq "RuntimeError: Optimal parameters not found|ValueError: index can't contain negative values" run.log; then
      printf 'PISAD skipped: target coverage was too low for k-mer coverage estimation.\\n' > '${sample}_${read}.pisad.tsv'
      exit 0
    fi
    exit \$run_status
  fi
  snp_files=(target_snps*_pairex.snp)
  if [ "\${#snp_files[@]}" -ne 1 ] || [ ! -f "\${snp_files[0]}" ]; then
    echo 'Expected exactly one extended SNP file from PISAD.' >&2
    exit 1
  fi
  mkdir target_sketch
  create -i "\${snp_files[0]}" -o target_sketch
  sketch_files=(target_sketch/*.fa)
  if [ "\${#sketch_files[@]}" -ne 1 ] || [ ! -s "\${sketch_files[0]}" ]; then
    echo 'PISAD did not produce exactly one non-empty sketch FASTA.' >&2
    exit 1
  fi
  mkdir counts
  for fastq in ${others_args.collect { fastq -> "'${fastq}'" }.join(' ')}; do
    pisadCount -s "\${sketch_files[0]}" -t ${task.cpus} -o counts/ "\$fastq"
  done
  count_files=(counts/*.txt)
  if [ "\${#count_files[@]}" -ne ${others_args.size()} ]; then
    echo 'PISAD did not produce one count file per comparison FASTQ.' >&2
    exit 1
  fi
  for count_file in "\${count_files[@]}"; do
    if [ ! -s "\$count_file" ]; then
      echo "PISAD count file is missing or empty: \$count_file" >&2
      exit 1
    fi
  done
  pisadEval "\${count_files[@]}" > '${sample}_${read}.pisad.tsv'
  """
}

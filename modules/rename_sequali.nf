// Rename an original Sequali report and its embedded FASTQ filename to ${sample}_${read}
process RENAME_SEQUALI {
  tag "${project}/${sample}_${read}"
  executor "local"

  input:
  tuple val(project), val(sample), val(read), path(sequali_json, stageAs: 'original/*')

  output:
  tuple val(project), val(sample), val(read), path("${sample}_${read}.fastq.gz.json")

  script:
  """
  python3 -c 'import json, sys; data = json.load(sys.stdin); data["meta"]["filename"] = sys.argv[1]; json.dump(data, sys.stdout)' \
    "${sample}_${read}.fastq.gz" < "${sequali_json}" > "${sample}_${read}.fastq.gz.json"
  """
}

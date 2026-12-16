#!/usr/bin/env bash
set -euo pipefail

base_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
sequence_r1=ACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGT
sequence_r2=TGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCA

write_fastq() {
  local destination=$1 sample=$2 lane=$3 read=$4 sequence=$5
  local quality=${sequence//?/I}
  mkdir -p "$(dirname "$destination")"
  {
    for record in {1..20}; do
      printf '@TEST:1:FLOWCELL:%s:1101:1000:%s %s:N:0:ACGTACGT\n%s\n+\n%s\n' \
        "$lane" "$record" "$read" "$sequence" "$quality"
    done
  } | gzip -n > "$destination"
}

for project in Project1 Project2; do
  if [[ $project == Project1 ]]; then
    samples=(SampleA SampleB)
    numbers=(1 2)
    existing=(SampleA SampleE)
  else
    samples=(SampleC SampleD)
    numbers=(3 4)
    existing=(SampleC)
  fi

  for index in 0 1; do
    for lane in 1 2; do
      for read in 1 2; do
        sequence=$sequence_r1
        [[ $read == 2 ]] && sequence=$sequence_r2
        printf -v filename '%s_S%s_L%03d_R%s_001.fastq.gz' \
          "${samples[index]}" "${numbers[index]}" "$lane" "$read"
        write_fastq "$base_dir/fastqs/lane${lane}/${project}/${filename}" \
          "${samples[index]}" "$lane" "$read" "$sequence"
      done
    done
  done

  for sample in "${existing[@]}"; do
    for read in 1 2; do
      sequence=$sequence_r1
      [[ $read == 2 ]] && sequence=$sequence_r2
      write_fastq "$base_dir/existing/${project}/${sample}_R${read}.fastq.gz" \
        "$sample" 3 "$read" "$sequence"
    done
  done
done

printf 'Project Name,PI Name,PI Email,Other Email,HPC Group Name,Internal,Preexisting Paths\nProject1,Jane Smith,jane@example.org,,smithlab,yes,%s/existing/Project1\nProject2,Alex Jones,alex@example.org,,joneslab,no,%s/existing/Project2\n' \
  "$base_dir" "$base_dir" > "$base_dir/project_info.csv"
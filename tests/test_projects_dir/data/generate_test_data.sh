#!/usr/bin/env bash
set -euo pipefail

base_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
sequence_r1=ACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGT
sequence_r2=TGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCA

write_fastq() {
  local destination=$1 sample_number=$2 lane=$3 read=$4 sequence=$5
  local quality=${sequence//?/I}
  mkdir -p "$(dirname "$destination")"
  {
    for record in {1..20}; do
      printf '@TEST:1:FLOWCELL:%s:1101:%s:%s %s:N:0:ACGTACGT\n%s\n+\n%s\n' \
        "$lane" "$sample_number" "$record" "$read" "$sequence" "$quality"
    done
  } | gzip -n > "$destination"
}

for project in Project1 Project2; do
  if [[ $project == Project1 ]]; then
    samples=(SampleA SampleB)
    numbers=(1 2)
    existing_samples=(SampleA SampleE)
    existing_numbers=(1 5)
  else
    samples=(SampleC SampleD)
    numbers=(3 4)
    existing_samples=(SampleC)
    existing_numbers=(3)
  fi

  for index in 0 1; do
    for lane in 1 2; do
      for read in 1 2; do
        sequence=$sequence_r1
        [[ $read == 2 ]] && sequence=$sequence_r2
        printf -v filename '%s_S%s_L%03d_R%s_001.fastq.gz' \
          "${samples[index]}" "${numbers[index]}" "$lane" "$read"
        write_fastq "$base_dir/new_data/$project/$filename" "${numbers[index]}" "$lane" "$read" "$sequence"
      done
    done
  done

  for index in "${!existing_samples[@]}"; do
    for read in 1 2; do
      sequence=$sequence_r1
      [[ $read == 2 ]] && sequence=$sequence_r2
      write_fastq "$base_dir/existing/$project/${existing_samples[index]}_R${read}.fastq.gz" \
        "${existing_numbers[index]}" 3 "$read" "$sequence"
    done
  done
done

printf 'Project Name,PI Name,PI Email,Other Email,HPC Group Name,Internal,Preexisting Paths\nProject1,Jane Smith,jane@example.org,,smithlab,yes,%s/existing/Project1\nProject2,Alex Jones,alex@example.org,,joneslab,no,%s/existing/Project2\n' \
  "$base_dir" "$base_dir" > "$base_dir/project_info.csv"
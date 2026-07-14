#!/usr/bin/env bash
# run_test.sh
#
# Runs the Nextflow concatenation test:
#   1. (Re)generates test FASTQ.gz data in data/
#   2. Invokes Nextflow with the local executor
#   3. Validates that output files have the expected read counts and lane order
#
# Usage:
#   bash test/concatenation/run_test.sh
#
# Exit code: 0 if all checks pass, 1 if any fail.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DATA_DIR="${SCRIPT_DIR}/data"
OUT_DIR="${SCRIPT_DIR}/test_output"
WORK_DIR="${SCRIPT_DIR}/work"

RED='\033[0;31m'
GREEN='\033[0;32m'
BOLD='\033[1m'
NC='\033[0m'

PASS=0
FAIL=0

pass() { echo -e "  ${GREEN}PASS${NC}  $1"; PASS=$((PASS + 1)); }
fail() { echo -e "  ${RED}FAIL${NC}  $1"; FAIL=$((FAIL + 1)); }

# ── Load Nextflow ─────────────────────────────────────────────────────────────
# `module` is only available in interactive login shells; skip gracefully if not.
if command -v module &>/dev/null; then
  module load nextflow
fi
if ! command -v nextflow &>/dev/null; then
  echo "Error: nextflow not found. Run 'module load nextflow' before this script." >&2
  exit 1
fi

# ── Run Nextflow ──────────────────────────────────────────────────────────────
echo -e "\n${BOLD}==> Running Nextflow concatenation test${NC}"
rm -rf "${OUT_DIR}" "${WORK_DIR}" "${SCRIPT_DIR}/.nextflow"

nextflow run "${SCRIPT_DIR}/test_concatenate.nf" \
  --data_dir "${DATA_DIR}" \
  --outdir "${OUT_DIR}" \
  -work-dir "${WORK_DIR}"

NF_EXIT=$?
if [[ ${NF_EXIT} -ne 0 ]]; then
  echo -e "\n${RED}Nextflow pipeline exited with code ${NF_EXIT}. Aborting validation.${NC}"
  exit 1
fi

# ── Validate output ───────────────────────────────────────────────────────────
echo -e "\n${BOLD}==> Validating output${NC}"

SAMPLES=("SAMPLE1" "SAMPLE2")
READS=("R1" "R2")
EXPECTED_READS=4   # 2 reads/file × 2 lanes

for sample in "${SAMPLES[@]}"; do
  for read in "${READS[@]}"; do
    outfile="${OUT_DIR}/${sample}_${read}.fastq.gz"
    tag="${sample}_${read}"

    # Test 1: output file exists
    if [[ -f "${outfile}" ]]; then
      pass "${tag}: output file exists"
    else
      fail "${tag}: output file missing (${outfile})"
      continue
    fi

    # Test 2: correct read count
    read_count=$(zcat "${outfile}" | awk 'NR%4==1' | wc -l)
    if [[ "${read_count}" -eq "${EXPECTED_READS}" ]]; then
      pass "${tag}: read count correct (${read_count})"
    else
      fail "${tag}: expected ${EXPECTED_READS} reads, got ${read_count}"
    fi

    # Test 3: FASTQ line count is a multiple of 4 (structural validity)
    total_lines=$(zcat "${outfile}" | wc -l)
    if (( total_lines % 4 == 0 )); then
      pass "${tag}: FASTQ structure valid (${total_lines} lines)"
    else
      fail "${tag}: FASTQ structure invalid (${total_lines} lines, not a multiple of 4)"
    fi

    # Test 4: lane order — L001 reads precede L002 reads
    first_header=$(zcat "${outfile}" | awk 'NR==1')
    last_header=$(zcat "${outfile}"  | awk 'NR%4==1' | tail -1)
    if echo "${first_header}" | grep -q "L001" && echo "${last_header}" | grep -q "L002"; then
      pass "${tag}: lane order correct (L001 before L002)"
    else
      fail "${tag}: unexpected lane order (first='${first_header}', last='${last_header}')"
    fi

    # Test 5: output is valid gzip
    if gzip -t "${outfile}" 2>/dev/null; then
      pass "${tag}: output is valid gzip"
    else
      fail "${tag}: output is not valid gzip"
    fi
  done
done

# ── Summary ───────────────────────────────────────────────────────────────────
echo -e "\n${BOLD}==> Results: ${GREEN}${PASS} passed${NC}${BOLD}, ${RED}${FAIL} failed${NC}"
echo ""

if [[ ${FAIL} -gt 0 ]]; then
  exit 1
fi

# Cleanup
rm -rf ${WORK_DIR}
rm -rf .nextflow*
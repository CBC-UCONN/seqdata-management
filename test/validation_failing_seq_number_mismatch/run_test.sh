#!/usr/bin/env bash
# run_test.sh
#
# Runs the Nextflow validation test for sequence count mismatch detection:
#   1. Invokes the validation pipeline on the test data
#   2. Validates that SAMPLE1 fails (R1 has 4 reads, R2 has 3) and SAMPLE2 passes
#
# Usage:
#   bash test/validation_failing_seq_number_mismatch/run_test.sh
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
echo -e "\n${BOLD}==> Running Nextflow validation test${NC}"
rm -rf "${OUT_DIR}" "${WORK_DIR}" "${SCRIPT_DIR}/.nextflow"

nextflow run "${SCRIPT_DIR}/test_validate.nf" \
  -c "${SCRIPT_DIR}/nextflow.config" \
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

RESULTS="${OUT_DIR}/results.tsv"
SAMPLES=("SAMPLE1" "SAMPLE2")

# Test 1: results file exists
if [[ -f "${RESULTS}" ]]; then
  pass "results.tsv exists"
else
  fail "results.tsv missing (${RESULTS})"
  echo -e "\n${BOLD}==> Results: ${GREEN}${PASS} passed${NC}${BOLD}, ${RED}${FAIL} failed${NC}"
  exit 1
fi

# SAMPLE1 has a read count mismatch between R1 (4 reads) and R2 (3 reads) and is expected to fail; SAMPLE2 should pass
declare -A EXPECTED_EXIT=( [SAMPLE1]="1" [SAMPLE2]="0" )

for sample in "${SAMPLES[@]}"; do
  # Test 2: sample appears in results
  row=$(grep -P "^${sample}\t" "${RESULTS}" || true)
  if [[ -z "${row}" ]]; then
    fail "${sample}: not found in results.tsv"
    continue
  fi
  pass "${sample}: found in results.tsv"

  # Test 3: exit code matches expectation
  exit_code=$(echo "${row}" | cut -f2)
  expected="${EXPECTED_EXIT[${sample}]}"
  if [[ "${exit_code}" == "${expected}" ]]; then
    if [[ "${expected}" == "0" ]]; then
      pass "${sample}: validation passed as expected (exit code 0)"
    else
      pass "${sample}: validation failed as expected (exit code ${exit_code})"
    fi
  else
    fastq_names=$(echo "${row}" | cut -f3)
    fail "${sample}: expected exit code ${expected}, got ${exit_code} (files: ${fastq_names})"
  fi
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

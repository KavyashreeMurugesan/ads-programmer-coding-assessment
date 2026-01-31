#!/usr/bin/env bash
set -euo pipefail

# One-command runner for Questions 1-3 (R) + Q4 CSV export.
# Creates/overwrites per-question log files under each question's `logs/` folder.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

RSCRIPT="${RSCRIPT:-/Library/Frameworks/R.framework/Resources/bin/Rscript}"

if ! command -v "$RSCRIPT" >/dev/null 2>&1; then
  echo "ERROR: Rscript not found at: $RSCRIPT" >&2
  echo "Set RSCRIPT=/path/to/Rscript and retry." >&2
  exit 1
fi

mkdir -p question_1_sdtm/logs question_2_adam/logs question_3_tlg/logs

echo "== Running Q1 ==" | tee "question_1_sdtm/logs/01_create_ds_domain.log"
"$RSCRIPT" -e "source('question_1_sdtm/01_create_ds_domain.R')" 2>&1 | tee -a "question_1_sdtm/logs/01_create_ds_domain.log"

echo "== Running Q2 ==" | tee "question_2_adam/logs/create_adsl.log"
"$RSCRIPT" -e "source('question_2_adam/create_adsl.R')" 2>&1 | tee -a "question_2_adam/logs/create_adsl.log"

echo "== Running Q3 Table ==" | tee "question_3_tlg/logs/01_create_ae_summary_table.log"
"$RSCRIPT" -e "source('question_3_tlg/01_create_ae_summary_table.R')" 2>&1 | tee -a "question_3_tlg/logs/01_create_ae_summary_table.log"

echo "== Running Q3 Plots ==" | tee "question_3_tlg/logs/02_create_visualizations.log"
"$RSCRIPT" -e "source('question_3_tlg/02_create_visualizations.R')" 2>&1 | tee -a "question_3_tlg/logs/02_create_visualizations.log"

echo "== Exporting adae.csv for Q4 ==" | tee "question_4_python/make_adae_csv.log"
"$RSCRIPT" -e "source('question_4_python/make_adae_csv.R')" 2>&1 | tee -a "question_4_python/make_adae_csv.log"

echo "All R outputs/logs generated."


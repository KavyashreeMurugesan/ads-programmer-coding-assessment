#!/usr/bin/env bash
set -euo pipefail

# Runner for Question 4 (Python). Assumes `question_4_python/adae.csv` exists.
# Creates a venv in question_4_python/.venv (gitignored) and runs the demo queries.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT/question_4_python"

python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
python clinical_data_assistant.py


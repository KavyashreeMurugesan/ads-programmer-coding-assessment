## ADS Programmer Coding Assessment (Pharmaverse + Python)

This repository contains my solutions for the **Analytical Data Science Programmer Coding Assessment**.

### Repo structure

- `question_1_sdtm/`: SDTM **DS** domain creation using `{sdtm.oak}` from `pharmaverseraw::ds_raw`
- `question_2_adam/`: ADaM **ADSL** creation using `{admiral}` from SDTM sources
- `question_3_tlg/`: TLG outputs (AE summary table + plots) using `{gtreg}/{gtsummary}` and `{ggplot2}`
- `question_4_python/`: (Bonus) GenAI Clinical Data Assistant (LLM + LangChain) that turns NL questions into Pandas filters

Each question folder contains:

- **scripts** (named exactly as requested in the PDF where applicable)
- an `output/` folder (created by scripts) with generated datasets/tables/plots
- a `logs/` folder (created by scripts) with a `.log` transcript proving the script ran error-free

### One-command run (recommended)

From repo root:

```bash
bash run_all.sh
```

This generates:
- Q1 DS dataset + `question_1_sdtm/logs/01_create_ds_domain.log`
- Q2 ADSL dataset + `question_2_adam/logs/create_adsl.log`
- Q3 HTML table + 2 PNG plots + `question_3_tlg/logs/*.log`
- Q4 input file `question_4_python/adae.csv` (from `pharmaversesdtm::ae`)

### How to run (R questions 1–3) manually

Open R (or Posit Cloud), set your working directory to repo root, then run:

```r
source("question_1_sdtm/01_create_ds_domain.R")
source("question_2_adam/create_adsl.R")
source("question_3_tlg/01_create_ae_summary_table.R")
source("question_3_tlg/02_create_visualizations.R")
```

Notes:

- R version: **4.2+**
- Packages used include: `{sdtm.oak}`, `{admiral}`, `{pharmaverseraw}`, `{pharmaversesdtm}`, `{pharmaverseadam}`, `{dplyr}`, `{tidyr}`, `{ggplot2}`, `{gt}`, `{gtsummary}`, `{gtreg}`

### How to run (Python Question 4)

From repo root (after `run_all.sh` creates `adae.csv`):

```bash
bash run_q4.sh
```

Or manually from `question_4_python/`:

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
python clinical_data_assistant.py
```

If you have an OpenAI API key, set it:

```bash
export OPENAI_API_KEY="..."
```

If no key is set, the script uses a **mock LLM** but still executes the full flow: **Prompt → JSON Parse → Pandas Filter**.


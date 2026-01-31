# Run all assessment scripts (R parts)
#
# This is a convenience runner to generate all required R outputs + logs in one go.
# Intended to be executed in Posit Cloud (recommended by the PDF) or any machine with:
#   - R 4.2+
#   - internet access to install CRAN packages
#
# Usage (from repo root):
#   source("run_all.R")

# Ensure a CRAN mirror is set for non-interactive sessions (e.g., Rscript)
if (is.null(getOption("repos")) || identical(getOption("repos")[["CRAN"]], "@CRAN@") || is.na(getOption("repos")[["CRAN"]])) {
  options(repos = c(CRAN = "https://cloud.r-project.org"))
}

required_pkgs <- c(
  "dplyr",
  "tidyr",
  "forcats",
  "ggplot2",
  "scales",
  "gt",
  "gtsummary",
  "gtreg",
  "sdtm.oak",
  "admiral",
  "pharmaverseraw",
  "pharmaversesdtm",
  "pharmaverseadam"
)

to_install <- required_pkgs[!vapply(required_pkgs, requireNamespace, FUN.VALUE = logical(1), quietly = TRUE)]
if (length(to_install) > 0) {
  install.packages(to_install)
}

cat("Running all R scripts...\n\n")

source("question_1_sdtm/01_create_ds_domain.R")
source("question_2_adam/create_adsl.R")
source("question_3_tlg/01_create_ae_summary_table.R")
source("question_3_tlg/02_create_visualizations.R")
source("question_4_python/make_adae_csv.R")

cat("\nAll done.\n")


# Question 3 (Part 1): TLG - Adverse Events Summary Table
#
# Objective:
#   Create a summary table of treatment-emergent adverse events (TEAEs),
#   similar to FDA Table 10, using {gtsummary}-ecosystem tooling.
#
# Inputs:
#   - pharmaverseadam::adae
#   - pharmaverseadam::adsl
#
# Output:
#   - question_3_tlg/output/ae_summary_table.html
# Log:
#   - question_3_tlg/logs/01_create_ae_summary_table.log

suppressPackageStartupMessages({
  library(dplyr)
  library(gtsummary)
  library(gt)
  library(gtreg)
})

.here <- function(...) file.path("question_3_tlg", ...)
.dir_create <- function(path) if (!dir.exists(path)) dir.create(path, recursive = TRUE)

.dir_create(.here("output"))
.dir_create(.here("logs"))

log_file <- .here("logs", "01_create_ae_summary_table.log")
zz <- file(log_file, open = "wt")
sink(zz)
sink(zz, type = "message")
on.exit({
  sink(type = "message")
  sink()
  close(zz)
}, add = TRUE)

cat("Running: question_3_tlg/01_create_ae_summary_table.R\n\n")

adae <- pharmaverseadam::adae
adsl <- pharmaverseadam::adsl %>% select(USUBJID, ACTARM)

# Treatment-emergent AE records only
adae_teae <- adae %>%
  filter(.data$TRTEMFL == "Y") %>%
  select(USUBJID, ACTARM, AESOC, AETERM)

# Add an Overall/Total "treatment group" (requested: include total column)
adsl_total <- bind_rows(
  adsl,
  adsl %>% mutate(ACTARM = "Overall")
)

adae_teae_total <- bind_rows(
  adae_teae,
  adae_teae %>% mutate(ACTARM = "Overall")
)

# Create TEAE summary table:
# - unique subjects (id = USUBJID)
# - SOC + PT style
# - stratified by treatment group (ACTARM) including "Overall"
tbl <- adae_teae_total %>%
  gtreg::tbl_ae(
  id_df = adsl_total,
  id = USUBJID,
  ae = AETERM,
  soc = AESOC,
  strata = ACTARM
  ) %>%
  modify_header(label = "**System Organ Class / Preferred Term**") %>%
  modify_spanning_header(all_stat_cols() ~ "**Subjects with ≥1 TEAE, n (%)**") %>%
  bold_labels()

# Export to HTML
out_html <- .here("output", "ae_summary_table.html")
gt_obj <- as_gt(tbl)
gt::gtsave(gt_obj, out_html)

cat("AE summary table written to:\n")
cat(" - ", out_html, "\n", sep = "")

cat("\nSession info:\n")
print(sessionInfo())


# Question 1: SDTM DS Domain Creation using {sdtm.oak}
#
# Objective:
#   Create an SDTM Disposition (DS) domain dataset from raw clinical trial data
#   using the {sdtm.oak} mapping/derivation framework.
#
# Inputs:
#   - pharmaverseraw::ds_raw
#   - study controlled terminology: `study_ct` (created in-code if not available)
#   - pharmaversesdtm::dm (used for study day derivation)
#
# Outputs (written under question_1_sdtm/output):
#   - ds.rds
#   - ds.csv
# Logs (written under question_1_sdtm/logs):
#   - 01_create_ds_domain.log

suppressPackageStartupMessages({
  library(dplyr)
  library(sdtm.oak)
})

.here <- function(...) file.path("question_1_sdtm", ...)
.dir_create <- function(path) if (!dir.exists(path)) dir.create(path, recursive = TRUE)

.dir_create(.here("output"))
.dir_create(.here("logs"))

log_file <- .here("logs", "01_create_ds_domain.log")
zz <- file(log_file, open = "wt")
sink(zz)
sink(zz, type = "message")
on.exit({
  sink(type = "message")
  sink()
  close(zz)
}, add = TRUE)

cat("Running: question_1_sdtm/01_create_ds_domain.R\n\n")

# -----------------------------
# Controlled terminology (study_ct)
# -----------------------------
# The assessment allows either downloading study_ct from GitHub, using an example,
# or creating it with the provided code. We create it here to keep this script
# fully self-contained.
study_ct <-
  data.frame(
    stringsAsFactors = FALSE,
    codelist_code = c(
      "C66727", "C66727", "C66727", "C66727", "C66727",
      "C66727", "C66727", "C66727", "C66727", "C66727"
    ),
    term_code = c(
      "C41331", "C25250", "C28554", "C48226", "C48227",
      "C48250", "C142185", "C49628", "C49632", "C49634"
    ),
    term_value = c(
      "ADVERSE EVENT", "COMPLETED", "DEATH", "LACK OF EFFICACY", "LOST TO FOLLOW-UP",
      "PHYSICIAN DECISION", "PROTOCOL VIOLATION", "SCREEN FAILURE",
      "STUDY TERMINATED BY SPONSOR", "WITHDRAWAL BY SUBJECT"
    ),
    collected_value = c(
      "Adverse Event", "Complete", "Dead", "Lack of Efficacy", "Lost To Follow-Up",
      "Physician Decision", "Protocol Violation", "Trial Screen Failure",
      "Study Terminated By Sponsor", "Withdrawal by Subject"
    ),
    term_preferred_term = c(
      "AE", "Completed", "Died", NA, NA, NA, "Violation",
      "Failure to Meet Inclusion/Exclusion Criteria", NA, "Dropout"
    ),
    term_synonyms = c(
      "ADVERSE EVENT", "COMPLETE", "Death", NA, NA, NA, NA, NA, NA,
      "Discontinued Participation"
    )
  )

# -----------------------------
# Read input raw data
# -----------------------------
ds_raw <- pharmaverseraw::ds_raw %>%
  generate_oak_id_vars(pat_var = "PATNUM", raw_src = "ds")

dm <- pharmaversesdtm::dm

# -----------------------------
# Build visit mapping (INSTANCE -> VISIT/VISITNUM)
# -----------------------------
# `ds_raw$INSTANCE` was created from `pharmaversesdtm::ds$VISIT` via Title Case.
visit_map <- pharmaversesdtm::ds %>%
  distinct(VISIT, VISITNUM) %>%
  mutate(INSTANCE = tools::toTitleCase(tolower(.data$VISIT)))

# -----------------------------
# Prepare raw variables for mapping
# -----------------------------
ds_raw2 <- ds_raw %>%
  left_join(visit_map, by = "INSTANCE") %>%
  mutate(
    STUDYID = .data$STUDY,
    DOMAIN = "DS",
    # DSTERM: collected term. For "OTHER EVENT" records, the collected term is OTHERSP.
    DSTERM = dplyr::coalesce(.data[["IT.DSTERM"]], .data$OTHERSP),
    # Reconstruct DSCAT (raw does not carry it directly).
    DSCAT = ifelse(!is.na(.data$OTHERSP), "OTHER EVENT", "DISPOSITION EVENT")
  )

# -----------------------------
# Create DS domain (using {sdtm.oak} utilities)
# -----------------------------
ds <- ds_raw2 %>%
  mutate(
    # DSDECOD: controlled terminology mapping to SDTM term_value (uppercase)
    DSDECOD = ct_map(
      x = .data[["IT.DSDECOD"]],
      ct_spec = study_ct,
      ct_clst = "C66727",
      from = c("collected_value", "term_synonyms", "term_preferred_term"),
      to = "term_value"
    ),
    # DSDTC: collection date/time in ISO8601
    DSDTC = create_iso8601(
      .data$DSDTCOL,
      .data$DSTMCOL,
      .format = c(list(c("m-d-Y", "m-d-y")), "H:M")
    ),
    # DSSTDTC: disposition start date in ISO8601
    DSSTDTC = create_iso8601(
      .data[["IT.DSSTDAT"]],
      .format = "m-d-Y"
    ),
    # USUBJID standard in pilot data
    USUBJID = paste0(.data$STUDYID, "-", .data$PATNUM),
    # Pass-through derived/lookup values
    VISIT = .data$VISIT,
    VISITNUM = .data$VISITNUM,
    DSCAT = .data$DSCAT
  ) %>%
  # Sequence per subject, ordered by disposition start date then term
  arrange(.data$USUBJID, .data$DSSTDTC, .data$DSTERM) %>%
  derive_seq(tgt_var = "DSSEQ", rec_vars = c("USUBJID", "DSSTDTC", "DSTERM")) %>%
  # Study day for DSSTDTC relative to first treatment date-time in DM
  derive_study_day(
    sdtm_in = .,
    dm_domain = dm,
    tgdt = "DSSTDTC",
    refdt = "RFXSTDTC",
    study_day_var = "DSSTDY"
  ) %>%
  select(
    STUDYID, DOMAIN, USUBJID, DSSEQ,
    DSTERM, DSDECOD, DSCAT,
    VISITNUM, VISIT,
    DSDTC, DSSTDTC, DSSTDY
  ) %>%
  arrange(.data$USUBJID, .data$DSSEQ)

cat("DS domain created.\n")
cat("Rows:", nrow(ds), "\n")
cat("Distinct subjects:", n_distinct(ds$USUBJID), "\n\n")

# -----------------------------
# Save outputs
# -----------------------------
saveRDS(ds, .here("output", "ds.rds"))
write.csv(ds, .here("output", "ds.csv"), row.names = FALSE, na = "")

cat("\nOutputs written to:\n")
cat(" - ", .here("output", "ds.rds"), "\n", sep = "")
cat(" - ", .here("output", "ds.csv"), "\n", sep = "")

cat("\nSession info:\n")
print(sessionInfo())


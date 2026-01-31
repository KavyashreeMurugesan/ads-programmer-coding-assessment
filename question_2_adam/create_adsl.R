# Question 2: ADaM ADSL Dataset Creation using {admiral}
#
# Objective:
#   Create an ADSL (Subject Level) ADaM dataset from SDTM sources using
#   {admiral} family of packages where possible.
#
# Inputs:
#   pharmaversesdtm::dm, vs, ex, ds, ae
#
# Required derivations in this assessment:
#   - AGEGR9 / AGEGR9N
#   - TRTSDTM / TRTSTMF
#   - ITTFL
#   - LSTAVLDT
#
# Outputs (written under question_2_adam/output):
#   - adsl.rds
#   - adsl.csv
# Logs (written under question_2_adam/logs):
#   - create_adsl.log

suppressPackageStartupMessages({
  library(dplyr)
  library(admiral)
})

.here <- function(...) file.path("question_2_adam", ...)
.dir_create <- function(path) if (!dir.exists(path)) dir.create(path, recursive = TRUE)

.dir_create(.here("output"))
.dir_create(.here("logs"))

log_file <- .here("logs", "create_adsl.log")
zz <- file(log_file, open = "wt")
sink(zz)
sink(zz, type = "message")
on.exit({
  sink(type = "message")
  sink()
  close(zz)
}, add = TRUE)

cat("Running: question_2_adam/create_adsl.R\n\n")

# -----------------------------
# Inputs
# -----------------------------
dm <- pharmaversesdtm::dm
vs <- pharmaversesdtm::vs
ex <- pharmaversesdtm::ex
ds <- pharmaversesdtm::ds
ae <- pharmaversesdtm::ae

# -----------------------------
# Helper: valid dose definition (per assessment NOTE)
# -----------------------------
is_valid_dose <- function(exdose, extrt) {
  (exdose > 0) | (exdose == 0 & grepl("PLACEBO", extrt, ignore.case = TRUE))
}

# -----------------------------
# Derive treatment start/end datetimes from EX
# -----------------------------
ex_valid <- ex %>%
  filter(
    is_valid_dose(.data$EXDOSE, .data$EXTRT),
    !is.na(convert_dtc_to_dt(.data$EXSTDTC, highest_imputation = "n"))
  ) %>%
  # Derive EXSTDTM by imputing missing time parts to 00:00:00
  derive_vars_dtm(
    dtc = EXSTDTC,
    new_vars_prefix = "EXST",
    highest_imputation = "s",
    time_imputation = "00:00:00",
    flag_imputation = "none"
  )

first_ex <- ex_valid %>%
  arrange(.data$USUBJID, .data$EXSTDTM) %>%
  group_by(.data$USUBJID) %>%
  slice(1) %>%
  ungroup() %>%
  transmute(
    USUBJID,
    TRTSDTM = .data$EXSTDTM,
    # Populate TRTSTMF only when hours/minutes were imputed; ignore seconds-only imputation.
    TRTSTMF = compute_tmf(.data$EXSTDTC, .data$EXSTDTM, ignore_seconds_flag = TRUE)
  )

last_ex <- ex_valid %>%
  arrange(.data$USUBJID, desc(.data$EXSTDTM)) %>%
  group_by(.data$USUBJID) %>%
  slice(1) %>%
  ungroup() %>%
  transmute(
    USUBJID,
    TRTEDTM = .data$EXSTDTM
  )

# -----------------------------
# Derive AGEGR9 / AGEGR9N, ITTFL
# -----------------------------
adsl <- dm %>%
  transmute(
    STUDYID,
    USUBJID,
    SUBJID,
    SITEID,
    AGE,
    SEX,
    RACE,
    ETHNIC,
    ARM,
    ACTARM
  ) %>%
  mutate(
    AGEGR9 = dplyr::case_when(
      is.na(.data$AGE) ~ NA_character_,
      .data$AGE < 18 ~ "<18",
      .data$AGE <= 50 ~ "18 - 50",
      .data$AGE > 50 ~ ">50"
    ),
    AGEGR9N = dplyr::case_when(
      is.na(.data$AGEGR9) ~ NA_integer_,
      .data$AGEGR9 == "<18" ~ 1L,
      .data$AGEGR9 == "18 - 50" ~ 2L,
      .data$AGEGR9 == ">50" ~ 3L
    ),
    ITTFL = ifelse(is.na(.data$ARM) | .data$ARM == "", "N", "Y")
  ) %>%
  left_join(first_ex, by = "USUBJID") %>%
  left_join(last_ex, by = "USUBJID")

# -----------------------------
# Derive LSTAVLDT (last known alive date)
# -----------------------------
# (1) VS: last complete date with a valid test result
vs_alive <- vs %>%
  mutate(
    VSDT = convert_dtc_to_dt(.data$VSDTC, highest_imputation = "n")
  ) %>%
  filter(
    !is.na(.data$VSDT),
    # valid test result: VSSTRESN and VSSTRESC not both missing
    !(is.na(.data$VSSTRESN) & (is.na(.data$VSSTRESC) | .data$VSSTRESC == ""))
  ) %>%
  group_by(.data$USUBJID) %>%
  summarize(VS_LSTDT = max(.data$VSDT), .groups = "drop")

# (2) AE: last complete onset date
ae_alive <- ae %>%
  mutate(AESDT = convert_dtc_to_dt(.data$AESTDTC, highest_imputation = "n")) %>%
  filter(!is.na(.data$AESDT)) %>%
  group_by(.data$USUBJID) %>%
  summarize(AE_LSTDT = max(.data$AESDT), .groups = "drop")

# (3) DS: last complete disposition start date
ds_alive <- ds %>%
  mutate(DSSTDT = convert_dtc_to_dt(.data$DSSTDTC, highest_imputation = "n")) %>%
  filter(!is.na(.data$DSSTDT)) %>%
  group_by(.data$USUBJID) %>%
  summarize(DS_LSTDT = max(.data$DSSTDT), .groups = "drop")

# (4) Treatment: last date of treatment administration (valid dose) from TRTEDTM
trt_alive <- adsl %>%
  mutate(TRTEDT = as.Date(.data$TRTEDTM)) %>%
  filter(!is.na(.data$TRTEDT)) %>%
  transmute(USUBJID, TRT_LSTDT = .data$TRTEDT)

adsl <- adsl %>%
  left_join(vs_alive, by = "USUBJID") %>%
  left_join(ae_alive, by = "USUBJID") %>%
  left_join(ds_alive, by = "USUBJID") %>%
  left_join(trt_alive, by = "USUBJID") %>%
  mutate(
    # Robust max-date across components, returning NA if all are missing.
    LSTAVLDT = {
      dates <- c(.data$VS_LSTDT, .data$AE_LSTDT, .data$DS_LSTDT, .data$TRT_LSTDT)
      if (all(is.na(dates))) {
        as.Date(NA)
      } else {
        max(dates, na.rm = TRUE)
      }
    }
  ) %>%
  select(
    STUDYID, USUBJID, SUBJID, SITEID,
    AGE, AGEGR9, AGEGR9N, SEX, RACE, ETHNIC,
    ARM, ACTARM,
    ITTFL,
    TRTSDTM, TRTSTMF, TRTEDTM,
    LSTAVLDT
  ) %>%
  arrange(.data$USUBJID)

cat("ADSL created.\n")
cat("Rows:", nrow(adsl), "\n\n")

# -----------------------------
# Save outputs
# -----------------------------
saveRDS(adsl, .here("output", "adsl.rds"))
write.csv(adsl, .here("output", "adsl.csv"), row.names = FALSE, na = "")

cat("\nOutputs written to:\n")
cat(" - ", .here("output", "adsl.rds"), "\n", sep = "")
cat(" - ", .here("output", "adsl.csv"), "\n", sep = "")

cat("\nSession info:\n")
print(sessionInfo())


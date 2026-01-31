# Helper script for Question 4 (Python)
#
# The PDF mentions an input file named "adae.csv" (and references pharmaversesdtm::ae).
# This script exports `pharmaversesdtm::ae` to question_4_python/adae.csv so the
# Python assistant can run locally without any manual data prep.

suppressPackageStartupMessages({
  library(dplyr)
})

out <- file.path("question_4_python", "adae.csv")

ae <- pharmaversesdtm::ae %>%
  select(USUBJID, AESOC, AETERM, AESEV, AESTDTC, AEENDTC)

write.csv(ae, out, row.names = FALSE, na = "")
cat("Wrote:", out, "\n")


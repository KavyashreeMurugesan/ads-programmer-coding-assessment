# Question 3 (Part 2): TLG - Adverse Events Visualizations
#
# Inputs:
#   - pharmaverseadam::adae
#   - pharmaverseadam::adsl
#
# Outputs:
#   - question_3_tlg/output/plot_1_ae_severity_by_trt.png
#   - question_3_tlg/output/plot_2_top10_ae_incidence_ci.png
# Log:
#   - question_3_tlg/logs/02_create_visualizations.log

suppressPackageStartupMessages({
  library(dplyr)
  library(ggplot2)
  library(forcats)
  library(tidyr)
  library(scales)
})

.here <- function(...) file.path("question_3_tlg", ...)
.dir_create <- function(path) if (!dir.exists(path)) dir.create(path, recursive = TRUE)

.dir_create(.here("output"))
.dir_create(.here("logs"))

log_file <- .here("logs", "02_create_visualizations.log")
zz <- file(log_file, open = "wt")
sink(zz)
sink(zz, type = "message")
on.exit({
  sink(type = "message")
  sink()
  close(zz)
}, add = TRUE)

cat("Running: question_3_tlg/02_create_visualizations.R\n\n")

adae <- pharmaverseadam::adae
adsl <- pharmaverseadam::adsl %>% select(USUBJID, ACTARM)

adae_teae <- adae %>%
  filter(.data$TRTEMFL == "Y") %>%
  select(USUBJID, ACTARM, AETERM, AESEV)

# -----------------------------
# Plot 1: AE severity distribution by treatment
# -----------------------------
sev_counts <- adae_teae %>%
  filter(!is.na(.data$AESEV), .data$AESEV != "") %>%
  distinct(USUBJID, ACTARM, AESEV) %>%
  count(ACTARM, AESEV, name = "n") %>%
  group_by(ACTARM) %>%
  mutate(pct = 100 * .data$n / sum(.data$n)) %>%
  ungroup()

p1 <- ggplot(sev_counts, aes(x = ACTARM, y = pct, fill = AESEV)) +
  geom_col(position = "stack", color = "white") +
  labs(
    title = "TEAE Severity Distribution by Treatment",
    x = "Treatment (ACTARM)",
    y = "Percent of subjects with ≥1 TEAE by severity",
    fill = "AESEV"
  ) +
  theme_minimal(base_size = 12) +
  theme(axis.text.x = element_text(angle = 20, hjust = 1))

out_p1 <- .here("output", "plot_1_ae_severity_by_trt.png")
ggsave(out_p1, p1, width = 10, height = 5, dpi = 300)
cat("Saved plot 1:", out_p1, "\n")

# -----------------------------
# Plot 2: Top 10 most frequent AEs with 95% CI for incidence rates
# -----------------------------
denoms <- adsl %>%
  distinct(USUBJID, ACTARM) %>%
  count(ACTARM, name = "N")

subj_term <- adae_teae %>%
  filter(!is.na(.data$AETERM), .data$AETERM != "") %>%
  distinct(USUBJID, ACTARM, AETERM)

top10_terms <- subj_term %>%
  count(AETERM, name = "n_overall") %>%
  arrange(desc(.data$n_overall), .data$AETERM) %>%
  slice_head(n = 10) %>%
  pull(AETERM)

wilson_ci <- function(x, n, alpha = 0.05) {
  if (is.na(x) || is.na(n) || n <= 0) {
    return(c(lower = NA_real_, upper = NA_real_))
  }
  z <- qnorm(1 - alpha / 2)
  phat <- x / n
  denom <- 1 + (z^2 / n)
  center <- (phat + (z^2 / (2 * n))) / denom
  half <- (z * sqrt((phat * (1 - phat) / n) + (z^2 / (4 * n^2)))) / denom
  c(lower = max(0, center - half), upper = min(1, center + half))
}

inc <- subj_term %>%
  filter(.data$AETERM %in% top10_terms) %>%
  count(ACTARM, AETERM, name = "x") %>%
  right_join(
    tidyr::expand_grid(ACTARM = unique(denoms$ACTARM), AETERM = top10_terms),
    by = c("ACTARM", "AETERM")
  ) %>%
  mutate(x = ifelse(is.na(.data$x), 0L, .data$x)) %>%
  left_join(denoms, by = "ACTARM") %>%
  rowwise() %>%
  mutate(
    p = .data$x / .data$N,
    ci = list(wilson_ci(.data$x, .data$N)),
    lower = ci[["lower"]],
    upper = ci[["upper"]]
  ) %>%
  ungroup() %>%
  mutate(
    AETERM = forcats::fct_reorder(.data$AETERM, .data$p, .fun = max)
  )

p2 <- ggplot(inc, aes(x = p, y = AETERM, color = ACTARM)) +
  geom_point(position = position_dodge(width = 0.5)) +
  geom_errorbarh(aes(xmin = lower, xmax = upper), height = 0.2, position = position_dodge(width = 0.5)) +
  scale_x_continuous(labels = scales::percent_format(accuracy = 1)) +
  labs(
    title = "Top 10 TEAEs: Incidence by Treatment (95% CI)",
    x = "Incidence (subjects with ≥1 TEAE / N)",
    y = "AETERM",
    color = "ACTARM"
  ) +
  theme_minimal(base_size = 12)

out_p2 <- .here("output", "plot_2_top10_ae_incidence_ci.png")
ggsave(out_p2, p2, width = 10, height = 6, dpi = 300)
cat("Saved plot 2:", out_p2, "\n")

cat("\nSession info:\n")
print(sessionInfo())


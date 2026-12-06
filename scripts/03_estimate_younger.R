# Spillover effects of the BVJ expansion on younger siblings (aged 10-14).
# Difference-in-differences: families whose focal adolescent is 16 (treated) versus 15 (control),
# PNAD 2006 (pre) versus PNAD 2009 (post). Base R only.
#
# Usage (from the project folder):
#   Rscript scripts/03_estimate_younger.R
#   Rscript scripts/03_estimate_younger.R <analysis_people.csv.gz> <results folder>

args <- commandArgs(trailingOnly = TRUE)
script_arg <- grep("^--file=", commandArgs(FALSE), value = TRUE)
project <- if (length(script_arg) > 0) {
  dirname(dirname(normalizePath(sub("^--file=", "", script_arg[1]))))
} else getwd()
source(file.path(project, "scripts", "did_functions.R"))

input <- if (length(args) >= 1) args[1] else file.path(project, "data", "processed", "analysis_people.csv.gz")
results <- if (length(args) >= 2) args[2] else file.path(project, "results", "spillover")
if (!file.exists(input)) stop("Input file not found: ", input)
dir.create(results, recursive = TRUE, showWarnings = FALSE)

data <- read.csv(input, na.strings = c("", "NA"), stringsAsFactors = FALSE)
data$sibling_sample <- is_true(data$sibling_sample)
younger <- subset(data, role == "younger" & sibling_sample & year %in% c(2006, 2009))
younger$post <- as.integer(younger$year == 2009)
younger$treat <- as.integer(younger$treat)
# Siblings in one family share a PSU, so clustering at the PSU also covers sibling correlation.
younger$cluster <- paste(younger$state, younger$stratum, younger$psu, sep = "_")
younger$state <- factor(younger$state)
younger$head_race <- factor(younger$head_race)
younger$family_structure <- factor(younger$family_structure)
younger$age_f <- factor(younger$age)
cat("Younger siblings:", nrow(younger), "| families:",
    nrow(unique(younger[, c("year", "control", "serial")])),
    "| PSU clusters:", length(unique(younger$cluster)), "\n")

outcomes <- c(
  school = "School attendance", employed = "Employment", paid_work = "Positive labor earnings",
  work_hours = "Weekly hours, all jobs", main_work_hours = "Weekly hours, main job",
  earnings_real = "Monthly earnings, all jobs (September 2009 BRL)",
  main_earnings_real = "Monthly earnings, main job (September 2009 BRL)",
  school_only = "School only", work_only = "Work only", school_and_work = "School and work",
  neither = "Neither school nor work", chores = "Domestic chores", chores_hours = "Weekly domestic hours"
)
binary_outcomes <- c("school", "employed", "paid_work", "school_only", "work_only", "school_and_work", "neither", "chores")
# Pre-specified primary outcomes (one per channel: schooling, child labor, domestic work).
# Holm-adjusted p-values are computed within this family only; all others are exploratory.
primary <- c("school", "employed", "work_hours", "chores_hours")

# No local youth wage control here: that variable is only defined for 15- and 16-year-olds.
controls <- c("female", "age_f", "n_children", "parent_age", "parent_school",
              "head_race", "family_structure", "urban", "state")
specifications <- list(
  unweighted_unadjusted = list(controls = character(), weighted = FALSE),
  unweighted_adjusted   = list(controls = controls, weighted = FALSE),
  survey_unadjusted     = list(controls = character(), weighted = TRUE),
  survey_adjusted       = list(controls = controls, weighted = TRUE)  # main specification
)

rows <- list()
for (specification in names(specifications)) {
  spec <- specifications[[specification]]
  for (outcome in names(outcomes)) {
    rows[[length(rows) + 1L]] <- estimate_did(
      younger, outcome, spec$controls, spec$weighted, cluster = TRUE,
      sample = "sibling_younger", specification = specification, label = unname(outcomes[outcome]))
  }
}
table <- do.call(rbind, rows)
table$unit <- ifelse(table$outcome %in% binary_outcomes, "probability",
                     ifelse(grepl("earnings", table$outcome), "2009 BRL per month", "hours per week"))
table$primary <- table$outcome %in% primary
table$p_holm <- NA_real_
for (specification in names(specifications)) {
  idx <- which(table$specification == specification & table$primary & table$status == "OK")
  table$p_holm[idx] <- p.adjust(table$p_value[idx], method = "holm")
}
write.csv(table, file.path(results, "did_younger.csv"), row.names = FALSE, na = "")

# Weighted four-cell means: shows whether an effect comes from the treated or from the control group.
weighted_cell <- function(frame, variable, treat, post) {
  s <- frame$treat == treat & frame$post == post & !is.na(frame[[variable]]) &
    !is.na(frame$person_weight) & frame$person_weight > 0
  if (!any(s)) return(NA_real_)
  weighted.mean(frame[[variable]][s], frame$person_weight[s])
}
cells <- do.call(rbind, lapply(names(outcomes), function(v) {
  data.frame(outcome = v,
             control_2006 = weighted_cell(younger, v, 0, 0), control_2009 = weighted_cell(younger, v, 0, 1),
             treated_2006 = weighted_cell(younger, v, 1, 0), treated_2009 = weighted_cell(younger, v, 1, 1))
}))
cells$change_control <- cells$control_2009 - cells$control_2006
cells$change_treated <- cells$treated_2009 - cells$treated_2006
cells$raw_did <- cells$change_treated - cells$change_control
write.csv(cells, file.path(results, "cell_means_younger.csv"), row.names = FALSE)

format_result <- function(row) {
  if (row$status != "OK") return(c("NA", "NA", "NA", "NA", "NA", as.character(row$n)))
  scale <- if (row$outcome %in% binary_outcomes) 100 else 1
  c(sprintf("%.2f", row$estimate * scale), sprintf("%.2f", row$std_error * scale),
    sprintf("[%.2f, %.2f]", row$ci_low * scale, row$ci_high * scale),
    ifelse(is.na(row$p_value), "NA", sprintf("%.3f", row$p_value)),
    ifelse(is.na(row$p_holm), "-", sprintf("%.3f", row$p_holm)), as.character(row$n))
}
report <- c(
  "# Spillover effects of the Bolsa Fam\u00edlia expansion on younger siblings (10-14)", "",
  "PNAD 2006 and 2009 | Difference-in-differences | Intention to treat", "",
  "Survey-weighted estimates with demographic and family controls (including age dummies and state fixed effects),",
  "standard errors clustered at the PNAD primary sampling unit. Binary outcomes in percentage points, earnings in",
  "September 2009 reais, hours per week. Holm p-values are shown for the four primary outcomes only", "",
  "| Outcome | DiD effect | SE | 95% CI | p-value | Holm p (primary) | N |",
  "| --- | ---: | ---: | ---: | ---: | ---: | ---: |"
)
main <- subset(table, specification == "survey_adjusted")
for (i in seq_len(nrow(main))) {
  report <- c(report, paste0("| ", paste(c(main$label[i], format_result(main[i, ])), collapse = " | "), " |"))
}
report <- c(report, "",
  "Weighted cell means (and the change in each group) are in cell_means_younger.csv. All specifications are in did_younger.csv.")
writeLines(enc2utf8(report), file.path(results, "younger_results.md"), useBytes = TRUE)
cat("Saved", nrow(table), "estimates to", results, "\n")


#Dateien erstellen
write.csv(cells, "cell_means_younger.csv", row.names = FALSE)
writeLines(
  c(
    "# Younger Results",
    "",
    capture.output(print(younger))
  ),
  "younger_results.md"
)


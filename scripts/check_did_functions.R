# Validation: the shared estimator in did_functions.R must reproduce the published
# older-adolescent estimates in results/main/did_older.csv (sibling sample, survey specs).
# Run from the project folder:  Rscript scripts/check_did_functions.R

script_arg <- grep("^--file=", commandArgs(FALSE), value = TRUE)
project <- if (length(script_arg) > 0) {
  dirname(dirname(normalizePath(sub("^--file=", "", script_arg[1]))))
} else getwd()
source(file.path(project, "scripts", "did_functions.R"))

data <- read.csv(file.path(project, "data", "processed", "analysis_people.csv.gz"),
                 na.strings = c("", "NA"), stringsAsFactors = FALSE)
reference <- read.csv(file.path(project, "results", "main", "did_older.csv"), stringsAsFactors = FALSE)

older <- subset(data, role == "older" & year %in% c(2006, 2009))
older$sibling_sample <- is_true(older$sibling_sample)
older <- subset(older, sibling_sample)
older$post <- as.integer(older$year == 2009)
older$treat <- as.integer(older$treat)
older$cluster <- paste(older$state, older$stratum, older$psu, sep = "_")
older$state <- factor(older$state)
older$head_race <- factor(older$head_race)
older$family_structure <- factor(older$family_structure)

controls <- c("female", "n_children", "parent_age", "parent_school", "head_race", "family_structure", "urban", "state")
checks <- list(survey_unadjusted = character(), survey_adjusted = controls)
outcome_names <- unique(reference$outcome)

worst <- 0
for (specification in names(checks)) {
  for (outcome in outcome_names) {
    new <- estimate_did(older, outcome, checks[[specification]], weighted = TRUE, cluster = TRUE,
                        sample = "sibling", specification = specification)
    old <- reference[reference$sample == "sibling" & reference$specification == specification &
                       reference$outcome == outcome, ]
    diff_est <- abs(new$estimate - old$estimate)
    diff_se <- abs(new$std_error - old$std_error)
    worst <- max(worst, diff_est, diff_se, na.rm = TRUE)
    if (new$n != old$n) cat("N differs:", specification, outcome, new$n, old$n, "\n")
  }
}
cat(sprintf("Largest absolute difference in estimates or standard errors: %.3e\n", worst))
if (worst < 1e-6) cat("PASS: the shared estimator reproduces did_older.csv.\n") else
  cat("CHECK: differences above 1e-6; send me this output.\n")

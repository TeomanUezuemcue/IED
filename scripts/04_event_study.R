# Parallel-trends diagnostics and placebo tests (PNAD 2004-2009).
# Needs the all-years file created by 01_prepare_pnad.py.
#
# Usage (from the project folder):
#   Rscript scripts/04_event_study.R data/processed/all_years/analysis_people.csv.gz results/event_study

args <- commandArgs(trailingOnly = TRUE)
script_arg <- grep("^--file=", commandArgs(FALSE), value = TRUE)
project <- if (length(script_arg) > 0) {
  dirname(dirname(normalizePath(sub("^--file=", "", script_arg[1]))))
} else getwd()
source(file.path(project, "scripts", "did_functions.R"))

input <- if (length(args) >= 1) args[1] else file.path(project, "data", "processed", "all_years", "analysis_people.csv.gz")
results <- if (length(args) >= 2) args[2] else file.path(project, "results", "event_study")
if (!file.exists(input)) stop("Input file not found: ", input)
dir.create(results, recursive = TRUE, showWarnings = FALSE)

data <- read.csv(input, na.strings = c("", "NA"), stringsAsFactors = FALSE)
data$sibling_sample <- is_true(data$sibling_sample)
data <- subset(data, sibling_sample & year %in% 2004:2009)
data$treat <- as.integer(data$treat)
data$cluster <- paste(data$state, data$stratum, data$psu, sep = "_")
data$state <- factor(data$state)
data$head_race <- factor(data$head_race)
data$family_structure <- factor(data$family_structure)
data$age_f <- factor(data$age)
print(table(data$role, data$year))

outcomes <- c(school = "School attendance", employed = "Employment", paid_work = "Positive labor earnings",
              work_hours = "Weekly hours, all jobs", school_and_work = "School and work",
              school_only = "School only", chores_hours = "Weekly domestic hours")
base_controls <- c("female", "n_children", "parent_age", "parent_school", "head_race",
                   "family_structure", "urban", "state")
roles <- list(younger = c(base_controls, "age_f"),   # age dummies: ages 10-14
              older = base_controls)                 # age is collinear with treatment for the older group

es_tables <- list(); pre_tables <- list(); placebo_rows <- list()
for (role_name in names(roles)) {
  frame <- subset(data, role == role_name)
  for (outcome in names(outcomes)) {
    for (specification in c("survey_unadjusted", "survey_adjusted")) {
      controls <- if (specification == "survey_adjusted") roles[[role_name]] else character()
      es <- estimate_event_study(frame, outcome, controls, weighted = TRUE, reference = 2006,
                                 first_post = 2008, sample = role_name, specification = specification,
                                 label = unname(outcomes[outcome]))
      es_tables[[length(es_tables) + 1L]] <- es$table
      pre_tables[[length(pre_tables) + 1L]] <- es$pretrend
    }
    # Placebo: pretend the reform happened in 2006 (2004-2005 vs 2006-2007), using pre-reform years only.
    placebo <- subset(frame, year %in% 2004:2007)
    placebo$post <- as.integer(placebo$year >= 2006)
    controls <- roles[[role_name]]
    placebo_rows[[length(placebo_rows) + 1L]] <- estimate_did(
      placebo, outcome, controls, weighted = TRUE, cluster = TRUE,
      sample = role_name, specification = "placebo_2006_survey_adjusted", label = unname(outcomes[outcome]))
  }
}
event_study <- do.call(rbind, es_tables)
pretrends <- do.call(rbind, pre_tables)
placebo <- do.call(rbind, placebo_rows)
write.csv(event_study, file.path(results, "event_study.csv"), row.names = FALSE, na = "")
write.csv(pretrends, file.path(results, "pretrend_tests.csv"), row.names = FALSE, na = "")
write.csv(placebo, file.path(results, "placebo_did.csv"), row.names = FALSE, na = "")

# Plots: one PNG per role and outcome (survey-weighted, adjusted).
share_outcomes <- c("school", "employed", "paid_work", "school_and_work", "school_only")
for (role_name in names(roles)) {
  for (oc in names(outcomes)) {
    keep <- event_study$sample == role_name & event_study$outcome == oc &
      event_study$specification == "survey_adjusted"
    d <- event_study[keep, ]
    scale <- if (oc %in% share_outcomes) 100 else 1
    png(file.path(results, paste0("event_", role_name, "_", oc, ".png")), width = 900, height = 600, res = 120)
    lo <- min(d$ci_low * scale, na.rm = TRUE); hi <- max(d$ci_high * scale, na.rm = TRUE)
    plot(d$year, d$estimate * scale, type = "b", pch = 16, ylim = range(c(lo, hi, 0)), xaxt = "n",
         xlab = "PNAD year (reference: 2006)", ylab = if (scale == 100) "Effect, percentage points" else "Effect",
         main = paste(unique(d$label), "-", role_name))
    axis(1, at = d$year)
    arrows(d$year, d$ci_low * scale, d$year, d$ci_high * scale, angle = 90, code = 3, length = 0.04)
    abline(h = 0, lty = 2); abline(v = 2007.5, lty = 3, col = "grey40")
    dev.off()
  }
}
cat("Saved event-study estimates, pre-trend tests, placebo DiD and plots to", results, "\n")

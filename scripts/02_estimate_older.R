# Evaluate the direct effects of the BVJ expansion on focal adolescents.
# Base R only. All reported DiD models use PNAD 2006 and 2009.

args <- commandArgs(trailingOnly = TRUE)
script_arg <- grep("^--file=", commandArgs(FALSE), value = TRUE)
project <- dirname(dirname(normalizePath(sub("^--file=", "", script_arg[1]))))
input <- if (length(args) >= 1) args[1] else file.path(project, "data", "processed", "analysis_people.csv.gz")
results <- if (length(args) >= 2) args[2] else file.path(project, "results", "main")
if (!file.exists(input)) stop("Run 01_prepare_pnad.py with the actual PNAD ZIP files first.")
dir.create(results, recursive = TRUE, showWarnings = FALSE)

data <- read.csv(input, na.strings = c("", "NA"), stringsAsFactors = FALSE)
is_true <- function(x) tolower(as.character(x)) == "true"
older <- subset(data, role == "older" & year %in% c(2006, 2009))
older$post <- as.integer(older$year == 2009)
older$treat <- as.integer(older$treat)
older$sibling_sample <- is_true(older$sibling_sample)
older$log_market_wage <- ifelse(older$market_wage > 0, log(older$market_wage), NA_real_)
older$cluster <- interaction(older$state, older$stratum, older$psu, drop = TRUE)
older$state <- factor(older$state)
older$head_race <- factor(older$head_race)
older$family_structure <- factor(older$family_structure)

outcomes <- c(
  school = "School attendance", employed = "Employment", paid_work = "Positive labor earnings",
  work_hours = "Weekly hours, all jobs", main_work_hours = "Weekly hours, main job",
  earnings_real = "Monthly earnings, all jobs (September 2009 BRL)",
  main_earnings_real = "Monthly earnings, main job (September 2009 BRL)",
  school_only = "School only", work_only = "Work only", school_and_work = "School and work",
  neither = "Neither school nor work", chores = "Domestic chores", chores_hours = "Weekly domestic hours"
)
binary_outcomes <- c("school", "employed", "paid_work", "school_only", "work_only", "school_and_work", "neither", "chores")
controls <- c("female", "n_children", "parent_age", "parent_school", "head_race", "family_structure", "urban", "state")
specifications <- list(
  paper_unadjusted = list(controls = character(), weighted = FALSE, cluster = FALSE),
  paper_adjusted = list(controls = c(setdiff(controls, "female"), "log_market_wage"), weighted = FALSE, cluster = FALSE),
  survey_unadjusted = list(controls = character(), weighted = TRUE, cluster = TRUE),
  survey_adjusted = list(controls = controls, weighted = TRUE, cluster = TRUE)
)

empty_result <- function(outcome, sample, specification, n, status, covariates) {
  data.frame(sample = sample, specification = specification, outcome = outcome,
             label = unname(outcomes[outcome]), estimate = NA_real_, std_error = NA_real_,
             ci_low = NA_real_, ci_high = NA_real_, p_value = NA_real_,
             n = n, clusters = NA_integer_, control_2006_mean = NA_real_,
             covariates = paste(covariates, collapse = ", "), status = status)
}

estimate_did <- function(frame, outcome, sample, specification, spec) {
  covariates <- spec$controls
  columns <- unique(c(outcome, "treat", "post", covariates,
                      if (spec$weighted) "person_weight", if (spec$cluster) "cluster"))
  fit_data <- frame[complete.cases(frame[, columns, drop = FALSE]), , drop = FALSE]
  if (spec$weighted) fit_data <- fit_data[fit_data$person_weight > 0, , drop = FALSE]
  n <- nrow(fit_data)
  cells <- table(factor(fit_data$treat, levels = 0:1), factor(fit_data$post, levels = 0:1))
  if (any(cells == 0) || n < 10) {
    return(empty_result(outcome, sample, specification, n, "Missing treatment-period cell", covariates))
  }
  covariates <- covariates[vapply(fit_data[, covariates, drop = FALSE], function(x) length(unique(x)) > 1, logical(1))]
  formula <- reformulate(c("treat * post", covariates), response = outcome)
  x <- model.matrix(formula, data = fit_data)
  y <- fit_data[[outcome]]
  w <- if (spec$weighted) fit_data$person_weight / mean(fit_data$person_weight) else rep(1, n)
  fit <- lm.wfit(x, y, w)
  identified <- !is.na(fit$coefficients)
  x <- x[, identified, drop = FALSE]
  k <- ncol(x)
  term <- match("treat:post", colnames(x))
  if (is.na(term) || n <= k) {
    return(empty_result(outcome, sample, specification, n, "DiD interaction not identified", covariates))
  }
  bread <- solve(crossprod(x * sqrt(w)))
  scores <- x * as.vector(w * fit$residuals)
  if (spec$cluster) {
    grouped_scores <- rowsum(scores, droplevels(fit_data$cluster), reorder = FALSE)
    clusters <- nrow(grouped_scores)
    if (clusters < 2) return(empty_result(outcome, sample, specification, n, "Fewer than two PSUs", covariates))
    meat <- crossprod(grouped_scores) * clusters / (clusters - 1) * (n - 1) / (n - k)
    df <- clusters - 1L
  } else {
    clusters <- NA_integer_
    meat <- crossprod(scores) * n / (n - k)
    df <- n - k
  }
  vcov <- bread %*% meat %*% bread
  estimate <- unname(fit$coefficients["treat:post"])
  se <- sqrt(max(0, vcov[term, term]))
  critical <- qt(0.975, df)
  p_value <- if (se > 0) 2 * pt(-abs(estimate / se), df) else NA_real_
  baseline <- fit_data$treat == 0 & fit_data$post == 0
  baseline_mean <- weighted.mean(y[baseline], w[baseline])
  # A saturated unadjusted DiD must equal the four-cell contrast.
  if (length(covariates) == 0L) {
    cell_mean <- function(treat, post) weighted.mean(y[fit_data$treat == treat & fit_data$post == post], w[fit_data$treat == treat & fit_data$post == post])
    contrast <- (cell_mean(1, 1) - cell_mean(1, 0)) - (cell_mean(0, 1) - cell_mean(0, 0))
    if (!isTRUE(all.equal(estimate, contrast, tolerance = 1e-7))) stop("Unadjusted DiD failed four-cell verification.")
  }
  data.frame(sample = sample, specification = specification, outcome = outcome,
             label = unname(outcomes[outcome]), estimate = estimate, std_error = se,
             ci_low = estimate - critical * se, ci_high = estimate + critical * se,
             p_value = p_value, n = n, clusters = clusters, control_2006_mean = baseline_mean,
             covariates = paste(covariates, collapse = ", "), status = "OK")
}

samples <- list(
  benchmark = older,
  benchmark_no_17 = subset(older, household_n_17 == 0),
  sibling = subset(older, sibling_sample)
)
rows <- list()
for (sample in names(samples)) {
  for (specification in names(specifications)) {
    for (outcome in names(outcomes)) {
      rows[[length(rows) + 1L]] <- estimate_did(samples[[sample]], outcome, sample, specification, specifications[[specification]])
    }
  }
}
table <- do.call(rbind, rows)
table$unit <- ifelse(table$outcome %in% binary_outcomes, "probability", ifelse(grepl("earnings", table$outcome), "2009 BRL per month", "hours per week"))
write.csv(table, file.path(results, "did_older.csv"), row.names = FALSE, na = "")

format_result <- function(row) {
  if (row$status != "OK") return(c("NA", "NA", "NA", "NA", as.character(row$n)))
  scale <- if (row$outcome %in% binary_outcomes) 100 else 1
  c(sprintf("%.2f", row$estimate * scale), sprintf("%.2f", row$std_error * scale),
    sprintf("[%.2f, %.2f]", row$ci_low * scale, row$ci_high * scale),
    ifelse(is.na(row$p_value), "NA", sprintf("%.3f", row$p_value)), as.character(row$n))
}

strict_children <- subset(data, is_true(sibling_sample) & year %in% c(2006, 2009))
report <- c(
  "# Direct effects of the Bolsa Fam\u00edlia expansion on older adolescents",
  "",
  "PNAD 2006 and 2009 | Difference-in-differences | Intention to treat",
  "",
  "## Main sample and descriptive statistics",
  "",
  "| Year | Focal adolescent | Older siblings / families | Younger siblings (10-14) |",
  "| --- | --- | ---: | ---: |"
)
for (year in c(2006, 2009)) {
  for (treatment in 0:1) {
    group <- strict_children[strict_children$year == year & strict_children$treat == treatment, ]
    report <- c(report, sprintf("| %d | %d years old (%s) | %d | %d |", year, 15 + treatment,
                               ifelse(treatment == 1, "treatment", "control"),
                               sum(group$role == "older"), sum(group$role == "younger")))
  }
}
cutoff_file <- file.path(results, "annual_poverty_cutoffs.csv")
if (file.exists(cutoff_file)) {
  cutoffs <- read.csv(cutoff_file)
  report <- c(report, "", "| Year | Family income per capita cutoff (nominal BRL) | Weighted population below or at cutoff | Weighted families below or at cutoff |",
              "| --- | ---: | ---: | ---: |")
  for (i in seq_len(nrow(cutoffs))) {
    report <- c(report, sprintf("| %d | %.2f | %.2f%% | %.2f%% |", cutoffs$year[i], cutoffs$family_p20_nominal_brl[i],
                                 100 * cutoffs$weighted_population_share[i], 100 * cutoffs$weighted_family_share[i]))
  }
  report <- c(report, "", "The weighted quintile includes everyone at the threshold. Rounded or common income values can create ties, making the included population share slightly greater than 20%. The `annual_poverty_cutoffs.csv` file records whether the population-weighted or family-weighted definition was used.")
}
report <- c(report, "", "Survey-weighted descriptive means in the sibling sample. School and employment are shown as percentages. Descriptive means for younger siblings support the subsequent spillover work.", "",
            "| Role | Year | Group | School (%) | Employment (%) | Work hours/week | Earnings (2009 BRL/month) | Domestic hours/week |",
            "| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |")
mean_observed <- function(frame, variable) {
  valid <- !is.na(frame[[variable]]) & !is.na(frame$person_weight) & frame$person_weight > 0
  weighted.mean(frame[[variable]][valid], frame$person_weight[valid])
}
for (role in c("older", "younger")) {
  for (year in c(2006, 2009)) {
    for (treatment in 0:1) {
      group <- strict_children[strict_children$year == year & strict_children$treat == treatment & strict_children$role == role, ]
      report <- c(report, sprintf("| %s | %d | %s | %.1f | %.1f | %.2f | %.2f | %.2f |",
                                 role, year, ifelse(treatment == 1, "Treatment", "Control"),
                                 100 * mean_observed(group, "school"), 100 * mean_observed(group, "employed"),
                                 mean_observed(group, "work_hours"), mean_observed(group, "earnings_real"), mean_observed(group, "chores_hours")))
    }
  }
}
report <- c(report, "",
  "## Main sample: focal adolescents with younger siblings",
  "",
  "Survey-weighted estimates, demographic and family controls, state fixed effects, standard errors clustered at the PNAD primary sampling unit. Binary outcomes are shown in percentage points, earnings in September 2009 reais, and hours per week.",
  "",
  "| Outcome | DiD effect | SE | 95% CI | p-value | N |",
  "| --- | ---: | ---: | ---: | ---: | ---: |"
)
main <- subset(table, sample == "sibling" & specification == "survey_adjusted")
for (i in seq_len(nrow(main))) {
  report <- c(report, paste0("| ", paste(c(main$label[i], format_result(main[i, ])), collapse = " | "), " |"))
}
report <- c(report, "", "## Benchmark against Chitolina et al. (2016), Table 5", "",
            "The broad benchmark follows the article's stated comparison of poor households containing a child aged 15 or 16, excluding dwellings where both ages are present. The additional age-clean benchmark excludes dwellings with a 17-year-old, since that age was also covered by the BVJ expansion. The published estimates are reference values from the paper. Sample construction, reweighted files and control definitions may produce different estimates.", "",
            "| Sample | School attendance specification | This analysis (pp) | p-value | Published (pp) | N here | Published N |",
            "| --- | --- | ---: | ---: | ---: | ---: | ---: |")
reference <- c(paper_unadjusted = 4.9, paper_adjusted = 4.7)
for (sample in c("benchmark", "benchmark_no_17")) {
  for (specification in names(reference)) {
    row <- table[table$sample == sample & table$outcome == "school" & table$specification == specification, ]
    report <- c(report, sprintf("| %s | %s | %.2f | %.3f | %.1f | %d | 4781 |", sample, specification, 100 * row$estimate, row$p_value, reference[[specification]], row$n))
  }
}
report <- c(report, "", "## Interpretation", "",
            "The interaction between treatment status and the post-expansion indicator is the effect of exposure to the age-eligibility extension. Actual benefit receipt is not directly observed in the basic PNAD files. Hours and earnings include zero for nonworkers. The child labor spillover mechanism requires evidence on the older adolescent's labor contribution and subsequent evidence on younger children. Changes in family income may influence the low-income sample selection.",
            "", "Full specifications, sample sizes, standard errors and confidence intervals are in did_older.csv.")
writeLines(enc2utf8(report), file.path(results, "older_sibling_results.md"), useBytes = TRUE)
cat("Saved", nrow(table), "DiD estimates. Main sample: ", nrow(samples$sibling), "older adolescents.\n")

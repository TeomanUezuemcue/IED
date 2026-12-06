# (A) Pooled DiD that does not hinge on a single baseline year: PNAD 2004-2007 (pre) versus 2008-2009 (post),
#     with year fixed effects.
# (B) Heterogeneity of the younger-sibling effect by sex, urban/rural residence and age group (10-12 vs 13-14),
#     under two designs: the benchmark 2006 vs 2009, and the pooled design.
#
# Usage (from the project folder):
#   Rscript scripts/05_pooled_and_heterogeneity.R data/processed/all_years/analysis_people.csv.gz results/pooled

args <- commandArgs(trailingOnly = TRUE)
script_arg <- grep("^--file=", commandArgs(FALSE), value = TRUE)
project <- if (length(script_arg) > 0) {
  dirname(dirname(normalizePath(sub("^--file=", "", script_arg[1]))))
} else getwd()
source(file.path(project, "scripts", "did_functions.R"))

input <- if (length(args) >= 1) args[1] else file.path(project, "data", "processed", "all_years", "analysis_people.csv.gz")
results <- if (length(args) >= 2) args[2] else file.path(project, "results", "pooled")
if (!file.exists(input)) stop("Input file not found: ", input)
dir.create(results, recursive = TRUE, showWarnings = FALSE)

data <- read.csv(input, na.strings = c("", "NA"), stringsAsFactors = FALSE)
data$sibling_sample <- is_true(data$sibling_sample)
data <- subset(data, sibling_sample & year %in% 2004:2009)
data$treat <- as.integer(data$treat)
data$cluster <- paste(data$state, data$stratum, data$psu, sep = "_")
data$year_f <- factor(data$year)
data$female_g <- data$female
data$urban_g <- data$urban
data$age_group <- as.integer(data$age >= 13)          # meaningful for the younger siblings only
data$state <- factor(data$state)
data$head_race <- factor(data$head_race)
data$family_structure <- factor(data$family_structure)
data$age_f <- factor(data$age)

outcomes <- c(school = "School attendance", employed = "Employment", work_hours = "Weekly hours, all jobs",
              chores_hours = "Weekly domestic hours", school_and_work = "School and work",
              school_only = "School only", paid_work = "Positive labor earnings")
primary <- c("school", "employed", "work_hours", "chores_hours")
base_controls <- c("female", "n_children", "parent_age", "parent_school", "head_race",
                   "family_structure", "urban", "state")
role_controls <- list(younger = c(base_controls, "age_f"), older = base_controls)

# ---- (A) Pooled DiD ----
pooled_rows <- list()
for (role_name in names(role_controls)) {
  frame <- subset(data, role == role_name)
  frame$post <- as.integer(frame$year >= 2008)
  for (specification in c("pooled_unadjusted", "pooled_adjusted")) {
    controls <- if (specification == "pooled_adjusted") role_controls[[role_name]] else character()
    for (oc in names(outcomes)) {
      pooled_rows[[length(pooled_rows) + 1L]] <- estimate_did(
        frame, oc, controls, weighted = TRUE, cluster = TRUE, sample = role_name,
        specification = specification, label = unname(outcomes[oc]), extra_terms = "year_f")
    }
  }
}
pooled <- do.call(rbind, pooled_rows)
pooled$primary <- pooled$outcome %in% primary
pooled$p_holm <- NA_real_
for (role_name in names(role_controls)) for (specification in unique(pooled$specification)) {
  idx <- which(pooled$sample == role_name & pooled$specification == specification &
                 pooled$primary & pooled$status == "OK")
  pooled$p_holm[idx] <- p.adjust(pooled$p_value[idx], method = "holm")
}
write.csv(pooled, file.path(results, "pooled_did.csv"), row.names = FALSE, na = "")

# ---- (B) Heterogeneity (younger siblings, survey-weighted, adjusted) ----
groups <- list(
  sex   = list(var = "female_g", drop = "female", levels = c("Boys", "Girls")),
  urban = list(var = "urban_g", drop = "urban", levels = c("Rural", "Urban")),
  age   = list(var = "age_group", drop = NULL, levels = c("Age 10-12", "Age 13-14"))
)
designs <- list(
  benchmark_2006_2009 = list(years = c(2006, 2009), post_from = 2009, fe = character()),
  pooled_2004_2009    = list(years = 2004:2009, post_from = 2008, fe = "year_f")
)
het_rows <- list()
younger <- subset(data, role == "younger")
for (design_name in names(designs)) {
  design <- designs[[design_name]]
  frame <- subset(younger, year %in% design$years)
  frame$post <- as.integer(frame$year >= design$post_from)
  for (group_name in names(groups)) {
    group <- groups[[group_name]]
    frame$g <- frame[[group$var]]
    controls <- setdiff(role_controls$younger, group$drop)
    for (oc in names(outcomes)) {
      label <- unname(outcomes[oc])
      # Difference between the two groups: coefficient on treat x post x group.
      row <- estimate_did(frame, oc, controls, weighted = TRUE, cluster = TRUE, sample = "younger",
                          specification = "difference", label = label, term = "treat:post:g",
                          extra_terms = c(design$fe, "g", "treat:g", "post:g", "treat:post:g"))
      row$level <- paste(group$levels[2], "minus", group$levels[1])
      het_rows[[length(het_rows) + 1L]] <- cbind(design = design_name, group = group_name, row)
      # Effect within each subgroup.
      for (level in 0:1) {
        sub <- frame[!is.na(frame$g) & frame$g == level, ]
        row <- estimate_did(sub, oc, controls, weighted = TRUE, cluster = TRUE, sample = "younger",
                            specification = "subgroup", label = label, extra_terms = design$fe)
        row$level <- group$levels[level + 1L]
        het_rows[[length(het_rows) + 1L]] <- cbind(design = design_name, group = group_name, row)
      }
    }
  }
}
heterogeneity <- do.call(rbind, het_rows)
write.csv(heterogeneity, file.path(results, "heterogeneity_younger.csv"), row.names = FALSE, na = "")
cat("Saved pooled DiD and heterogeneity estimates to", results, "\n")

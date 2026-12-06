# Shared difference-in-differences helpers for the spillover extension (scripts 03-05).
# Base R only. The estimator mirrors estimate_did() in 02_estimate_older.R
# (weighted least squares, cluster-robust variance, t critical values with G - 1 df),
# but is generalized so that it can be reused for other samples and for other terms.

is_true <- function(x) tolower(as.character(x)) == "true"

# Detect the project folder: when run with Rscript it is the parent of scripts/,
# when sourced interactively (RStudio) the working directory must be the project root.
find_project <- function() {
  script_arg <- grep("^--file=", commandArgs(FALSE), value = TRUE)
  if (length(script_arg) > 0) {
    return(dirname(dirname(normalizePath(sub("^--file=", "", script_arg[1])))))
  }
  getwd()
}

empty_result <- function(outcome, label, sample, specification, n, status, covariates) {
  data.frame(sample = sample, specification = specification, outcome = outcome, label = label,
             estimate = NA_real_, std_error = NA_real_, ci_low = NA_real_, ci_high = NA_real_,
             p_value = NA_real_, n = n, clusters = NA_integer_, control_2006_mean = NA_real_,
             covariates = paste(covariates, collapse = ", "), status = status,
             stringsAsFactors = FALSE)
}

# frame:    data with columns treat (0/1), post (0/1), the outcome, controls, and,
#           if weighted, person_weight, and, if cluster, a `cluster` column.
# controls: character vector of control variable names (factors allowed).
# term:     coefficient to report; "treat:post" is the DiD effect.
estimate_did <- function(frame, outcome, controls, weighted, cluster,
                         sample = "", specification = "", label = outcome,
                         term = "treat:post", extra_terms = character()) {
  covariates <- controls
  extra_vars <- if (length(extra_terms) > 0) all.vars(reformulate(extra_terms)) else character()
  columns <- unique(c(outcome, "treat", "post", covariates, extra_vars,
                      if (weighted) "person_weight", if (cluster) "cluster"))
  fit_data <- frame[complete.cases(frame[, columns, drop = FALSE]), , drop = FALSE]
  if (weighted) fit_data <- fit_data[fit_data$person_weight > 0, , drop = FALSE]
  fit_data <- droplevels(fit_data)
  n <- nrow(fit_data)
  cells <- table(factor(fit_data$treat, levels = 0:1), factor(fit_data$post, levels = 0:1))
  if (any(cells == 0) || n < 10) {
    return(empty_result(outcome, label, sample, specification, n, "Missing treatment-period cell", covariates))
  }
  if (length(covariates) > 0) {
    covariates <- covariates[vapply(fit_data[, covariates, drop = FALSE],
                                    function(x) length(unique(x)) > 1, logical(1))]
  }
  formula <- reformulate(c("treat * post", extra_terms, covariates), response = outcome)
  x <- model.matrix(formula, data = fit_data)
  y <- fit_data[[outcome]]
  w <- if (weighted) fit_data$person_weight / mean(fit_data$person_weight) else rep(1, n)
  fit <- lm.wfit(x, y, w)
  identified <- !is.na(fit$coefficients)
  x <- x[, identified, drop = FALSE]
  k <- ncol(x)
  pos <- match(term, colnames(x))
  if (is.na(pos) || n <= k) {
    return(empty_result(outcome, label, sample, specification, n, "Term not identified", covariates))
  }
  bread <- solve(crossprod(x * sqrt(w)))
  scores <- x * as.vector(w * fit$residuals)
  if (cluster) {
    grouped_scores <- rowsum(scores, fit_data$cluster, reorder = FALSE)
    clusters <- nrow(grouped_scores)
    if (clusters < 2) return(empty_result(outcome, label, sample, specification, n, "Fewer than two clusters", covariates))
    meat <- crossprod(grouped_scores) * clusters / (clusters - 1) * (n - 1) / (n - k)
    df <- clusters - 1L
  } else {
    clusters <- NA_integer_
    meat <- crossprod(scores) * n / (n - k)
    df <- n - k
  }
  vcov <- bread %*% meat %*% bread
  estimate <- unname(fit$coefficients[term])
  se <- sqrt(max(0, vcov[pos, pos]))
  critical <- qt(0.975, df)
  p_value <- if (se > 0) 2 * pt(-abs(estimate / se), df) else NA_real_
  baseline <- fit_data$treat == 0 & fit_data$post == 0
  baseline_mean <- weighted.mean(y[baseline], w[baseline])
  # A saturated model without controls must equal the four-cell contrast.
  if (length(covariates) == 0L && length(extra_terms) == 0L && term == "treat:post") {
    cell_mean <- function(t, p) {
      s <- fit_data$treat == t & fit_data$post == p
      weighted.mean(y[s], w[s])
    }
    contrast <- (cell_mean(1, 1) - cell_mean(1, 0)) - (cell_mean(0, 1) - cell_mean(0, 0))
    if (!isTRUE(all.equal(estimate, contrast, tolerance = 1e-7))) {
      stop("Unadjusted DiD failed four-cell verification.")
    }
  }
  data.frame(sample = sample, specification = specification, outcome = outcome, label = label,
             estimate = estimate, std_error = se,
             ci_low = estimate - critical * se, ci_high = estimate + critical * se,
             p_value = p_value, n = n, clusters = clusters, control_2006_mean = baseline_mean,
             covariates = paste(covariates, collapse = ", "), status = "OK",
             stringsAsFactors = FALSE)
}

# Event study: treat x year interactions relative to a reference year, with a joint Wald (F) test
# that all pre-reform interactions are zero (parallel-trends test).
# Returns list(table = per-year estimates, pretrend = joint test).
estimate_event_study <- function(frame, outcome, controls, weighted, reference = 2006,
                                 first_post = 2008, sample = "", specification = "", label = outcome) {
  columns <- unique(c(outcome, "treat", "year", controls, if (weighted) "person_weight", "cluster"))
  fit_data <- frame[complete.cases(frame[, columns, drop = FALSE]), , drop = FALSE]
  if (weighted) fit_data <- fit_data[fit_data$person_weight > 0, , drop = FALSE]
  fit_data$year_f <- relevel(factor(fit_data$year), ref = as.character(reference))
  fit_data <- droplevels(fit_data)
  n <- nrow(fit_data)
  covariates <- controls
  if (length(covariates) > 0) {
    covariates <- covariates[vapply(fit_data[, covariates, drop = FALSE],
                                    function(x) length(unique(x)) > 1, logical(1))]
  }
  x <- model.matrix(reformulate(c("treat * year_f", covariates), response = outcome), data = fit_data)
  y <- fit_data[[outcome]]
  w <- if (weighted) fit_data$person_weight / mean(fit_data$person_weight) else rep(1, n)
  fit <- lm.wfit(x, y, w)
  x <- x[, !is.na(fit$coefficients), drop = FALSE]
  k <- ncol(x)
  bread <- solve(crossprod(x * sqrt(w)))
  scores <- x * as.vector(w * fit$residuals)
  grouped <- rowsum(scores, fit_data$cluster, reorder = FALSE)
  clusters <- nrow(grouped)
  meat <- crossprod(grouped) * clusters / (clusters - 1) * (n - 1) / (n - k)
  vcov <- bread %*% meat %*% bread
  terms <- grep("^treat:year_f", colnames(x), value = TRUE)
  years <- as.integer(sub("^treat:year_f", "", terms))
  est <- unname(fit$coefficients[terms])
  se <- sqrt(diag(vcov)[match(terms, colnames(x))])
  critical <- qt(0.975, clusters - 1)
  table <- data.frame(sample = sample, specification = specification, outcome = outcome, label = label,
                      year = c(reference, years), estimate = c(0, est), std_error = c(NA, se),
                      ci_low = c(NA, est - critical * se), ci_high = c(NA, est + critical * se),
                      n = n, clusters = clusters, stringsAsFactors = FALSE)
  table <- table[order(table$year), ]
  pre <- terms[years < first_post]
  pretrend <- data.frame(sample = sample, specification = specification, outcome = outcome, label = label,
                         pre_terms = length(pre), f_stat = NA_real_, p_value = NA_real_, stringsAsFactors = FALSE)
  if (length(pre) > 0) {
    pos <- match(pre, colnames(x))
    b <- fit$coefficients[pre]
    f_stat <- as.numeric(t(b) %*% solve(vcov[pos, pos, drop = FALSE]) %*% b) / length(pre)
    pretrend$f_stat <- f_stat
    pretrend$p_value <- pf(f_stat, length(pre), clusters - 1, lower.tail = FALSE)
  }
  list(table = table, pretrend = pretrend)
}

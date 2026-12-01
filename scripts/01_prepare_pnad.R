# Preparation of PNAD microdata for the intra-household Bolsa Familia study.
# By default, results are stored separately from the Python version.

# RESEARCH DESIGN
# This script prepares the data for a difference-in-differences analysis of the
# 2008 Bolsa Familia expansion to adolescents aged 16 and 17. We compare poor
# families containing a 16-year-old with those containing a 15-year-old before
# (2006) and after (2009) the expansion. The main sample also includes younger
# siblings aged 10-14, allowing us to study changes in time allocation within
# the family. Each PNAD wave is a separate cross-section.

# PROJECT SETTINGS
# Identify the project folder, the location of the original ZIP archives and
# the paths where the cleaned datasets and results will be exported. The
# poverty_weighting setting selects our main poverty definition or the alternative.
args <- commandArgs(trailingOnly = TRUE)
script_arg <- grep("^--file=", commandArgs(FALSE), value = TRUE)
project <- if (length(script_arg)) {
  dirname(dirname(normalizePath(sub("^--file=", "", script_arg[1]))))
} else if (dir.exists("data/raw")) {
  getwd()
} else if (dir.exists("../data/raw")) {
  normalizePath("..")
} else stop("Open the Bolsa Familia project directory before sourcing this script.")
raw_dir <- if (length(args) >= 1) args[1] else file.path(project, "data", "raw")
processed_dir <- if (length(args) >= 2) args[2] else file.path(project, "data", "processed", "r_version")
results_dir <- if (length(args) >= 3) args[3] else file.path(project, "results", "validation", "r_version")
poverty_weighting <- if (length(args) >= 4) args[4] else "person"
stopifnot(poverty_weighting %in% c("person", "family"))

# PRICE INDEX AND VARIABLE DEFINITIONS
# September IPCA values allow us to express monetary outcomes from all survey
# years in September 2009 reais. This makes earnings comparable over time.
ipca <- c(`2004` = 2351.82, `2005` = 2493.79, `2006` = 2585.99,
          `2007` = 2693.21, `2008` = 2861.55, `2009` = 2985.83)

# PNAD identifies variables with codes such as V8005 (age) and V0602 (school
# attendance). Define the selected codes and assign descriptive English names
# so that subsequent cleaning and econometric analysis are easier to follow.
person_codes <- c(
  V0101 = "year", V0102 = "control", V0103 = "serial",
  V0301 = "person_number", V0302 = "sex", V8005 = "age",
  V0401 = "household_relation", V0402 = "family_relation", V0403 = "family_number",
  V0404 = "race", V0602 = "school_raw", V4803 = "school_years_raw",
  V4704 = "activity_raw", V4805 = "occupation_raw", V4706 = "work_position",
  V9005 = "jobs_raw", V9058 = "main_hours_raw", V9101 = "second_hours_raw",
  V9105 = "other_hours_raw", V4718 = "main_earnings_raw", V4719 = "earnings_raw",
  V4720 = "personal_income_raw", V4722 = "family_income_raw", V4724 = "family_size",
  V4728 = "census_situation", V4729 = "person_weight", V4732 = "family_weight",
  V9121 = "chores_raw", V9921 = "chores_hours_raw"
)

# Dwelling records supply sampling strata and primary sampling units (PSUs),
# which are needed for the survey-based inference in the regression script.
dwelling_codes <- c(V0101 = "year", V0102 = "control", V0103 = "serial",
                    V4617 = "stratum", V4618 = "psu")

# A dwelling is identified by its survey year, control number and serial
# number. Adding the family number identifies a family within that dwelling.
# Including the year keeps records from different PNAD cross-sections distinct.
household_keys <- c("year", "control", "serial")
family_keys <- c(household_keys, "family_number")

# List the outcomes used to measure schooling, economic work, earnings,
# domestic work and the joint allocation of time between school and work.
outcomes <- c("school", "employed", "paid_work", "work_hours", "main_work_hours",
              "earnings_real", "main_earnings_real", "chores", "chores_hours",
              "school_only", "work_only", "school_and_work", "neither")

# 1. IMPORT THE OFFICIAL FIXED-WIDTH PNAD RECORDS

# Summary: the original PNAD records are fixed-width text rather than ordinary
# CSV files. Each variable occupies a particular range of characters in a row.
# We read the year-specific IBGE input layout, extract only the relevant columns
# from each ZIP archive and return structured person and dwelling datasets.

# Read the column positions from the SAS input file shipped by IBGE. Using its
# official definitions avoids assuming that field positions are constant over time.
read_layout <- function(archive, entry, size) {
  # Read the SAS layout as raw bytes. Its variable names, column positions and
  # syntax are ASCII; accented descriptions occur in comments. Replacing
  # non-ASCII bytes before text parsing avoids invalid UTF-8 on Windows.
  con <- unz(archive, entry, open = "rb")
  layout_bytes <- readBin(con, what = "raw", n = size)
  close(con)
  stopifnot(length(layout_bytes) == size)
  byte_values <- as.integer(layout_bytes)
  layout_bytes[byte_values == 0L | byte_values > 127L] <- as.raw(32L)
  source <- rawToChar(layout_bytes)
  source <- gsub("(?s)/\\*.*?\\*/", " ", source, perl = TRUE)
  source <- gsub("(?m)^\\s*\\*[^;]*;", " ", source, perl = TRUE)

  # Extract the variable name, first character position and field width from
  # SAS definitions such as @00027 V8005 3. (age occupies three characters).
  pattern <- "@\\s*(\\d+)\\s+(V\\d+|UF|UPA)\\s+\\$?\\s*(?:CHAR|BEST|Z)?(\\d+)\\.(?:\\d+)?"
  tokens <- regmatches(source, gregexpr(pattern, source, perl = TRUE, ignore.case = TRUE))[[1]]
  matches <- regmatches(tokens, regexec(pattern, tokens, perl = TRUE, ignore.case = TRUE))
  layout <- data.frame(code = character(), start = integer(), width = integer())
  if (length(matches)) {
    layout <- data.frame(code = vapply(matches, `[`, character(1), 3),
                         start = as.integer(vapply(matches, `[`, character(1), 2)),
                         width = as.integer(vapply(matches, `[`, character(1), 4)))
  }

  # Some years give explicit column ranges, e.g. V8005 27-29. Convert these
  # ranges into the same start-and-width representation.
  pattern <- "\\b(V\\d+|UF|UPA)\\s+\\$?\\s*(\\d+)\\s*-\\s*(\\d+)"
  tokens <- regmatches(source, gregexpr(pattern, source, perl = TRUE, ignore.case = TRUE))[[1]]
  matches <- regmatches(tokens, regexec(pattern, tokens, perl = TRUE, ignore.case = TRUE))
  if (length(matches)) {
    start <- as.integer(vapply(matches, `[`, character(1), 3))
    end <- as.integer(vapply(matches, `[`, character(1), 4))
    layout <- rbind(layout, data.frame(code = vapply(matches, `[`, character(1), 2),
                                       start = start, width = end - start + 1L))
  }
  layout$code <- toupper(layout$code)
  layout[!duplicated(layout$code, fromLast = TRUE), ]
}

read_pnad <- function(archive, year, record, codes) {
  # Locate the person or dwelling data record and its official input layout.
  # Status/imputation files are excluded from the raw data import.
  entries <- unzip(archive, list = TRUE)
  # Older IBGE archives contain accented filenames with legacy encodings.
  # Match the ASCII data and input filenames byte by byte, independently of
  # the Windows locale, so unrelated dictionary filenames cannot stop import.
  filename <- sub("^.*[/\\\\]", "", entries$Name, useBytes = TRUE)
  matches <- function(pattern) grepl(pattern, filename, ignore.case = TRUE, useBytes = TRUE)
  prefix <- if (record == "person") "pes" else "dom"
  is_record <- matches(paste0("^", prefix, ".*", year, "\\.(txt|dat)$")) &
    !matches("status")
  if (!any(is_record)) stop("Data record not found for ", year, " ", record)
  data_entry <- entries$Name[which(is_record)[which.max(entries$Length[is_record])]]
  layout_indices <- which(matches("input") & matches(prefix) &
                           !matches("status") & matches("\\.(txt|sas|do)$"))
  layouts <- lapply(layout_indices, function(i) {
    read_layout(archive, entries$Name[i], entries$Length[i])
  })
  layout <- if (length(layouts)) {
    layouts[[which.max(vapply(layouts, function(x) sum(names(codes) %in% x$code), integer(1)))]]
  } else data.frame(code = character(), start = integer(), width = integer())

  # An optional year-specific layout CSV can supplement the archived dictionary.
  # Its columns specify the variable code, first character and field width.
  override <- file.path(raw_dir, paste0("layout_", record, "_", year, ".csv"))
  if (file.exists(override)) {
    additional <- read.csv(override, stringsAsFactors = FALSE)
    stopifnot(all(c("code", "start", "width") %in% names(additional)))
    additional$code <- toupper(additional$code)
    layout <- rbind(layout[!layout$code %in% additional$code, ], additional[c("code", "start", "width")])
  }

  # Harmonize the names of educational attainment and occupation status:
  # V4703/V4705 in 2006 correspond to V4803/V4805 in 2009.
  aliases <- c(V4803 = "V4703", V4805 = "V4705")
  for (code in names(aliases)) {
    if (!code %in% layout$code && aliases[[code]] %in% layout$code) {
      row <- layout[layout$code == aliases[[code]], ]
      row$code <- code
      layout <- rbind(layout, row)
    }
  }
  missing <- setdiff(names(codes), layout$code)
  if (length(missing)) stop(year, " ", record, ": missing layout fields ", paste(missing, collapse = ", "))

  # Select the fields in the layout, using the same order as their English names.
  # Stop if any required field is absent or its position is invalid.
  layout <- layout[match(names(codes), layout$code), ]
  stopifnot(all(layout$start >= 1), all(layout$width >= 1))

  # Read 50,000 records at a time and extract the characters belonging to each
  # selected variable. Convert the text fields into numeric values, then combine
  # all chunks. This reduces memory use when importing the large PNAD files.
  # Fixed-width positions are byte positions, so read the numerical records
  # without locale-dependent character encoding conversion.
  con <- unz(archive, data_entry, open = "rb")
  on.exit(close(con))
  chunks <- list()
  repeat {
    lines <- readLines(con, n = 50000, warn = FALSE)
    if (!length(lines)) break
    Encoding(lines) <- "bytes"
    columns <- lapply(seq_len(nrow(layout)), function(i) {
      suppressWarnings(as.numeric(substr(lines, layout$start[i], layout$start[i] + layout$width[i] - 1L)))
    })
    names(columns) <- unname(codes)
    chunk <- as.data.frame(columns, stringsAsFactors = FALSE)
    chunks[[length(chunks) + 1L]] <- chunk[!is.na(chunk$year), ]
  }

  # Confirm that the records belong to the expected survey year and have valid
  # dwelling identifiers before using them in the sample construction.
  result <- do.call(rbind, chunks)
  stopifnot(nrow(result) > 0, all(result$year == year), !anyNA(result[household_keys]))
  cat(year, record, ":", format(nrow(result), big.mark = ","), "records\n")
  result
}

# 2. CLEAN AND HARMONIZE INDIVIDUAL VARIABLES

# Summary: transform the original survey codes into economically meaningful
# variables. Use consistent definitions across years and distinguish respondents
# with zero work or earnings from genuinely missing survey responses.

# These small functions create binary indicators, retain valid values and build
# unique keys for matching person, family and dwelling records.
binary <- function(x, yes, no) ifelse(x %in% yes, 1, ifelse(x %in% no, 0, NA_real_))
valid_range <- function(x, low, high) ifelse(!is.na(x) & x >= low & x <= high, x, NA_real_)
valid_income <- function(x) ifelse(!is.na(x) & x >= 0 & x < 999999999999, x, NA_real_)
key <- function(df, columns) do.call(paste, c(df[columns], sep = "|"))

clean_people <- function(p, year) {
  # Check that each person is uniquely identified within their dwelling and that
  # basic demographic codes are consistent with the PNAD documentation.
  stopifnot(!anyNA(p$person_number), !anyDuplicated(p[c(household_keys, "person_number")]),
            all(p$age >= 0 & p$age <= 120), all(p$sex %in% c(2, 4)))

  # Construct demographic controls and the first two main outcome variables.
  # School = 1 if attending school; employed = 1 if occupied in the reference
  # week. Employment includes remunerated and unpaid economic activities.
  deflator <- ipca[["2009"]] / ipca[[as.character(year)]]
  p$state <- p$control %/% 1000000
  p$female <- binary(p$sex, 4, 2)
  p$urban <- binary(p$census_situation, 1:3, 4:8)
  p$school <- binary(p$school_raw, 2, 4)
  p$school_years <- valid_range(p$school_years_raw, 1, 16) - 1
  p$employed <- ifelse(p$occupation_raw %in% 1, 1,
                       ifelse(p$occupation_raw %in% 2 | p$activity_raw %in% 2, 0, NA_real_))

  # Measure the total weekly time allocated to economic work by summing hours
  # across jobs. Set hours to zero for nonworkers so that the outcome reflects
  # both the probability of working and the hours supplied by workers.
  main <- valid_range(p$main_hours_raw, 1, 98)
  second <- valid_range(p$second_hours_raw, 1, 98)
  other <- valid_range(p$other_hours_raw, 1, 98)
  p$work_hours <- ifelse(p$jobs_raw %in% 1, main,
                         ifelse(p$jobs_raw %in% 3, main + second,
                                ifelse(p$jobs_raw %in% 5, main + second + other, NA_real_)))
  p$main_work_hours <- main
  p$work_hours[p$employed %in% 0] <- 0
  p$main_work_hours[p$employed %in% 0] <- 0

  # Construct monthly earnings from the main job and all jobs. Unpaid and
  # own-use activities can generate zero earnings despite positive working hours.
  # Nonworkers receive zero earnings, and reported earnings are converted into
  # September 2009 reais using the IPCA deflator.
  unpaid_main_job <- p$work_position %in% c(11, 12, 13)
  p$earnings <- valid_income(p$earnings_raw)
  p$main_earnings <- valid_income(p$main_earnings_raw)
  p$earnings[is.na(p$earnings) & unpaid_main_job & p$jobs_raw %in% 1] <- 0
  p$main_earnings[is.na(p$main_earnings) & unpaid_main_job] <- 0
  p$earnings[p$employed %in% 0] <- 0
  p$main_earnings[p$employed %in% 0] <- 0
  p$earnings_real <- p$earnings * deflator
  p$main_earnings_real <- p$main_earnings * deflator
  p$paid_work <- ifelse(p$employed %in% 0 | p$earnings %in% 0, 0,
                         ifelse(!is.na(p$earnings) & p$earnings > 0, 1, NA_real_))

  # Measure participation in domestic chores separately from economic work.
  # Domestic hours can reveal another form of labor substitution within the family.
  p$chores <- binary(p$chores_raw, 1, 3)
  p$chores_hours <- valid_range(p$chores_hours_raw, 1, 98)
  p$chores_hours[p$chores %in% 0] <- 0

  # Combine schooling and employment into four mutually exclusive categories:
  # school only, work only, school and work, and neither. These outcomes help
  # us assess how the expansion changes the allocation of adolescents' time.
  observed <- !is.na(p$school) & !is.na(p$employed)
  p$school_only <- ifelse(observed, as.numeric(p$school == 1 & p$employed == 0), NA_real_)
  p$work_only <- ifelse(observed, as.numeric(p$school == 0 & p$employed == 1), NA_real_)
  p$school_and_work <- ifelse(observed, as.numeric(p$school == 1 & p$employed == 1), NA_real_)
  p$neither <- ifelse(observed, as.numeric(p$school == 0 & p$employed == 0), NA_real_)

  # Calculate family income per person. This is the measure used to identify
  # poor families. Also create its inflation-adjusted version for descriptives.
  p$family_income <- valid_income(p$family_income_raw)
  p$family_pc_income <- p$family_income / ifelse(p$family_size > 0, p$family_size, NA_real_)
  p$family_pc_income_real <- p$family_pc_income * deflator
  p$race[is.na(p$race)] <- 9

  # Verify that schooling and occupation status are observed for nearly all
  # children in the relevant age range, catching possible import or coding errors.
  children <- p$age %in% 10:17
  stopifnot(mean(!is.na(p$school[children])) >= .95, mean(!is.na(p$employed[children])) >= .95)
  p
}

# Calculate the 20th percentile of the weighted income distribution. Sorting
# incomes and accumulating survey weights identifies the income cutoff of the
# poorest fifth of the population (or families in the alternative definition).
weighted_quantile <- function(x, w, probability = .20) {
  valid <- !is.na(x) & !is.na(w) & is.finite(w) & w > 0
  x <- x[valid]; w <- w[valid]
  if (!length(x)) stop("No valid observations for the poverty cutoff.")
  order_x <- order(x)
  x[order_x][which(cumsum(w[order_x]) >= probability * sum(w))[1]]
}

# Calculate survey-weighted means using observed outcomes and positive weights.
# Each survey observation represents a different number of people or families.
weighted_average <- function(x, w) {
  valid <- !is.na(x) & !is.na(w) & w > 0
  if (!any(valid)) return(NA_real_)
  weighted.mean(x[valid], w[valid])
}

# 3. IDENTIFY FAMILIES AND CONSTRUCT THE TREATMENT AND CONTROL GROUPS

# Summary: construct the unit of treatment at the family level and identify
# younger children living with the older adolescent. Build a broad sample for
# comparison with Chitolina et al. (2016) and a more restrictive sibling sample
# for our intra-household spillover analysis.
build_samples <- function(people, dwellings, year) {
  # PNAD family membership is based on the recorded relationship to the family
  # reference person. Children recorded within the same family identify our
  # co-resident sibling group. The survey does not establish biological parentage.
  members <- people[people$family_relation %in% 1:5 & !is.na(people$family_number), ]
  heads <- members[members$family_relation == 1, ]
  spouses <- members[members$family_relation == 2, ]
  stopifnot(!anyDuplicated(heads[family_keys]), !anyDuplicated(spouses[family_keys]),
            nrow(heads) > 0, any(heads$family_weight > 0, na.rm = TRUE),
            !anyDuplicated(dwellings[household_keys]))

  # Identify the poorest 20% using person expansion weights and family income
  # per capita. The alternative ranks families using family weights. All families
  # at the cutoff are included, so income ties may make the share exceed 20%.
  cutoff <- if (poverty_weighting == "person") {
    weighted_quantile(members$family_pc_income, members$person_weight)
  } else weighted_quantile(heads$family_pc_income, heads$family_weight)

  # Create one row per family using the reference person's characteristics.
  # Mark whether the family falls below or at the annual poverty cutoff.
  family <- heads[c(family_keys, "state", "urban", "family_weight", "family_size",
                     "family_pc_income", "family_pc_income_real", "race", "female")]
  names(family)[names(family) == "race"] <- "head_race"
  names(family)[names(family) == "female"] <- "head_female"
  family$bottom20 <- !is.na(family$family_pc_income) & family$family_pc_income <= cutoff

  # Count children by age within each family, including the number aged 10-14,
  # 15, 16 and 17. Also record the presence of a spouse. These counts identify
  # the sample of older adolescents who live with a younger sibling.
  child <- members$family_relation == 3
  family_counts <- rowsum(cbind(
    n_children = as.integer(child),
    n_younger = as.integer(child & members$age %in% 10:14),
    n_15 = as.integer(members$age == 15),
    n_16 = as.integer(members$age == 16),
    n_17 = as.integer(members$age == 17),
    n_child_15 = as.integer(child & members$age == 15),
    n_child_16 = as.integer(child & members$age == 16),
    has_spouse = as.integer(members$family_relation == 2)
  ), group = key(members, family_keys), reorder = FALSE)
  index <- match(key(family, family_keys), rownames(family_counts))
  family <- cbind(family, as.data.frame(family_counts[index, , drop = FALSE], row.names = seq_len(nrow(family))))

  # Match the family reference person to their co-resident spouse. Use the
  # maximum observed age and schooling of these parent proxies as family controls.
  spouse_index <- match(key(family, family_keys), key(spouses, family_keys))
  family$parent_age <- pmax(heads$age, spouses$age[spouse_index], na.rm = TRUE)
  family$parent_school <- pmax(heads$school_years, spouses$school_years[spouse_index], na.rm = TRUE)

  # A dwelling can contain more than one family. Count 15-, 16- and 17-year-olds
  # across the dwelling to detect potentially overlapping exposure to BVJ.
  household_members <- people[people$household_relation %in% 1:5, ]
  household_counts <- rowsum(cbind(
    household_n_15 = as.integer(household_members$age == 15),
    household_n_16 = as.integer(household_members$age == 16),
    household_n_17 = as.integer(household_members$age == 17)
  ), group = key(household_members, household_keys), reorder = FALSE)
  index <- match(key(family, household_keys), rownames(household_counts))
  family <- cbind(family, as.data.frame(household_counts[index, , drop = FALSE], row.names = seq_len(nrow(family))))

  # Attach the survey sampling stratum and PSU to each family. These identifiers
  # allow the later regression script to account for correlated observations.
  dwelling_index <- match(key(family, household_keys), key(dwellings, household_keys))
  family$stratum <- dwellings$stratum[dwelling_index]
  family$psu <- dwellings$psu[dwelling_index]

  # Define treatment and control according to the age contrast in the article:
  # treatment = family with a 16-year-old and no 15-year-old in the dwelling;
  # control = family with a 15-year-old and no 16-year-old in the dwelling.
  # Treatment is based on potential eligibility for the age expansion, giving
  # an intention-to-treat comparison. Actual receipt is not observed here.
  family$treat <- ifelse(family$n_child_16 > 0 & family$household_n_15 == 0, 1,
                          ifelse(family$n_child_15 > 0 & family$household_n_16 == 0, 0, NA_real_))
  family$benchmark <- family$bottom20 & !is.na(family$treat)

  # Our main sibling sample requires exactly one focal 15- or 16-year-old,
  # no 17-year-old in the dwelling, and at least one child aged 10-14 in the
  # same family. This creates a unique older adolescent and limits alternative
  # exposure to the expansion through other BVJ-eligible adolescents.
  family$sibling_sample <- family$benchmark &
    family$household_n_15 + family$household_n_16 == 1 &
    family$household_n_17 == 0 & family$n_younger > 0

  # Mark the post-expansion years and classify the family structure. The baseline
  # DiD regression uses 2006 as pre-treatment and 2009 as post-treatment.
  family$post <- as.integer(year >= 2008)
  family$family_structure <- ifelse(family$has_spouse == 1, "couple",
                                    ifelse(family$head_female == 1, "female_head_no_spouse", "male_head_no_spouse"))
  eligible <- family[family$benchmark, ]
  stopifnot(!anyNA(eligible[c("stratum", "psu")]))

  # Merge family-level treatment, poverty status, household characteristics and
  # individual outcomes. Keep focal older adolescents from the benchmark and
  # younger siblings from the strict sibling sample. The role variable allows
  # us to estimate direct effects and spillover effects in separate regressions.
  columns <- c(family_keys, "person_number", "age", "female", "race", "person_weight",
               "school_years", "work_position", "earnings", "main_earnings", outcomes)
  children <- members[child & members$age %in% 10:16, columns]
  children <- merge(children, eligible, by = family_keys, sort = FALSE)
  older <- children$age == 15 + children$treat
  younger <- children$age %in% 10:14 & children$sibling_sample
  children <- children[older | younger, ]
  children$role <- ifelse(children$age >= 15, "older", "younger")

  # Estimate average positive main-job earnings by state, gender and age among
  # 15-16-year-olds in the full survey. This proxy for local youth labor-market
  # opportunities is a control in the paper-style schooling regression.
  wage_keys <- c("state", "age", "female")
  market <- people[people$age %in% c(15, 16) & people$employed %in% 1 &
                     !is.na(people$main_earnings_real) & people$main_earnings_real > 0 &
                     !is.na(people$person_weight) & people$person_weight > 0, ]
  wages <- rowsum(cbind(pay = market$main_earnings_real * market$person_weight,
                        weight = market$person_weight, observations = 1),
                  group = key(market, wage_keys), reorder = FALSE)
  index <- match(key(children, wage_keys), rownames(wages))
  children$market_wage <- (wages[, "pay"] / wages[, "weight"])[index]
  children$market_wage_n <- wages[index, "observations"]

  # Validate the sample: each person appears once, and every family in the
  # strict sample has exactly one older adolescent and at least one younger sibling.
  stopifnot(!anyDuplicated(children[c(family_keys, "person_number")]))
  strict <- children[children$sibling_sample, ]
  counts <- table(key(strict, family_keys), factor(strict$role, levels = c("older", "younger")))
  stopifnot(all(counts[, "older"] == 1), all(counts[, "younger"] >= 1))

  # Document the poverty cutoff and the actual weighted share of people and
  # families below it. These statistics make the sample definition transparent.
  poverty <- data.frame(
    year = year, poverty_weighting = poverty_weighting,
    family_p20_nominal_brl = cutoff,
    family_p20_real_brl_2009 = cutoff * ipca[["2009"]] / ipca[[as.character(year)]],
    n_all_families = nrow(family), n_bottom20 = sum(family$bottom20),
    weighted_family_share = weighted_average(ifelse(is.na(family$family_pc_income), NA, family$bottom20), family$family_weight),
    weighted_population_share = weighted_average(as.numeric(members$family_pc_income <= cutoff), members$person_weight),
    n_income_missing = sum(is.na(family$family_pc_income))
  )

  # Count families, focal adolescents and younger siblings in each treatment
  # group and year. The sample-flow table helps verify sample balance and size.
  flows <- list()
  for (sample in c("benchmark", "sibling")) {
    flag <- if (sample == "benchmark") "benchmark" else "sibling_sample"
    for (treatment in 0:1) {
      families <- family[family[[flag]] & family$treat %in% treatment, ]
      observations <- children[children[[flag]] & children$treat %in% treatment, ]
      flows[[length(flows) + 1L]] <- data.frame(
        year = year, sample = sample, treat = treatment, families = nrow(families),
        older = sum(observations$role == "older"),
        younger = if (sample == "sibling") sum(observations$role == "younger") else NA_integer_
      )
    }
  }
  list(people = children, families = eligible, poverty = poverty, flow = do.call(rbind, flows))
}

# 4. DESCRIPTIVE STATISTICS AND EXPORT

# Summary: report the four treatment-period cells for older and younger children.
# Descriptive statistics establish the sample composition and observed changes
# in schooling, work and earnings before estimating difference-in-differences.
describe <- function(children) {
  # Separate the broad replication sample from the older and younger siblings
  # in the sample designed for our intra-household analysis.
  samples <- list(
    benchmark_older = children[children$role == "older", ],
    sibling_older = children[children$sibling_sample & children$role == "older", ],
    sibling_younger = children[children$role == "younger", ]
  )
  variables <- c(outcomes, "age", "female", "urban", "n_children", "n_younger",
                 "parent_age", "parent_school", "family_pc_income_real")

  # For every sample, survey year, treatment group and variable, calculate the
  # number of observations, survey-weighted mean, weighted standard deviation
  # and unweighted mean. Missing responses are omitted from variable-specific means.
  table <- list()
  for (sample in names(samples)) {
    frame <- samples[[sample]]
    for (year in sort(unique(frame$year))) {
      for (treatment in 0:1) {
        group <- frame[frame$year == year & frame$treat == treatment, ]
        if (!nrow(group)) next
        for (variable in variables) {
          x <- group[[variable]]
          average <- weighted_average(x, group$person_weight)
          table[[length(table) + 1L]] <- data.frame(
            sample = sample, year = year, treat = treatment, variable = variable,
            n_total = nrow(group), n_observed = sum(!is.na(x)), weighted_mean = average,
            weighted_sd = sqrt(weighted_average((x - average)^2, group$person_weight)),
            unweighted_mean = mean(x, na.rm = TRUE)
          )
        }
      }
    }
  }
  do.call(rbind, table)
}

# Save the analytical datasets as compressed CSV files. This preserves the
# original variable names while keeping the files portable between R and Python.
write_gzip_csv <- function(data, filename) {
  con <- gzfile(filename, open = "wt")
  on.exit(close(con))
  write.csv(data, con, row.names = FALSE, na = "")
}

# EXECUTE THE PREPARATION PIPELINE
# Locate the available annual PNAD archives and require 2006 and 2009 for the
# main pre/post comparison. Other years can support later pre-trend checks.
dir.create(processed_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(results_dir, recursive = TRUE, showWarnings = FALSE)
archives <- list.files(raw_dir, pattern = "\\.zip$", full.names = TRUE, ignore.case = TRUE)
years <- as.integer(names(ipca))
selected <- setNames(lapply(years, function(year) {
  path <- archives[grepl(as.character(year), basename(archives), fixed = TRUE)]
  if (length(path) > 1) stop("Multiple archives for ", year)
  path
}), years)
available <- years[lengths(selected) == 1]
if (!all(c(2006, 2009) %in% available)) stop("PNAD 2006 and 2009 ZIP files are required in ", raw_dir)
cat("Available years:", paste(available, collapse = ", "), "\n")

# Apply the same import, cleaning and sample construction procedure separately
# to each available PNAD wave. Stack the resulting cross-sections afterwards.
by_year <- lapply(available, function(year) {
  archive <- selected[[as.character(year)]]
  people <- clean_people(read_pnad(archive, year, "person", person_codes), year)
  dwellings <- read_pnad(archive, year, "dwelling", dwelling_codes)
  build_samples(people, dwellings, year)
})
people <- do.call(rbind, lapply(by_year, `[[`, "people"))
families <- do.call(rbind, lapply(by_year, `[[`, "families"))
poverty <- do.call(rbind, lapply(by_year, `[[`, "poverty"))
flow <- do.call(rbind, lapply(by_year, `[[`, "flow"))

# Export the person- and family-level datasets, the poverty cutoffs, the sample
# counts and the descriptive statistics. The person-level file is the input to
# 02_estimate_older.R and will also be used for the younger-sibling analysis.
write_gzip_csv(people, file.path(processed_dir, "analysis_people.csv.gz"))
write_gzip_csv(families, file.path(processed_dir, "analysis_families.csv.gz"))
write.csv(poverty, file.path(results_dir, "annual_poverty_cutoffs.csv"), row.names = FALSE, na = "")
write.csv(flow, file.path(results_dir, "sample_flow.csv"), row.names = FALSE, na = "")
write.csv(describe(people), file.path(results_dir, "descriptive_statistics.csv"), row.names = FALSE, na = "")
cat("Saved", nrow(people), "child observations and", nrow(families), "families.\n")


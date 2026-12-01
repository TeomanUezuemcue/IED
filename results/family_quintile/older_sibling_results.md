# Direct effects of the Bolsa Família expansion on older adolescents

PNAD 2006 and 2009 | Difference-in-differences | Intention to treat

## Main sample and descriptive statistics

| Year | Focal adolescent | Older siblings / families | Younger siblings (10-14) |
| --- | --- | ---: | ---: |
| 2006 | 15 years old (control) | 1015 | 1489 |
| 2006 | 16 years old (treatment) | 880 | 1347 |
| 2009 | 15 years old (control) | 981 | 1407 |
| 2009 | 16 years old (treatment) | 912 | 1367 |

| Year | Family income per capita cutoff (nominal BRL) | Weighted population below or at cutoff | Weighted families below or at cutoff |
| --- | ---: | ---: | ---: |
| 2006 | 137.00 | 25.15% | 20.00% |
| 2009 | 196.67 | 25.36% | 20.04% |

The weighted quintile includes everyone at the threshold. Rounded or common income values can create ties, making the included population share slightly greater than 20%. The `annual_poverty_cutoffs.csv` file records whether the population-weighted or family-weighted definition was used.

Survey-weighted descriptive means in the sibling sample. School and employment are shown as percentages. Descriptive means for younger siblings support the subsequent spillover work.

| Role | Year | Group | School (%) | Employment (%) | Work hours/week | Earnings (2009 BRL/month) | Domestic hours/week |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| older | 2006 | Control | 87.6 | 26.9 | 7.07 | 12.44 | 9.27 |
| older | 2006 | Treatment | 82.2 | 36.6 | 10.07 | 27.08 | 9.02 |
| older | 2009 | Control | 92.4 | 20.9 | 4.97 | 13.83 | 9.31 |
| older | 2009 | Treatment | 89.9 | 30.1 | 8.25 | 25.72 | 8.90 |
| younger | 2006 | Control | 96.7 | 14.9 | 2.65 | 1.85 | 7.13 |
| younger | 2006 | Treatment | 95.7 | 14.6 | 2.69 | 2.23 | 7.73 |
| younger | 2009 | Control | 97.6 | 9.3 | 1.76 | 1.89 | 6.06 |
| younger | 2009 | Treatment | 96.9 | 13.0 | 2.32 | 2.68 | 6.57 |

## Main sample: focal adolescents with younger siblings

Survey-weighted estimates, demographic and family controls, state fixed effects, standard errors clustered at the PNAD primary sampling unit. Binary outcomes are shown in percentage points, earnings in September 2009 reais, and hours per week.

| Outcome | DiD effect | SE | 95% CI | p-value | N |
| --- | ---: | ---: | ---: | ---: | ---: |
| School attendance | 2.66 | 2.33 | [-1.90, 7.23] | 0.253 | 3779 |
| Employment | -1.44 | 2.98 | [-7.29, 4.40] | 0.628 | 3779 |
| Positive labor earnings | -2.70 | 2.43 | [-7.46, 2.07] | 0.267 | 3779 |
| Weekly hours, all jobs | 0.12 | 0.99 | [-1.83, 2.07] | 0.904 | 3779 |
| Weekly hours, main job | 0.16 | 0.99 | [-1.78, 2.10] | 0.871 | 3779 |
| Monthly earnings, all jobs (September 2009 BRL) | -3.06 | 4.66 | [-12.20, 6.07] | 0.511 | 3779 |
| Monthly earnings, main job (September 2009 BRL) | -2.80 | 4.64 | [-11.90, 6.30] | 0.546 | 3779 |
| School only | 3.99 | 3.16 | [-2.21, 10.20] | 0.207 | 3779 |
| Work only | -0.11 | 1.68 | [-3.41, 3.18] | 0.946 | 3779 |
| School and work | -1.33 | 2.85 | [-6.93, 4.27] | 0.641 | 3779 |
| Neither school nor work | -2.55 | 1.65 | [-5.78, 0.68] | 0.122 | 3779 |
| Domestic chores | -2.64 | 3.03 | [-8.58, 3.30] | 0.383 | 3779 |
| Weekly domestic hours | 0.18 | 0.64 | [-1.07, 1.43] | 0.774 | 3779 |

## Benchmark against Chitolina et al. (2016), Table 5

The broad benchmark follows the article's stated comparison of poor households containing a child aged 15 or 16, excluding dwellings where both ages are present. The additional age-clean benchmark excludes dwellings with a 17-year-old, since that age was also covered by the BVJ expansion. The published estimates are reference values from the paper. Sample construction, reweighted files and control definitions may produce different estimates.

| Sample | School attendance specification | This analysis (pp) | p-value | Published (pp) | N here | Published N |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| benchmark | paper_unadjusted | 3.64 | 0.019 | 4.9 | 7419 | 4781 |
| benchmark | paper_adjusted | 3.11 | 0.043 | 4.7 | 7393 | 4781 |
| benchmark_no_17 | paper_unadjusted | 4.52 | 0.007 | 4.9 | 6257 | 4781 |
| benchmark_no_17 | paper_adjusted | 4.11 | 0.013 | 4.7 | 6237 | 4781 |

## Interpretation

The interaction between treatment status and the post-expansion indicator is the effect of exposure to the age-eligibility extension. Actual benefit receipt is not directly observed in the basic PNAD files. Hours and earnings include zero for nonworkers. The child labor spillover mechanism requires evidence on the older adolescent's labor contribution and subsequent evidence on younger children. Changes in family income may influence the low-income sample selection.

Full specifications, sample sizes, standard errors and confidence intervals are in did_older.csv.

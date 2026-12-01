# Direct effects of the Bolsa Família expansion on older adolescents

PNAD 2006 and 2009 | Difference-in-differences | Intention to treat

## Main sample and descriptive statistics

| Year | Focal adolescent | Older siblings / families | Younger siblings (10-14) |
| --- | --- | ---: | ---: |
| 2006 | 15 years old (control) | 834 | 1259 |
| 2006 | 16 years old (treatment) | 694 | 1089 |
| 2009 | 15 years old (control) | 803 | 1174 |
| 2009 | 16 years old (treatment) | 731 | 1109 |

| Year | Family income per capita cutoff (nominal BRL) | Weighted population below or at cutoff | Weighted families below or at cutoff |
| --- | ---: | ---: | ---: |
| 2006 | 116.67 | 21.11% | 16.80% |
| 2009 | 159.80 | 20.00% | 15.93% |

The weighted quintile includes everyone at the threshold. Rounded or common income values can create ties, making the included population share slightly greater than 20%. The `annual_poverty_cutoffs.csv` file records whether the population-weighted or family-weighted definition was used.

Survey-weighted descriptive means in the sibling sample. School and employment are shown as percentages. Descriptive means for younger siblings support the subsequent spillover work.

| Role | Year | Group | School (%) | Employment (%) | Work hours/week | Earnings (2009 BRL/month) | Domestic hours/week |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| older | 2006 | Control | 87.6 | 26.2 | 6.63 | 10.86 | 9.26 |
| older | 2006 | Treatment | 81.2 | 35.4 | 9.51 | 21.32 | 9.01 |
| older | 2009 | Control | 92.0 | 21.9 | 5.12 | 13.00 | 9.52 |
| older | 2009 | Treatment | 89.5 | 30.6 | 8.17 | 19.45 | 8.90 |
| younger | 2006 | Control | 96.6 | 15.6 | 2.75 | 1.99 | 7.17 |
| younger | 2006 | Treatment | 96.0 | 14.6 | 2.68 | 1.72 | 7.88 |
| younger | 2009 | Control | 97.6 | 9.9 | 1.85 | 1.58 | 6.18 |
| younger | 2009 | Treatment | 97.0 | 14.2 | 2.47 | 2.09 | 6.62 |

## Main sample: focal adolescents with younger siblings

Survey-weighted estimates, demographic and family controls, state fixed effects, standard errors clustered at the PNAD primary sampling unit. Binary outcomes are shown in percentage points, earnings in September 2009 reais, and hours per week.

| Outcome | DiD effect | SE | 95% CI | p-value | N |
| --- | ---: | ---: | ---: | ---: | ---: |
| School attendance | 3.67 | 2.64 | [-1.51, 8.85] | 0.165 | 3056 |
| Employment | -0.78 | 3.28 | [-7.22, 5.66] | 0.812 | 3056 |
| Positive labor earnings | -3.83 | 2.57 | [-8.87, 1.20] | 0.136 | 3056 |
| Weekly hours, all jobs | 0.17 | 1.08 | [-1.94, 2.28] | 0.876 | 3056 |
| Weekly hours, main job | 0.25 | 1.07 | [-1.85, 2.35] | 0.816 | 3056 |
| Monthly earnings, all jobs (September 2009 BRL) | -4.66 | 4.53 | [-13.54, 4.22] | 0.304 | 3056 |
| Monthly earnings, main job (September 2009 BRL) | -4.23 | 4.51 | [-13.07, 4.62] | 0.349 | 3056 |
| School only | 3.92 | 3.51 | [-2.97, 10.82] | 0.264 | 3056 |
| Work only | -0.53 | 1.93 | [-4.31, 3.26] | 0.784 | 3056 |
| School and work | -0.25 | 3.15 | [-6.42, 5.92] | 0.936 | 3056 |
| Neither school nor work | -3.14 | 1.88 | [-6.83, 0.54] | 0.095 | 3056 |
| Domestic chores | -1.65 | 3.32 | [-8.17, 4.87] | 0.620 | 3056 |
| Weekly domestic hours | -0.12 | 0.70 | [-1.49, 1.26] | 0.869 | 3056 |

## Benchmark against Chitolina et al. (2016), Table 5

The broad benchmark follows the article's stated comparison of poor households containing a child aged 15 or 16, excluding dwellings where both ages are present. The additional age-clean benchmark excludes dwellings with a 17-year-old, since that age was also covered by the BVJ expansion. The published estimates are reference values from the paper. Sample construction, reweighted files and control definitions may produce different estimates.

| Sample | School attendance specification | This analysis (pp) | p-value | Published (pp) | N here | Published N |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| benchmark | paper_unadjusted | 4.37 | 0.013 | 4.9 | 5875 | 4781 |
| benchmark | paper_adjusted | 3.84 | 0.027 | 4.7 | 5858 | 4781 |
| benchmark_no_17 | paper_unadjusted | 5.50 | 0.004 | 4.9 | 4918 | 4781 |
| benchmark_no_17 | paper_adjusted | 5.17 | 0.006 | 4.7 | 4905 | 4781 |

## Interpretation

The interaction between treatment status and the post-expansion indicator is the effect of exposure to the age-eligibility extension. Actual benefit receipt is not directly observed in the basic PNAD files. Hours and earnings include zero for nonworkers. The child labor spillover mechanism requires evidence on the older adolescent's labor contribution and subsequent evidence on younger children. Changes in family income may influence the low-income sample selection.

Full specifications, sample sizes, standard errors and confidence intervals are in did_older.csv.

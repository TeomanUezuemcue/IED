# Intra-household spillovers of Bolsa Família

Empirical project based on the expansion of the Bolsa Família program through the Benefício Variável Jovem (BVJ), which began payments in March 2008. This project implements econometric work packages 1 (PNAD preparation and descriptive statistics) and 2 (direct effects on older adolescents).

## Run the analysis in VS Code

The project uses Python 3 with `pandas` and `numpy` for preparation, and base R for estimation. On Windows, the runner will also find the ChatGPT Python runtime and a standard R installation when the two executables are not on PATH.

1. Open this project folder in VS Code.
2. Download the reweighted annual PNAD archives from [IBGE's official microdata directory](https://ftp.ibge.gov.br/Trabalho_e_Rendimento/Pesquisa_Nacional_por_Amostra_de_Domicilios_anual/microdados/reponderacao_2001_2012/). The [2006 ZIP](https://ftp.ibge.gov.br/Trabalho_e_Rendimento/Pesquisa_Nacional_por_Amostra_de_Domicilios_anual/microdados/reponderacao_2001_2012/PNAD_reponderado_2006.zip) and [2009 ZIP](https://ftp.ibge.gov.br/Trabalho_e_Rendimento/Pesquisa_Nacional_por_Amostra_de_Domicilios_anual/microdados/reponderacao_2001_2012/PNAD_reponderado_2009_20171228.zip) are required. These are the two archives used for the completed baseline estimates. The 2004, 2005, 2007 and 2008 archives are optional for later extensions.
3. Place the unmodified ZIP files in `data/raw/`. The `.txt` person and dwelling files and the official input layouts should be inside each archive.
4. Open the PowerShell terminal in VS Code and run `./run_analysis.ps1`. An alternative raw-data folder may be supplied with `-RawDirectory 'C:\path\to\PNAD'`. On another operating system, run `python scripts/01_prepare_pnad.py` followed by `Rscript scripts/02_estimate_older.R`.

The preparation script reads year-specific fixed-width positions from the supplied official SAS/Stata input layouts. If an archive has a different layout format, it reports the required codes and stops. Provide `layout_person_YEAR.csv` or `layout_dwelling_YEAR.csv` in `data/raw/` with fields `code,start,width` (1-based start character), transcribed from the official dictionary for that specific year. It must never reuse a different year's positions without checking the documentation.

### Alternative preparation entirely in R

The equivalent `scripts/01_prepare_pnad.R` uses base R and the same official IBGE layouts, harmonized variables, family/sibling definitions and survey weights. Run from the project directory:

```sh
Rscript scripts/01_prepare_pnad.R
Rscript scripts/02_estimate_older.R data/processed/r_version/analysis_people.csv.gz results/validation/r_version
```

On the Windows machine used for this project, `Rscript.exe` is also available at `C:\Program Files\R\R-4.6.2\bin\Rscript.exe` if it is not on PATH. The preparation script can also be sourced from the project working directory in an interactive R session. The R version writes its treated data to `data/processed/r_version` and its results to `results/validation/r_version`, enabling direct comparison with the main analysis. Verified against the actual PNAD 2006 and 2009 archives: all data fields, sample sizes, poverty cutoffs, descriptive statistics, and 156 regression estimates match the Python-prepared version (within numerical rounding).

## Identification and samples

The base comparison is PNAD 2006 versus PNAD 2009. The 2007 announcement preceded the first payment in March 2008; the base estimates therefore use these unambiguous pre- and post-treatment survey years.

Each PNAD family is identified by survey year, household control number, household serial number, and family number (V0101, V0102, V0103, V0403). Within a family, children of the family reference person (V0402 = 3) are treated as co-resident siblings. PNAD does not reveal whether they share both biological parents. Third-party relatives are not assigned as siblings.

- Benchmark sample: the poorest fifth of the national population by annual family per-capita income, with a 15-year-old child and no 16-year-old in the dwelling, or a 16-year-old child and no 15-year-old in the dwelling. This follows the paper's description of the poorest 20% of the population and serves as a reference check.
- Sibling sample: benchmark families with exactly one person aged 15 or 16 in the dwelling, no person aged 17 in the dwelling, and at least one other child aged 10–14 in the same family. This avoids exposure through a second BVJ-eligible adolescent and provides a unique focal older adolescent for the main study.
- Treatment: focal adolescent is 16; control: focal adolescent is 15. Post = 1 in 2008–2009 for the prepared dataset; the base econometrics uses only 2006 and 2009. Younger siblings have a constant age range of 10–14 in both groups.
- Poverty: calculated nationally each year from declared family income (V4722) and family size (V4724), ranking individuals using person expansion weights (V4729). The twentieth-percentile cutoff includes ties. Because income itself may respond to the policy, the poverty definition should be assessed in the robustness work. The cutoff and actual weighted population and family shares are reported separately. To reproduce the alternative definition of the poorest fifth of families, run `python scripts/01_prepare_pnad.py --poverty-weighting family --processed data/processed/family_quintile --results results/robustness/family_quintile` and then `Rscript scripts/02_estimate_older.R data/processed/family_quintile/analysis_people.csv.gz results/robustness/family_quintile`.

This is an intention-to-treat design. Age-based eligibility is observable, while actual BVJ receipt is generally unavailable in the basic PNAD files. Repeated cross-sections identify changes between comparable family groups, not changes for the same individual or family over time.

## Variables

| Construct | Source | Coding |
| --- | --- | --- |
| Age and sex | V8005, V0302 | Age at reference date, female = 1 for code 4 |
| Family relationship | V0402 | Reference person = 1, spouse = 2, child = 3 |
| Race | V0404 | Categorical original code |
| Attends school | V0602 | 2 yes, 4 no |
| Employment | V4705 (2006), V4805 (2009), V4704 | Employed (occupation status 1); unemployed (2) or inactive (activity status 2) = 0 |
| Weekly hours | V9005, V9058, V9101, V9105 | Main, secondary, and other jobs as appropriate; nonworkers = 0 |
| Monthly labor earnings | V4719, V4718 | All jobs and main job; nonworkers = 0; item nonresponse stays missing |
| Positive earnings | V4719 | 1 if positive earnings; 0 if nonworker or zero earnings |
| Domestic chores | V9121, V9921 | Participation and weekly hours; nonparticipants = 0 hours |
| Educational attainment | V4703 (2006), V4803 (2009) | Codes 1–16 represent zero through 15+ years; 17 is missing |
| Household controls | V4728, V0402, V4803, V0404 | Urban, family structure, number of children, maximum parent-proxy age and education, head race |
| Survey weights and design | V4729, V4732, V4617, V4618 | Person and family weights; dwelling-level stratum and PSU |
| Local youth wage | Calculated from all PNAD 15- and 16-year-olds | Weighted mean positive main-job earnings by year, state, age and sex, entered in log real BRL in the paper-style specification |

Income and earnings are converted into September 2009 BRL using the monthly IPCA index (IBGE SIDRA table 1737). All four schooling/work categories are constructed as mutually exclusive indicators. Working and domestic hours include zeros for nonparticipants; genuine missing responses stay missing. Economic work includes unpaid family work and own-use production under the PNAD occupation definition, distinct from domestic chores.

## Econometric model

For the older adolescent, estimate:

`Y = intercept + beta1*treat + beta2*post + beta3*(treat*post) + X*gamma + error`

The coefficient on the interaction measures the differential change experienced by 16-year-olds relative to 15-year-olds after the reform. Binary outcomes use linear probability models. The code estimates both samples with four specifications: unweighted with HC1 standard errors (with and without controls/local wage), and person-weighted with standard errors clustered by state/PNAD stratum/PSU (with and without demographic and family controls). The survey-weighted adjusted estimate is the main result for older siblings. Linear probability models for the four time-allocation indicators complement the original paper's multinomial-logit approach.

The benchmark compares our school attendance results with Chitolina et al. (2016), Table 5, which reports 4.9 percentage points without controls, 4.7 percentage points with controls and 4,781 observations. Those are published reference estimates. A second benchmark (benchmark_no_17) excludes dwellings that contain 17-year-olds, who also became eligible for BVJ, without requiring younger siblings. It tests the same age contrast without differential exposure through a 17-year-old. The script calculates all new results directly from the supplied microdata.

## Outputs

Start with the [results index](results/README.md). The main analysis, robustness checks and validation results have designated folders.

| Output | Meaning |
| --- | --- |
| `data/processed/analysis_people.csv.gz` | Focal adolescents and younger siblings, with sample flags, household identifiers, covariates and outcomes |
| `data/processed/analysis_families.csv.gz` | Benchmark-eligible family-level data and strict-sample indicator |
| `results/main/annual_poverty_cutoffs.csv` | Annual bottom-quintile cutoffs, family counts and missing income |
| `results/main/sample_flow.csv` | Counts of families and children by year, group and sample |
| `results/main/descriptive_statistics.csv` | Weighted and unweighted outcome and covariate means, standard deviations and observed N |
| `results/main/did_older.csv` | Estimates, standard errors, confidence intervals, p-values, control pre-reform means and sample sizes |
| `results/main/older_sibling_results.md` | Sample and descriptive statistics, readable primary result table, and comparison with the published schooling effect |
| `results/robustness/family_quintile/` | Estimates using the alternative family-weighted poverty quintile |
| `results/validation/` | R-Python comparison outputs and raw file checksums |

The next econometric work package can use `analysis_people.csv.gz` filtered to `role == "younger"` and `sibling_sample == True` for the main spillover regressions.

## Sources

- Chitolina, L., Foguel, M. N., and Menezes-Filho, N. A. (2016). *The Impact of the Expansion of the Bolsa Família Program on the Time Allocation of Youths and Their Parents*. Revista Brasileira de Economia 70(2), 183–202. [DOI](https://doi.org/10.5935/0034-7140.20160009).
- IBGE. [PNAD annual microdata and documentation](https://www.ibge.gov.br/estatisticas/sociais/populacao/9127-pesquisa-nacional-por-amostra-de-domicilios.html?=&t=microdados).
- IBGE. [IPCA historical series, SIDRA table 1737](https://sidra.ibge.gov.br/tabela/1737).
- Ministério do Desenvolvimento Social. [Informe Bolsa Família 118, March 2008](https://www.mds.gov.br/webarquivos/publicacao/bolsa_familia/Informes/Informe%20118.pdf).

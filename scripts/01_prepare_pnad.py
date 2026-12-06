"""Prepare harmonized PNAD family and sibling samples from IBGE ZIP files."""

import argparse
import io
import re
import zipfile
from pathlib import Path

import numpy as np
import pandas as pd


ROOT = Path(__file__).resolve().parents[1]
IPCA_SEPTEMBER = {
    2004: 2351.82, 2005: 2493.79, 2006: 2585.99,
    2007: 2693.21, 2008: 2861.55, 2009: 2985.83,
}
PERSON_CODES = {
    "V0101": "year", "V0102": "control", "V0103": "serial",
    "V0301": "person_number", "V0302": "sex", "V8005": "age",
    "V0401": "household_relation", "V0402": "family_relation",
    "V0403": "family_number", "V0404": "race", "V0602": "school_raw",
    "V4803": "school_years_raw", "V4704": "activity_raw",
    "V4805": "occupation_raw", "V4706": "work_position",
    "V9005": "jobs_raw", "V9058": "main_hours_raw",
    "V9101": "second_hours_raw", "V9105": "other_hours_raw",
    "V4718": "main_earnings_raw", "V4719": "earnings_raw",
    "V4720": "personal_income_raw", "V4722": "family_income_raw",
    "V4724": "family_size", "V4728": "census_situation",
    "V4729": "person_weight", "V4732": "family_weight",
    "V9121": "chores_raw", "V9921": "chores_hours_raw",
}
DWELLING_CODES = {
    "V0101": "year", "V0102": "control", "V0103": "serial",
    "V4617": "stratum", "V4618": "psu",
}
HOUSEHOLD_KEYS = ["year", "control", "serial"]
FAMILY_KEYS = HOUSEHOLD_KEYS + ["family_number"]
OUTCOMES = [
    "school", "employed", "paid_work", "work_hours", "main_work_hours",
    "earnings_real", "main_earnings_real", "chores", "chores_hours",
    "school_only", "work_only", "school_and_work", "neither",
]


def parse_layout(content):
    """Read IBGE SAS column definitions or explicit column ranges."""
    source = content.decode("latin-1")
    source = re.sub(r"/\*.*?\*/", " ", source, flags=re.S)
    source = re.sub(r"(?m)^\s*\*[^;]*;", " ", source)
    layout = {}
    name = r"(?:V\d+|UF|UPA)"
    # Formatted SAS input: @27 V8005 3. or @5 V0102 $8.
    for match in re.finditer(
        rf"@\s*(\d+)\s+({name})\s+\$?\s*(?:CHAR|BEST|Z)?(\d+)\.(?:\d+)?",
        source, re.I,
    ):
        start, code, width = match.groups()
        layout[code.upper()] = (int(start) - 1, int(start) - 1 + int(width))
    # SAS column input: V8005 27-29 or V0102 $ 5-12.
    for match in re.finditer(
        rf"\b({name})\s+\$?\s*(\d+)\s*-\s*(\d+)", source, re.I
    ):
        code, start, end = match.groups()
        layout[code.upper()] = (int(start) - 1, int(end))
    # A tabular input listing with explicitly labelled start/length is also
    # supported via the layout override CSV, rather than guessing its format.
    return layout


def override_layout(raw_dir, year, record):
    path = raw_dir / f"layout_{record}_{year}.csv"
    if not path.exists():
        return {}
    frame = pd.read_csv(path)
    if not {"code", "start", "width"}.issubset(frame.columns):
        raise ValueError(f"{path.name} requires code,start,width columns (1-based start).")
    return {
        str(row.code).upper(): (int(row.start) - 1, int(row.start) - 1 + int(row.width))
        for row in frame.itertuples(index=False)
    }


def select_archive(raw_dir, year):
    candidates = sorted(p for p in raw_dir.glob("*.zip") if str(year) in p.name)
    if not candidates:
        return None
    if len(candidates) != 1:
        raise ValueError(f"More than one ZIP matches {year}: {[p.name for p in candidates]}")
    return candidates[0]


def find_record(archive, year, record):
    prefix = "pes" if record == "person" else "dom"
    entries = [entry for entry in archive.infolist() if not entry.is_dir()]
    possible = [
        entry for entry in entries
        if str(year) in Path(entry.filename).name.lower()
        and Path(entry.filename).name.lower().startswith(prefix)
        and Path(entry.filename).suffix.lower() in {".txt", ".dat"}
    ]
    if not possible:
        raise ValueError(f"No {prefix.upper()}{year}.txt data file found in {archive.filename}.")
    data = max(possible, key=lambda entry: entry.file_size)
    layouts = [
        entry for entry in entries
        if prefix in Path(entry.filename).name.lower()
        and "input" in Path(entry.filename).name.lower()
        and "status" not in Path(entry.filename).name.lower()
        and Path(entry.filename).suffix.lower() in {".txt", ".sas", ".do"}
    ]
    return data, layouts


def read_record(archive, raw_dir, year, record, fields):
    data, candidates = find_record(archive, year, record)
    layouts = [parse_layout(archive.read(entry)) for entry in candidates]
    layout = max(layouts, key=lambda item: len(set(item) & set(fields)), default={})
    layout.update(override_layout(raw_dir, year, record))
    # The 2006 official input file labels these derived variables V4703 and
    # V4705, whereas the 2009 file uses V4803 and V4805 for the same concepts.
    if record == "person":
        for current, previous in [("V4803", "V4703"), ("V4805", "V4705")]:
            if current not in layout and previous in layout:
                layout[current] = layout[previous]
    missing = sorted(set(fields) - set(layout))
    if missing:
        raise ValueError(
            f"{year} {record}: official input layout lacks {missing}. "
            f"Inspect the ZIP's Input directory and supply layout_{record}_{year}.csv "
            "using the year-specific IBGE dictionary. Do not assume positions from another year."
        )
    colspecs = [layout[code] for code in fields]
    if any(start < 0 or end <= start for start, end in colspecs):
        raise ValueError(f"Invalid field positions for {year} {record}.")
    pieces = []
    with archive.open(data) as handle:
        with io.TextIOWrapper(handle, encoding="latin-1") as stream:
            for chunk in pd.read_fwf(
                stream, colspecs=colspecs, names=list(fields.values()),
                header=None, dtype=str, chunksize=50000,
            ):
                for column in chunk.columns:
                    chunk[column] = pd.to_numeric(chunk[column], errors="coerce")
                # Some old ASCII files have a DOS end-of-file marker.
                pieces.append(chunk.loc[chunk["year"].notna()])
    result = pd.concat(pieces, ignore_index=True)
    if result.empty or not result["year"].eq(year).all():
        raise ValueError(f"Unexpected year values in {data.filename}.")
    for key in HOUSEHOLD_KEYS:
        if result[key].isna().any():
            raise ValueError(f"Missing {key} in {data.filename}.")
        result[key] = result[key].astype("int64")
    print(f"{year} {record}: {len(result):,} records from {data.filename}", flush=True)
    return result


def binary_code(column, yes, no):
    return pd.Series(np.select([column.eq(yes), column.eq(no)], [1.0, 0.0], np.nan),
                     index=column.index)


def valid_income(column):
    return column.where(column.ge(0) & column.lt(999_999_999_999))


def working_hours(people):
    main = people["main_hours_raw"].where(people["main_hours_raw"].between(1, 98))
    second = people["second_hours_raw"].where(people["second_hours_raw"].between(1, 98))
    other = people["other_hours_raw"].where(people["other_hours_raw"].between(1, 98))
    jobs = people["jobs_raw"]
    total = pd.Series(np.nan, index=people.index)
    total.loc[jobs.eq(1)] = main
    total.loc[jobs.eq(3)] = main + second
    total.loc[jobs.eq(5)] = main + second + other
    total.loc[people["employed"].eq(0)] = 0
    main.loc[people["employed"].eq(0)] = 0
    return total, main


def recode_people(people, year):
    if people["person_number"].isna().any() or people.duplicated(HOUSEHOLD_KEYS + ["person_number"]).any():
        raise ValueError(f"Invalid or duplicate person keys in {year}.")
    invalid_age = ~people["age"].between(0, 120)
    invalid_sex = ~people["sex"].isin([2, 4])
    # A handful of records with an "unknown age" code (e.g. 999) is a data feature, but a
    # shifted layout would break a large share of records, so that case must still stop.
    if invalid_sex.any() or invalid_age.mean() > 0.0005:
        raise ValueError(
            f"Invalid age or sex codes in {year}; verify the input layout. "
            f"Invalid age: {int(invalid_age.sum())} of {len(people)} "
            f"(values {sorted(people.loc[invalid_age, 'age'].dropna().unique())[:10]}); "
            f"invalid sex: {int(invalid_sex.sum())} "
            f"(values {sorted(people.loc[invalid_sex, 'sex'].dropna().unique())[:10]})."
        )
    people = people.copy()
    if invalid_age.any():
        print(f"WARNING {year}: {int(invalid_age.sum())} persons with unknown age set to missing.", flush=True)
        people.loc[invalid_age, "age"] = np.nan
    people["state"] = people["control"] // 1_000_000
    people["female"] = binary_code(people["sex"], 4, 2)
    people["urban"] = np.select(
        [people["census_situation"].between(1, 3), people["census_situation"].between(4, 8)],
        [1.0, 0.0], np.nan,
    )
    people["school"] = binary_code(people["school_raw"], 2, 4)
    people["school_years"] = (people["school_years_raw"] - 1).where(
        people["school_years_raw"].between(1, 16)
    )
    people["employed"] = np.select(
        [people["occupation_raw"].eq(1),
         people["occupation_raw"].eq(2) | people["activity_raw"].eq(2)],
        [1.0, 0.0], np.nan,
    )
    people["work_hours"], people["main_work_hours"] = working_hours(people)
    for source, target in [("earnings_raw", "earnings"), ("main_earnings_raw", "main_earnings")]:
        income = valid_income(people[source])
        unpaid = people["work_position"].isin([11, 12, 13])
        # Nonworkers earn zero. Own-use or unpaid main jobs earn zero in the
        # main job, but all-job earnings may still include a paid second job.
        zero = people["employed"].eq(0) | (
            unpaid & (people["jobs_raw"].eq(1) | (target == "main_earnings"))
        )
        people[target] = income.mask(zero & income.isna(), 0)
        people.loc[people["employed"].eq(0), target] = 0
        people[f"{target}_real"] = people[target] * IPCA_SEPTEMBER[2009] / IPCA_SEPTEMBER[year]
    people["paid_work"] = np.select(
        [people["employed"].eq(0) | people["earnings"].eq(0), people["earnings"].gt(0)],
        [0.0, 1.0], np.nan,
    )
    people["chores"] = binary_code(people["chores_raw"], 1, 3)
    people["chores_hours"] = people["chores_hours_raw"].where(people["chores_hours_raw"].between(1, 98))
    people.loc[people["chores"].eq(0), "chores_hours"] = 0
    observed = people["school"].notna() & people["employed"].notna()
    for outcome, school, employed in [
        ("school_only", 1, 0), ("work_only", 0, 1),
        ("school_and_work", 1, 1), ("neither", 0, 0),
    ]:
        people[outcome] = (people["school"].eq(school) & people["employed"].eq(employed)).astype(float).where(observed)
    people["family_income"] = valid_income(people["family_income_raw"])
    people["family_pc_income"] = people["family_income"] / people["family_size"].where(people["family_size"].gt(0))
    people["family_pc_income_real"] = people["family_pc_income"] * IPCA_SEPTEMBER[2009] / IPCA_SEPTEMBER[year]
    people["race"] = people["race"].fillna(9).astype(int)
    if people.loc[people["age"].between(10, 17), "school"].notna().mean() < 0.95:
        raise ValueError(f"Unexpected missing school data in {year}; verify the layout and coding.")
    if people.loc[people["age"].between(10, 17), "employed"].notna().mean() < 0.95:
        raise ValueError(f"Unexpected missing employment data in {year}; verify the layout and coding.")
    return people


def weighted_quantile(values, weights, probability):
    valid = values.notna() & weights.gt(0) & np.isfinite(weights)
    ordered = pd.DataFrame({"value": values[valid], "weight": weights[valid]}).sort_values("value")
    if ordered.empty:
        raise ValueError("Cannot calculate poverty cutoff without observed family income and weights.")
    cumulative = ordered["weight"].cumsum()
    position = np.searchsorted(cumulative.to_numpy(), probability * cumulative.iloc[-1], side="left")
    return float(ordered["value"].iloc[position])


def weighted_mean(values, weights):
    valid = values.notna() & weights.gt(0)
    return np.average(values[valid], weights=weights[valid]) if valid.any() else np.nan


def family_and_sibling_sample(people, dwellings, year, poverty_weighting, poverty_quantile=0.20):
    # Children share the same PNAD family reference person. The survey cannot
    # independently verify whether all such children share both biological parents.
    members = people.loc[people["family_relation"].between(1, 5) & people["family_number"].notna()].copy()
    members["family_number"] = members["family_number"].astype(int)
    heads = members.loc[members["family_relation"].eq(1)].copy()
    if heads.duplicated(FAMILY_KEYS).any():
        raise ValueError(f"Multiple family reference persons in {year}.")
    if heads.empty or not heads["family_weight"].gt(0).any():
        raise ValueError(f"No valid family reference persons or family weights in {year}.")
    # The paper describes the bottom 20 percent of the population. Rank people
    # by their family's income per capita using person expansion weights. The
    # family-weighted alternative is separately reproducible as a sensitivity.
    if poverty_weighting == "person":
        cutoff = weighted_quantile(members["family_pc_income"], members["person_weight"], poverty_quantile)
    else:
        cutoff = weighted_quantile(heads["family_pc_income"], heads["family_weight"], poverty_quantile)
    families = heads[FAMILY_KEYS + [
        "state", "urban", "family_weight", "family_size", "family_pc_income",
        "family_pc_income_real", "race", "female",
    ]].rename(columns={"race": "head_race", "female": "head_female"})
    families["bottom20"] = families["family_pc_income"].le(cutoff) & families["family_pc_income"].notna()
    members["is_child"] = members["family_relation"].eq(3).astype(int)
    members["young_child"] = (members["is_child"].eq(1) & members["age"].between(10, 14)).astype(int)
    members["is_15"] = members["age"].eq(15).astype(int)
    members["is_16"] = members["age"].eq(16).astype(int)
    members["is_17"] = members["age"].eq(17).astype(int)
    members["child_15"] = members["is_15"] * members["is_child"]
    members["child_16"] = members["is_16"] * members["is_child"]
    members["spouse"] = members["family_relation"].eq(2).astype(int)
    parent = members["family_relation"].isin([1, 2])
    members["parent_age"] = members["age"].where(parent)
    members["parent_school"] = members["school_years"].where(parent)
    grouped = members.groupby(FAMILY_KEYS, sort=False)
    composition = grouped.agg(
        n_children=("is_child", "sum"), n_younger=("young_child", "sum"),
        n_15=("is_15", "sum"), n_16=("is_16", "sum"), n_17=("is_17", "sum"),
        n_child_15=("child_15", "sum"), n_child_16=("child_16", "sum"),
        has_spouse=("spouse", "max"), parent_age=("parent_age", "max"),
        parent_school=("parent_school", "max"),
    ).reset_index()
    families = families.merge(composition, on=FAMILY_KEYS, validate="one_to_one")
    household_members = people.loc[people["household_relation"].between(1, 5), HOUSEHOLD_KEYS + ["age"]].copy()
    for age in [15, 16, 17]:
        household_members[f"household_n_{age}"] = household_members["age"].eq(age).astype(int)
    household_composition = household_members.groupby(HOUSEHOLD_KEYS, as_index=False)[
        ["household_n_15", "household_n_16", "household_n_17"]
    ].sum()
    families = families.merge(household_composition, on=HOUSEHOLD_KEYS, validate="many_to_one")
    families = families.merge(dwellings, on=HOUSEHOLD_KEYS, how="left", validate="many_to_one")
    families["treat"] = np.select(
        [families["n_child_16"].gt(0) & families["household_n_15"].eq(0),
         families["n_child_15"].gt(0) & families["household_n_16"].eq(0)],
        [1.0, 0.0], np.nan,
    )
    families["benchmark"] = families["bottom20"] & families["treat"].notna()
    families["sibling_sample"] = (
        families["benchmark"] & (families["household_n_15"] + families["household_n_16"]).eq(1)
        & families["household_n_17"].eq(0) & families["n_younger"].gt(0)
    )
    families["post"] = int(year >= 2008)
    families["family_structure"] = np.select(
        [families["has_spouse"].eq(1), families["head_female"].eq(1)],
        ["couple", "female_head_no_spouse"], "male_head_no_spouse",
    )
    valid_families = families.loc[families["benchmark"]].copy()
    if valid_families[["stratum", "psu"]].isna().any().any():
        raise ValueError(f"Eligible families lack household survey-design identifiers in {year}.")
    people_columns = FAMILY_KEYS + [
        "person_number", "age", "female", "race", "person_weight", "school_years",
        "work_position", "earnings", "main_earnings", *OUTCOMES,
    ]
    children = members.loc[members["is_child"].eq(1) & members["age"].between(10, 16), people_columns]
    children = children.merge(valid_families, on=FAMILY_KEYS, validate="many_to_one")
    older = children["age"].eq(15 + children["treat"])
    younger = children["age"].between(10, 14) & children["sibling_sample"]
    children = children.loc[older | younger].copy()
    children["role"] = np.where(children["age"].ge(15), "older", "younger")
    # State-by-age-by-sex mean main-job pay among all employed youths with
    # positive earnings, including outside the low-income sample (real BRL).
    market = people.loc[
        people["age"].isin([15, 16]) & people["employed"].eq(1)
        & people["main_earnings_real"].gt(0) & people["person_weight"].gt(0),
        ["state", "age", "female", "person_weight", "main_earnings_real"],
    ].copy()
    market["pay_times_weight"] = market["main_earnings_real"] * market["person_weight"]
    wages = market.groupby(["state", "age", "female"], as_index=False).agg(
        sum_pay=("pay_times_weight", "sum"), sum_weight=("person_weight", "sum"),
        market_wage_n=("person_weight", "size"),
    )
    wages["market_wage"] = wages["sum_pay"] / wages["sum_weight"]
    children = children.merge(wages[["state", "age", "female", "market_wage", "market_wage_n"]],
                              on=["state", "age", "female"], how="left", validate="many_to_one")
    if children.duplicated(FAMILY_KEYS + ["person_number"]).any():
        raise ValueError("Child records are duplicated after joining families.")
    strict = children.loc[children["sibling_sample"]]
    strict_counts = strict.groupby(FAMILY_KEYS)["role"].value_counts().unstack(fill_value=0)
    if not strict_counts.empty and (not strict_counts["older"].eq(1).all() or not strict_counts["younger"].ge(1).all()):
        raise ValueError("Strict families must have exactly one focal adolescent and at least one younger child.")
    cutoff_row = {
        "year": year, "poverty_weighting": poverty_weighting, "poverty_quantile": poverty_quantile, "family_p20_nominal_brl": cutoff,
        "family_p20_real_brl_2009": cutoff * IPCA_SEPTEMBER[2009] / IPCA_SEPTEMBER[year],
        "n_all_families": len(families), "n_bottom20": int(families["bottom20"].sum()),
        "weighted_family_share": weighted_mean(families["bottom20"].astype(float).where(families["family_pc_income"].notna()), families["family_weight"]),
        "weighted_population_share": weighted_mean(members["family_pc_income"].le(cutoff).astype(float).where(members["family_pc_income"].notna()), members["person_weight"]),
        "n_income_missing": int(families["family_pc_income"].isna().sum()),
    }
    flow = []
    for sample, flag in [("benchmark", "benchmark"), ("sibling", "sibling_sample")]:
        for treatment in [0, 1]:
            fam = families.loc[families[flag] & families["treat"].eq(treatment)]
            obs = children.loc[children[flag] & children["treat"].eq(treatment)]
            flow.append({"year": year, "sample": sample, "treat": treatment,
                         "families": len(fam), "older": int(obs["role"].eq("older").sum()),
                         "younger": int(obs["role"].eq("younger").sum()) if sample == "sibling" else np.nan})
    return children, valid_families, cutoff_row, flow


def descriptives(children):
    rows = []
    for sample, frame in [("benchmark_older", children.loc[children["role"].eq("older")]),
                          ("sibling_older", children.loc[children["sibling_sample"] & children["role"].eq("older")]),
                          ("sibling_younger", children.loc[children["role"].eq("younger")])]:
        for (year, treatment), group in frame.groupby(["year", "treat"]):
            for outcome in [*OUTCOMES, "age", "female", "urban", "n_children", "n_younger",
                            "parent_age", "parent_school", "family_pc_income_real"]:
                values = group[outcome]
                weights = group["person_weight"]
                mean = weighted_mean(values, weights)
                sd = np.sqrt(weighted_mean((values - mean) ** 2, weights))
                rows.append({"sample": sample, "year": year, "treat": int(treatment),
                             "variable": outcome, "n_total": len(group), "n_observed": int(values.notna().sum()),
                             "weighted_mean": mean, "weighted_sd": sd, "unweighted_mean": values.mean()})
    return pd.DataFrame(rows)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--raw", type=Path, default=ROOT / "data" / "raw")
    parser.add_argument("--processed", type=Path, default=ROOT / "data" / "processed")
    parser.add_argument("--results", type=Path, default=ROOT / "results" / "main")
    parser.add_argument("--years", nargs="+", type=int, default=list(IPCA_SEPTEMBER))
    parser.add_argument("--poverty-weighting", choices=["person", "family"], default="person",
                        help="Define the poorest 20%% of people (default) or families.")
    parser.add_argument("--poverty-quantile", type=float, default=0.20,
                        help="Poverty cutoff quantile (default 0.20 = poorest fifth; the column name bottom20 is kept).")
    args = parser.parse_args()
    if not 0 < args.poverty_quantile < 1:
        raise SystemExit("--poverty-quantile must lie between 0 and 1.")
    args.processed.mkdir(parents=True, exist_ok=True)
    args.results.mkdir(parents=True, exist_ok=True)
    archives = {year: select_archive(args.raw, year) for year in args.years}
    available = {year: path for year, path in archives.items() if path is not None}
    if not {2006, 2009}.issubset(available):
        raise SystemExit(f"Place the official PNAD 2006 and 2009 ZIP files in {args.raw}. Found {sorted(available)}.")
    print(f"Available years: {sorted(available)}. Missing optional years: {sorted(set(args.years) - set(available))}.")
    children, families, cutoffs, sample_flow = [], [], [], []
    for year, path in sorted(available.items()):
        if year not in IPCA_SEPTEMBER:
            raise ValueError(f"No IPCA reference value for {year}.")
        with zipfile.ZipFile(path) as archive:
            people = recode_people(read_record(archive, args.raw, year, "person", PERSON_CODES), year)
            dwellings = read_record(archive, args.raw, year, "dwelling", DWELLING_CODES)
        if dwellings.duplicated(HOUSEHOLD_KEYS).any():
            raise ValueError(f"Duplicate dwelling keys in {year}.")
        persons, fam, cutoff, flow = family_and_sibling_sample(people, dwellings, year, args.poverty_weighting, args.poverty_quantile)
        children.append(persons)
        families.append(fam)
        cutoffs.append(cutoff)
        sample_flow.extend(flow)
        del people, dwellings
    combined = pd.concat(children, ignore_index=True)
    family_data = pd.concat(families, ignore_index=True)
    combined.to_csv(args.processed / "analysis_people.csv.gz", index=False, compression="gzip")
    family_data.to_csv(args.processed / "analysis_families.csv.gz", index=False, compression="gzip")
    pd.DataFrame(cutoffs).to_csv(args.results / "annual_poverty_cutoffs.csv", index=False)
    pd.DataFrame(sample_flow).to_csv(args.results / "sample_flow.csv", index=False)
    descriptives(combined).to_csv(args.results / "descriptive_statistics.csv", index=False)
    print(f"Saved {len(combined):,} child observations and {len(family_data):,} families.", flush=True)


if __name__ == "__main__":
    main()

# 01_cleaning.R ---------------------------------------------------------------
# Raw -> clean. Reads data/raw/, writes data/processed/. Never edits data/raw/.
#
# Flow: 1) D1 from GHO JSON  2) D2 from World Bank  3) join  4) missing values
#       5) derived variables + outlier report  6) save  7) D3 monthly series
source(here::here("scripts", "00_config.R"))
source(here::here("scripts", "helpers.R"))
suppressPackageStartupMessages({
  library(tidyverse); library(janitor); library(jsonlite); library(lubridate)
})
set.seed(SEED)
dir.create(proc_path(), recursive = TRUE, showWarnings = FALSE)
log <- new_logger()

# =============================================================================
# Functions
# =============================================================================

# One GHO indicator (JSON) -> tidy long table: country, year, region, indicator, value.
# Keeps country rows and "both sexes" / "total" breakdowns only.
parse_gho_indicator <- function(code, name) {
  f <- raw_path("gho_json", paste0(code, ".json"))
  if (!file.exists(f)) return(NULL)
  v <- fromJSON(f)$value
  if (NROW(v) == 0) return(NULL)
  df <- as_tibble(v) |> clean_names()
  for (col in c("dim1", "dim2", "dim3", "parent_location_code", "numeric_value"))
    if (!col %in% names(df)) df[[col]] <- NA
  df |>
    mutate(across(c(dim1, dim2, dim3, parent_location_code), as.character)) |>
    filter(spatial_dim_type == "COUNTRY", is.na(dim2), is.na(dim3),
           is.na(dim1) | str_detect(dim1, "BTSX|TOTL")) |>
    transmute(iso3 = spatial_dim, year = as.integer(time_dim),
              who_region = parent_location_code,
              indicator = name, value = as.numeric(numeric_value))
}

# All indicators -> one wide country-year table (D1 + D4 years together)
build_gho_panel <- function(indicators, years) {
  long <- map2_dfr(indicators$code, indicators$name, parse_gho_indicator)
  stopifnot("No GHO data found: run scripts/00_download_data.R first" = nrow(long) > 0)
  n0 <- nrow(long)
  long <- long |> filter(!is.na(value), year %in% years)
  log$add("GHO: keep country-level total rows, non-missing values, D1+D4 years",
          n0, nrow(long), "Only country rows with a numeric value in the study years are usable")

  n_dup_keys <- long |> count(iso3, year, indicator) |> filter(n > 1) |> nrow()
  message("Duplicate country-year-indicator keys averaged: ", n_dup_keys)

  regions <- long |> filter(!is.na(who_region)) |> distinct(iso3, who_region) |>
    group_by(iso3) |> slice(1) |> ungroup()

  wide <- long |>
    group_by(iso3, year, indicator) |>
    summarise(value = mean(value), .groups = "drop") |>
    pivot_wider(names_from = indicator, values_from = value) |>
    left_join(regions, by = "iso3")
  stopifnot("life_exp missing: check WHOSIS_000001 downloaded" = "life_exp" %in% names(wide))

  n0 <- nrow(wide)
  wide <- wide |> filter(!is.na(life_exp)) |> distinct()
  log$add("Pivot wide; drop rows with no life expectancy; distinct()", n0, nrow(wide),
          "Outcome variable must be present; duplicates removed")
  wide
}

# World Bank file -> one row per country-year (aggregates such as "World" removed)
load_wdi <- function() {
  wdi <- read_csv(raw_path("d2_worldbank_wdi.csv"), show_col_types = FALSE) |>
    clean_names() |>
    filter(!is.na(region), region != "Aggregates") |>
    transmute(iso3 = str_to_upper(str_trim(iso3c)), year, gdp_pc, health_exp_pc,
              urban_pct, population, unemployment, income = as.character(income))
  stopifnot("WDI key not unique" = nrow(wdi) == nrow(distinct(wdi, iso3, year)))
  wdi
}

# Left-join D2 onto a panel; returns the joined data and a one-row join check
join_d2 <- function(d, wdi, label) {
  out <- left_join(d, wdi, by = c("iso3", "year"))
  unmatched <- anti_join(d, wdi, by = c("iso3", "year"))
  stopifnot("Join multiplied rows: key not unique" = nrow(out) == nrow(d))
  list(data = out,
       check = tibble(dataset = label, rows_before = nrow(d), rows_after = nrow(out),
                      unmatched_rows = nrow(unmatched),
                      unmatched_iso3 = paste(head(unique(unmatched$iso3), 15), collapse = " ")))
}

# Keep countries with a valid income group and WHO region
keep_valid_groups <- function(d, label) {
  n0 <- nrow(d)
  d <- d |> filter(income %in% INCOME_LEVELS, !is.na(who_region))
  log$add(paste0(label, ": keep countries with an income group and WHO region"), n0, nrow(d),
          "Needed for group comparisons; aggregates and unclassified economies removed")
  d
}

# Drop sparse columns, median-impute the rest. D4 is imputed with D1 medians (no leakage).
handle_missing <- function(d1, d4, max_missing) {
  num_cols <- d1 |> select(where(is.numeric)) |> select(-year) |> names()
  na_report <- tibble(variable = num_cols,
                      n_missing = map_int(d1[num_cols], ~ sum(is.na(.x))),
                      pct_missing = round(map_dbl(d1[num_cols], ~ mean(is.na(.x))), 3)) |>
    arrange(desc(pct_missing))
  dropped <- setdiff(na_report$variable[na_report$pct_missing > max_missing], "life_exp")
  if (length(dropped)) message("Dropping (too many NA): ", paste(dropped, collapse = ", "))
  d1 <- d1 |> select(-any_of(dropped)); d4 <- d4 |> select(-any_of(dropped))
  keep_num <- setdiff(num_cols, dropped)
  impute_vals <- map_dbl(d1[keep_num], ~ median(.x, na.rm = TRUE))
  for (v in keep_num) {
    d1[[v]] <- replace_na(d1[[v]], impute_vals[[v]])
    d4[[v]] <- replace_na(d4[[v]], impute_vals[[v]])
  }
  log$add("Drop columns > MAX_MISSING NA; median-impute the rest", nrow(d1), nrow(d1),
          paste0("Dropped: ", ifelse(length(dropped), paste(dropped, collapse = ", "), "none"),
                 ". Median is robust to skew. EDIT this reason to match your own justification."))
  list(d1 = d1, d4 = d4, na_report = na_report, dropped = dropped,
       impute_vals = impute_vals, keep_num = keep_num)
}

# Log-transforms and the binary outcome (cut-off is set on D1 and reused on D4)
add_derived <- function(d, cutoff) d |>
  mutate(log_gdp_pc = log(gdp_pc), log_health_exp_pc = log(health_exp_pc),
         high_life_exp = as.integer(life_exp > cutoff))

# IQR-rule outlier report (flag only; nothing is removed)
iqr_outlier_report <- function(d, vars) map_dfr(vars, function(v) {
  x <- d[[v]]; q <- quantile(x, c(.25, .75)); i <- q[2] - q[1]
  lo <- q[1] - 1.5 * i; hi <- q[2] + 1.5 * i
  tibble(variable = v, lower_fence = lo, upper_fence = hi, n_outliers = sum(x < lo | x > hi))
})

# D3: monthly series with columns `date` and `value` -> clean, validated
clean_d3 <- function(path) {
  d3 <- read_csv(path, show_col_types = FALSE) |> clean_names()
  stopifnot("d3 needs columns `date` and `value`" = all(c("date", "value") %in% names(d3)))
  n0 <- nrow(d3)
  d3 <- d3 |>
    mutate(date = floor_date(as.Date(parse_date_time(as.character(date),
             orders = c("ymd", "ym", "my", "bY", "mY"))), "month"),
           value = parse_number(as.character(value))) |>
    filter(!is.na(date)) |> distinct(date, .keep_all = TRUE) |> arrange(date)
  expected <- seq(min(d3$date), max(d3$date), by = "month")
  if (length(expected) != nrow(d3))
    warning("D3 has missing months: ", paste(format(setdiff(expected, d3$date)), collapse = ", "))
  if (nrow(d3) < 48) warning("D3 has only ", nrow(d3), " months; the guide needs >= 48")
  d3 <- d3 |> mutate(year = year(date), month = month(date))
  log$add("D3: parse dates/values, remove duplicate months", n0, nrow(d3),
          "Monthly series must have unique, complete months for ts()")
  d3
}

# =============================================================================
# Main flow
# =============================================================================

# ---- D1 and D2, joined --------------------------------------------------------------
gho_wide <- build_gho_panel(gho_indicators, c(D1_YEARS, D4_YEARS))
wdi      <- load_wdi()

d1_gho <- filter(gho_wide, year %in% D1_YEARS)
d4_gho <- filter(gho_wide, year %in% D4_YEARS)
j1 <- join_d2(d1_gho, wdi, "D1 + D2")
j4 <- join_d2(d4_gho, wdi, "D4 + D2")
write_csv(bind_rows(j1$check, j4$check), proc_path("join_check.csv"))
log$add("Join D1 with D2 (iso3 + year)", nrow(d1_gho), nrow(j1$data),
        "Left join keeps all D1 rows; unmatched rows are listed in join_check.csv")

d1 <- keep_valid_groups(j1$data, "D1")
d4 <- keep_valid_groups(j4$data, "D4")

# ---- missing values, derived variables, outliers -------------------------------------
m <- handle_missing(d1, d4, MAX_MISSING)
write_csv(m$na_report, proc_path("na_report.csv"))
stopifnot(all(c("gdp_pc", "health_exp_pc") %in% names(m$d1)))

cutoff <- median(m$d1$life_exp)
d1 <- add_derived(m$d1, cutoff)
d4 <- add_derived(m$d4, cutoff)

write_csv(iqr_outlier_report(d1, setdiff(m$keep_num, "population")),
          proc_path("outliers_report.csv"))
log$add("Flag IQR outliers (no rows removed)", nrow(d1), nrow(d1),
        "Extreme values are real countries; decide keep/cap/remove per variable in Part A")

# ---- save D1+D2 and D4+D2 -----------------------------------------------------------------
write_csv(d1, proc_path("analysis_data.csv"))
write_csv(d4, proc_path("validation_data.csv"))
saveRDS(list(cutoff = cutoff, impute_vals = m$impute_vals, dropped = m$dropped,
             d1_years = D1_YEARS, d4_years = D4_YEARS), proc_path("cutoffs.rds"))
message("D1: ", nrow(d1), " rows x ", ncol(d1), " cols | D4: ", nrow(d4), " rows")

# ---- D3 -------------------------------------------------------------------------------------------
if (file.exists(raw_path("d3_timeseries.csv"))) {
  write_csv(clean_d3(raw_path("d3_timeseries.csv")), proc_path("d3_clean.csv"))
} else {
  message("D3 not found at data/raw/d3_timeseries.csv - add it, then re-run this script.")
}

write_csv(log$get(), proc_path("cleaning_log.csv"))
print(log$get())

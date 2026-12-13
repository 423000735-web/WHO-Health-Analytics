# 00b_wide_to_long_d3.R -------------------------------------------------------
# Converts a WIDE monthly table (one row per year, one column per month, as PSA
# often publishes) into the long format the pipeline needs: columns `date`, `value`.
#
# Usage (from the project root):
#   Rscript scripts/00b_wide_to_long_d3.R data/raw/psa_download.csv Year
#                                          ^ your file                ^ name of the year column
# Output: data/raw/d3_timeseries.csv   (your original download is not changed)
suppressPackageStartupMessages({ library(tidyverse); library(lubridate) })
source(here::here("scripts", "helpers.R"))

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 1) stop("Usage: Rscript scripts/00b_wide_to_long_d3.R <input.csv> [year_column]")
input    <- args[1]
year_col <- if (length(args) >= 2) args[2] else "Year"

# Read everything as text first: month columns often mix numbers and strings like "1,234" or "*"
wide <- read_csv(input, col_types = cols(.default = col_character()))
if (!year_col %in% names(wide))
  stop("Column '", year_col, "' not found. Columns are: ", paste(names(wide), collapse = ", "))

# "Jan", "January", "1" ... -> 1..12 (anything else, e.g. "Annual", becomes NA and is dropped)
month_index <- function(x) {
  x <- str_trim(as.character(x))
  num <- suppressWarnings(as.integer(x))
  by_name <- match(str_to_title(substr(x, 1, 3)), month.abb)
  ifelse(!is.na(num) & num >= 1 & num <= 12, num, by_name)
}

long <- wide |>
  mutate(.year = as.integer(.data[[year_col]])) |>
  select(-all_of(year_col)) |>
  pivot_longer(-.year, names_to = "month_name", values_to = "value") |>
  mutate(month = month_index(month_name), value = parse_number(as.character(value)))

dropped_cols <- long |> filter(is.na(month)) |> distinct(month_name) |> pull(month_name)
if (length(dropped_cols)) message("Ignored non-month columns: ", paste(dropped_cols, collapse = ", "))

out <- long |>
  filter(!is.na(month), !is.na(.year)) |>
  transmute(date = make_date(.year, month, 1), value) |>
  arrange(date)

n_na <- sum(is.na(out$value))
if (n_na) message("Warning: ", n_na, " months have no numeric value (they stay as NA rows; ",
                  "the cleaning script will report gaps).")
write_csv(out, raw_path("d3_timeseries.csv"))
message("Wrote data/raw/d3_timeseries.csv: ", nrow(out), " months, ",
        format(min(out$date)), " to ", format(max(out$date)))

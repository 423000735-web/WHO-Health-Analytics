# run_all.R: rebuild everything from scratch (run from the project root / .Rproj)
#
# Before the first run, put your monthly D3 file at data/raw/d3_timeseries.csv.
# If it is a WIDE table (one row per year, one column per month), convert it first:
#   source("scripts/00b_wide_to_long_d3.R")  # or: Rscript scripts/00b_wide_to_long_d3.R <file> <year_col>

source("scripts/00_download_data.R")   # D1 + D2 into data/raw/ (skips files already downloaded)
source("scripts/01_cleaning.R")        # raw -> data/processed/
rmarkdown::render("report.Rmd")        # also saves model/forecast results for the dashboard
rmarkdown::render("dashboard.Rmd")

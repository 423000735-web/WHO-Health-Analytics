# PC25 Milestone 3: Industry Analytics & Predictive Dashboard (Health)

**Group:** TODO  |  **Members:** TODO  |  **Sector:** Health  |  **Decision-maker:** TODO

**Problem in one sentence:** TODO

## Datasets

| ID | Dataset | Publisher | Link |
|---|---|---|---|
| D1 | Country health indicators 2010-2019 | WHO Global Health Observatory | https://www.who.int/data/gho |
| D2 | Socioeconomic indicators | World Bank WDI | https://data.worldbank.org |
| D3 | TODO monthly Philippine series | TODO | TODO |
| D4 | Country health indicators 2000-2009 (validation) | WHO GHO | https://www.who.int/data/gho |

See `data/data_inventory.csv` and `data/data_dictionary.csv`.

## How to run

1. Open `pc25-m3-group.Rproj` in RStudio (or Posit Cloud).
2. Install packages once, in the Console (not in the .Rmd):
   ```r
   install.packages(c("tidyverse", "janitor", "knitr", "rmarkdown", "car", "lmtest",
                      "effectsize", "emmeans", "caret", "pROC", "forecast",
                      "flexdashboard", "plotly", "DT", "here", "httr", "jsonlite", "WDI"))
   ```
3. Put your monthly D3 file at `data/raw/d3_timeseries.csv` (columns `date`, `value`).
   If your download is a wide table (one column per month), convert it with:
   ```
   Rscript scripts/00b_wide_to_long_d3.R data/raw/your_download.csv Year
   ```
4. Run in order:
   ```
   Rscript scripts/00_download_data.R     # D1 + D2 into data/raw/ (needs internet; skips files already there)
   Rscript scripts/01_cleaning.R          # data/processed/
   Rscript -e "rmarkdown::render('report.Rmd')"      # also saves results for the dashboard
   Rscript -e "rmarkdown::render('dashboard.Rmd')"
   ```
   or just `source("run_all.R")` in R. To force a fresh download, set the environment
   variable `FORCE_DOWNLOAD=1`.

All settings (years, indicator codes, seed 2027) are in `scripts/00_config.R`.

## Repository layout

```
report.Rmd / report.html        final technical report
dashboard.Rmd / dashboard.html  executive dashboard (flexdashboard)
data/raw/                       original downloads, never edited
data/processed/                 cleaned and joined data, saved model results
scripts/                        00_config.R (settings), helpers.R (shared functions),
                                00_download_data.R, 00b_wide_to_long_d3.R, 01_cleaning.R
figures/  slides/
```

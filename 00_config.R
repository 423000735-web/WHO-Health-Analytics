# 00_config.R -----------------------------------------------------------------
# Central settings. Every script and the report source this file.
# Edit settings HERE, not inside the other scripts.
suppressPackageStartupMessages({ library(here); library(tibble) })

SEED        <- 2027
ALPHA       <- 0.05
D1_YEARS    <- 2010:2019   # D1 analysis panel (country-year rows, so >= 300 rows)
D4_YEARS    <- 2000:2009   # D4 validation panel: same structure, different period
MAX_MISSING <- 0.40        # drop a numeric column if more than 40% of D1 values are NA
DOWNLOAD_TIMEOUT <- 300    # seconds; the World Bank API can be slow
INCOME_LEVELS <- c("Low income", "Lower middle income", "Upper middle income", "High income")

# WHO GHO indicator codes -> short variable names.
# VERIFY every code at https://www.who.int/data/gho/data/indicators
# (a code that fails to download is logged and skipped, not fatal).
gho_indicators <- tribble(
  ~code,                          ~name,
  "WHOSIS_000001",                "life_exp",          # life expectancy at birth (years)
  "MDG_0000000007",               "u5_mortality",      # under-five mortality rate
  "WHS4_100",                     "mcv1_coverage",     # measles vaccine, 1st dose coverage (%)
  "WHS4_544",                     "dtp3_coverage",     # DTP3 coverage (%)
  "WSH_SANITATION_SAFELY_MANAGED","sanitation_safe",   # safely managed sanitation (%)
  "WSH_WATER_SAFELY_MANAGED",     "water_safe",        # safely managed drinking water (%)
  "GHED_CHEGDP_SHA2011",          "health_exp_gdp",    # current health expenditure (% of GDP)
  "UHC_INDEX_REPORTED",           "uhc_index",         # UHC service coverage index
  "SA_0000001688",                "alcohol_lpc",       # alcohol per capita (litres)
  "MDG_0000000025",               "skilled_birth",     # births with skilled attendant (%)
  "M_Est_tob_curr_std",           "tobacco_prev",      # current tobacco use (age-standardized %)
  "RS_198",                       "road_deaths",       # road traffic deaths per 100,000
  "WHS6_102",                     "hospital_beds"      # hospital beds per 10,000
)

# World Bank WDI indicators (D2): variable name = WDI code
wdi_indicators <- c(
  gdp_pc        = "NY.GDP.PCAP.CD",     # GDP per capita, current US$
  health_exp_pc = "SH.XPD.CHEX.PC.CD",  # health expenditure per capita, current US$
  urban_pct     = "SP.URB.TOTL.IN.ZS",  # urban population (% of total)
  population    = "SP.POP.TOTL",        # total population
  unemployment  = "SL.UEM.TOTL.ZS"      # unemployment (% of labour force, modelled)
)

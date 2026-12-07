# Coverage of intervals for the difference between two compositions' intercepts
# when one covariance is pooled across a small and a large composition.
# Run from the repository root. It runs in seconds and does not load the package.
# check-glmmTMB.R shows that the closed forms in helpers.R match glmmTMB.
library(dplyr)
source("dev/diagnostic_checks/simulation-studies/pooling-coverage/helpers.R")
output_directory <- "dev/diagnostic_checks/simulation-studies/report-data/pooling-coverage"

# 1. Settings. The large composition has 300 dyads and member SD 1. The small
#    composition's member SD is sd_ratio. Partner correlations are 0.3 in both.
large_dyads <- 300
correlation <- 0.3
datasets <- 20000
batch_size <- 1000
settings <- tidyr::crossing(
  sd_ratio = c(0.8, 1, 1.25, 1.5),
  small_dyads = c(15, 30, 60, 120, 300)
) |>
  mutate(setting = row_number(), seed = 20261207 + setting)

# 2. Fit both models to every dataset, in batches of datasets.
fits <- vector("list", nrow(settings))
for (setting in seq_len(nrow(settings))) {
  set.seed(settings$seed[setting])
  batches <- vector("list", datasets / batch_size)
  for (batch in seq_along(batches)) {
    small <- simulate_composition(settings$small_dyads[setting], batch_size,
      settings$sd_ratio[setting], correlation)
    large <- simulate_composition(large_dyads, batch_size, 1, correlation)
    batches[[batch]] <- fit_closed_form(small, large)
  }
  fits[[setting]] <- bind_rows(batches) |> mutate(setting = setting)
}

# 3. Summarise each setting. True intercepts are 0, so a 95% Wald interval covers
#    the true difference if it contains 0. Intervals use the pooled SE, the SE of
#    the model chosen by the comparison, the separate SE, or the larger of the two.
covers <- function(contrast, se) abs(contrast) <= qnorm(0.975) * se
summary <- bind_rows(fits) |>
  mutate(
    significant = p_value < 0.05,
    se_chosen = ifelse(significant, se_separate, se_pooled),
    se_larger = pmax(se_pooled, se_separate)
  ) |>
  summarise(
    comparison_significant = mean(significant),
    pooled = mean(covers(contrast, se_pooled)),
    pooled_if_not_significant = mean(covers(contrast[!significant], se_pooled[!significant])),
    chosen = mean(covers(contrast, se_chosen)),
    separate = mean(covers(contrast, se_separate)),
    larger = mean(covers(contrast, se_larger)),
    .by = setting
  ) |>
  left_join(settings, by = "setting") |>
  mutate(large_dyads = large_dyads, correlation = correlation, datasets = datasets) |>
  select(sd_ratio, small_dyads, large_dyads, correlation, datasets,
    comparison_significant:larger)

dir.create(output_directory, showWarnings = FALSE)
write.csv(summary, file.path(output_directory, "summary.csv"), row.names = FALSE)

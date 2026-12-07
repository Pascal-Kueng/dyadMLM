# Checks the closed forms in helpers.R against glmmTMB and compare_nested_models()
# on five datasets with 300 female-female and 30 male-male dyads. Male members'
# SD is 1.25 times larger. Run from the repository root.
devtools::load_all(quiet = TRUE)
library(dplyr)
source("dev/diagnostic_checks/simulation-studies/pooling-coverage/helpers.R")
output_directory <- "dev/diagnostic_checks/simulation-studies/report-data/pooling-coverage"

# Members' responses in long format from one dataset's dyad sums and differences.
member_responses <- function(composition, gender, first_dyad) {
  first_member <- as.vector(composition$sums + composition$differences) / 2
  second_member <- as.vector(composition$sums - composition$differences) / 2
  tibble(
    coupleID = rep(first_dyad + seq_along(first_member) - 1, each = 2),
    gender = gender,
    closeness = as.vector(rbind(first_member, second_member))
  )
}

# Estimate and SE of the male-male minus the female-female intercept.
intercept_difference <- function(model, male, female) {
  estimates <- glmmTMB::fixef(model)$cond
  covariance <- vcov(model)$cond
  c(estimate = unname(estimates[male] - estimates[female]),
    se = sqrt(covariance[male, male] + covariance[female, female] - 2 * covariance[male, female]))
}

set.seed(20261208)
checks <- vector("list", 5)
for (dataset in seq_along(checks)) {
  # 1. Simulate one dataset.
  small <- simulate_composition(30, 1, 1.25, 0.3)
  large <- simulate_composition(300, 1, 1, 0.3)
  dyads <- bind_rows(member_responses(large, "female", 1), member_responses(small, "male", 301)) |>
    mutate(personID = row_number())

  # 2. Fit the separate model and the pooled model. Both have one intercept per composition.
  separate_data <- prepare_dyad_data(dyads, dyad = coupleID, member = personID, role = gender,
    seed = dataset)
  separate_model <- glmmTMB::glmmTMB(
    closeness ~ 0 + .is_female_x_female + .is_male_x_male +
      us(0 + .is_female_x_female | coupleID) +
      us(0 + .member_contrast_female_x_female_arbitrary | coupleID) +
      us(0 + .is_male_x_male | coupleID) +
      us(0 + .member_contrast_male_x_male_arbitrary | coupleID),
    dispformula = ~ 0, family = gaussian(), data = separate_data)

  pooled_data <- prepare_dyad_data(dyads, dyad = coupleID, member = personID, role = gender,
    pool_compositions = list(same_sex = c("female-female", "male-male")), seed = dataset)
  pooled_model <- glmmTMB::glmmTMB(
    closeness ~ 0 + gender +
      us(0 + .is_exchangeable | coupleID) +
      us(0 + .member_contrast_arbitrary | coupleID),
    dispformula = ~ 0, family = gaussian(), data = pooled_data)

  # 3. Compare glmmTMB and compare_nested_models() with the closed forms.
  comparison <- compare_nested_models(pooled_model, separate_model)
  separate <- intercept_difference(separate_model, ".is_male_x_male", ".is_female_x_female")
  pooled <- intercept_difference(pooled_model, "gendermale", "genderfemale")
  closed_form <- fit_closed_form(small, large)
  checks[[dataset]] <- tibble(
    dataset = dataset,
    quantity = c("difference, separate model", "difference, pooled model",
      "SE, separate model", "SE, pooled model", "likelihood-ratio statistic"),
    glmmTMB = c(separate[["estimate"]], pooled[["estimate"]], separate[["se"]],
      pooled[["se"]], comparison$Chisq[2]),
    closed_form = c(closed_form$contrast, closed_form$contrast, closed_form$se_separate,
      closed_form$se_pooled, closed_form$likelihood_ratio)
  )
}

checks <- bind_rows(checks)
print(summarise(checks, largest_absolute_difference = max(abs(glmmTMB - closed_form)),
  .by = quantity))
dir.create(output_directory, showWarnings = FALSE)
write.csv(checks, file.path(output_directory, "glmmTMB-check.csv"), row.names = FALSE)

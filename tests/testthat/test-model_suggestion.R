prepare_suggestion_ild <- function(...) {
  return(prepare_dyad_data(
    dyads_ild,
    dyad = coupleID,
    member = personID,
    role = gender,
    time = diaryday,
    seed = 1,
    ...
  ))
}

expect_code <- function(code, line) {
  expect_match(code, line, fixed = TRUE)
}

test_that("One distinguishable composition gets two models that run and converge", {
  skip_if_not_installed("glmmTMB")
  diary_data <- prepare_suggestion_ild(
    predictors = provided_support,
    keep_compositions = "female-male"
  )
  code <- suggest_dyad_model(diary_data, closeness, "ar1")

  # The code is run as it is printed. The last two calls print their results.
  output <- capture.output(eval(parse(text = capture.output(print(code)))))

  expect_match(output, "model_distinguishable", fixed = TRUE, all = FALSE)
  for (model in list(model_distinguishable, model_exchangeable)) {
    expect_equal(model$fit$convergence, 0)
    expect_true(model$sdr$pdHess)
  }
  expect_code(code, "ar1(0 + factor(diaryday) | coupleID) +")
  expect_code(code, "ar1(0 + .member_contrast_arbitrary:factor(diaryday) | coupleID)")
})

test_that("One exchangeable composition gets one model without a comparison", {
  cross_data <- prepare_dyad_data(
    dyads_cross,
    dyad = coupleID,
    member = personID,
    predictors = provided_support,
    add_apim_gmc_predictors = TRUE,
    seed = 1
  )
  code <- suggest_dyad_model(cross_data, "closeness")

  expect_code(code, "closeness ~ 1 +")
  expect_code(code, "us(1 | coupleID) +\n    us(0 + .member_contrast_arbitrary | coupleID)")
  expect_code(code, "    .provided_support_gmc_partner +")
  expect_code(code, "recover_exchangeable_covariance(model_exchangeable, dyad = coupleID)")
  expect_no_match(code, ".provided_support_actor", fixed = TRUE)
  expect_no_match(code, "compare_nested_models", fixed = TRUE)
})

test_that("Several compositions get one model with separate terms", {
  code <- suggest_dyad_model(prepare_suggestion_ild(), closeness, "ou")

  expect_no_error(parse(text = code))
  expect_code(code, "us(0 + .is_male_x_male | coupleID:diaryday)")
  expect_code(code, "us(0 + .member_contrast_male_x_male_arbitrary | coupleID:diaryday)")
  expect_code(
    code,
    "us(0 + .is_female_x_male_female + .is_female_x_male_male | coupleID:diaryday)"
  )
  expect_code(
    code,
    "ou(0 + I(.is_female_x_male_female + .is_female_x_male_male):.dy_elapsed_time"
  )
})

test_that("ou() divides time by the average gap between occasions", {
  prompt_data <- dyads_ild |>
    dplyr::mutate(sent_at = as.POSIXct("2026-01-01", tz = "UTC") + 80000 * diaryday) |>
    prepare_dyad_data(
      dyad = coupleID, member = personID, role = gender, time = sent_at, seed = 1
    )

  code <- suggest_dyad_model(prompt_data, closeness, "ou")

  expect_code(code, "glmmTMB::numFactor(as.numeric(prompt_data$sent_at) / 80000)")
  grouped_data <- dplyr::group_by(prompt_data, coupleID)
  expect_no_error(suggest_dyad_model(grouped_data, closeness, "ou"))
  expect_error(
    withr::with_options(
      list(OutDec = ","),
      suggest_dyad_model(prompt_data, closeness, "ou")
    ),
    "doesn't work with decimal commas",
    fixed = TRUE
  )
})

test_that("Lagged outcomes are raw, and the outcome is never a predictor", {
  diary_data <- prepare_suggestion_ild(
    predictors = c(closeness, provided_support),
    lag1_predictors = closeness
  )
  code <- suggest_dyad_model(diary_data, closeness, "lagged_outcome")

  expect_code(code, ":.closeness_actor_lag1 +")
  expect_code(code, ":.closeness_partner_lag1 +")
  expect_no_match(code, ".closeness_cwp", fixed = TRUE)
  expect_no_match(code, ".closeness_actor +", fixed = TRUE)
  expect_code(code, "closeness at the previous occasion: actor and partner effects")
})

test_that("A predictor that both partners share has no partner effect", {
  diary_data <- dyads_ild |>
    dplyr::mutate(weekend = as.numeric(diaryday %% 7 >= 5)) |>
    # Centered values differ between partners if one of them misses a day.
    dplyr::filter(!(personID == min(personID) & diaryday == 1)) |>
    prepare_dyad_data(
      dyad = coupleID, member = personID, role = gender, time = diaryday,
      predictors = weekend, seed = 1
    )

  code <- suggest_dyad_model(diary_data, closeness)

  expect_code(code, ":.weekend_cwp_actor +")
  expect_code(code, "weekend: within-person effect (both partners have the same raw value")
  expect_no_match(code, "weekend_[a-z]+_partner")
})

test_that("Partners who report a predictor on different days keep the partner effect", {
  diary_data <- dyads_ild |>
    dplyr::mutate(
      age = dplyr::case_when(
        # One couple reports the same age on the same day.
        coupleID == 1 & diaryday == 2 ~ 40,
        coupleID != 1 & diaryday == (gender == "male") ~ 30 + personID %% 20
      )
    ) |>
    prepare_dyad_data(
      dyad = coupleID, member = personID, role = gender, time = diaryday,
      predictors = age, keep_compositions = "female-male", seed = 1
    )

  expect_code(suggest_dyad_model(diary_data, closeness), ":.age_cbp_partner +")
})

test_that("A predictor that never changes within a person has no within-person effect", {
  diary_data <- dyads_ild |>
    dplyr::mutate(age = 30.1 + personID %% 20) |>
    prepare_dyad_data(
      dyad = coupleID, member = personID, role = gender, time = diaryday,
      predictors = age, seed = 1
    )

  code <- suggest_dyad_model(diary_data, closeness)

  expect_code(code, ":.age_cbp_partner +")
  expect_no_match(code, "age_cwp")
})

test_that("Optional terms run when they are switched on", {
  skip_if_not_installed("glmmTMB")
  diary_data <- prepare_suggestion_ild(
    predictors = provided_support,
    keep_compositions = "female-male"
  )
  code <- unclass(suggest_dyad_model(diary_data, closeness))

  # One mean per occasion replaces the intercepts, and support gets random slopes.
  code <- sub("    .is_female +\n    .is_male +\n", "", code, fixed = TRUE)
  code <- gsub("# (\\S*factor\\(diaryday\\) \\+)", "\\1", code)
  code <- gsub("# (\\+ \\S*provided_support_cwp_actor)", "\\1", code)
  capture.output(suppressWarnings(eval(parse(text = code))))

  expect_length(glmmTMB::fixef(model_distinguishable)$cond, 2 * 14 + 8)
  expect_length(glmmTMB::fixef(model_exchangeable)$cond, 14 + 4)
  expect_false(anyNA(glmmTMB::fixef(model_distinguishable)$cond))
  expect_equal(nrow(glmmTMB::VarCorr(model_distinguishable)$cond$coupleID), 4)
})

test_that("Unusual column names get backticks", {
  cross_data <- dyads_cross |>
    dplyr::rename(`close-1` = closeness, `couple id` = coupleID) |>
    prepare_dyad_data(
      dyad = `couple id`, member = personID, role = gender, seed = 1
    )

  code <- suggest_dyad_model(cross_data, `close-1`)

  expect_no_error(parse(text = code))
  expect_code(code, "`close-1` ~ 0 +")
  expect_code(code, "| `couple id`)")
})

test_that("Data in a pipe are called prepared_data", {
  diary_data <- prepare_suggestion_ild()

  expect_code(suggest_dyad_model(diary_data, closeness), "data = diary_data,")
  expect_code(diary_data |> head(200) |> suggest_dyad_model(closeness), "data = prepared_data,")
  expect_code(suggest_dyad_model(head(diary_data, 200), closeness), "# Save your prepared data")
  # `%>%` passes the data as `.`.
  . <- diary_data
  expect_code(suggest_dyad_model(., closeness), "data = prepared_data,")
})

test_that("Data that would give a wrong model stop with an explanation", {
  diary_data <- prepare_suggestion_ild()
  expect_error(
    suggest_dyad_model(dyads_ild, closeness),
    "`data` must be the result of `prepare_dyad_data()`, with \"apim\"",
    fixed = TRUE
  )

  support_data <- prepare_suggestion_ild(predictors = provided_support)
  support_data$.provided_support_partner <- NULL
  expect_error(
    suggest_dyad_model(support_data, closeness),
    "`data` no longer has the prepared column(s) `.provided_support_partner`.",
    fixed = TRUE
  )

  text_data <- dyads_cross |>
    dplyr::mutate(group = rep(c("a", "b", "b"), length.out = dplyr::n())) |>
    prepare_dyad_data(
      dyad = coupleID, member = personID, role = gender, predictors = group, seed = 1
    )
  expect_error(
    suggest_dyad_model(text_data, closeness),
    "The predictor `group` must be numeric. Recode it",
    fixed = TRUE
  )
  expect_error(
    suggest_dyad_model(text_data, group),
    "The outcome `group` must be a numeric column of your original data.",
    fixed = TRUE
  )
  expect_error(
    suggest_dyad_model(diary_data, .is_male_x_male),
    "The outcome `.is_male_x_male` must be a numeric column of your original data.",
    fixed = TRUE
  )

  is_male_male <- diary_data$.composition == "male_x_male"
  few_days <- diary_data[!is_male_male | diary_data$diaryday <= 2, ]
  expect_error(
    suggest_dyad_model(few_days, closeness, "ar1"),
    "needs at least four occasions .* in each composition. One has 3."
  )

  expect_error(
    suggest_dyad_model(diary_data[0, ], closeness),
    "Each composition needs at least one dyad",
    fixed = TRUE
  )
  one_partner <- diary_data[!duplicated(diary_data$coupleID), ]
  expect_error(
    suggest_dyad_model(one_partner, closeness),
    "Each composition needs at least one dyad in which both partners have values",
    fixed = TRUE
  )
  before_and_after <- dyads_ild |>
    dplyr::filter(diaryday <= 1) |>
    prepare_dyad_data(
      dyad = coupleID, member = personID, role = gender, time = diaryday,
      predictors = closeness, lag1_predictors = closeness, seed = 1
    )
  expect_error(
    suggest_dyad_model(before_and_after, closeness, "lagged_outcome"),
    "Each role needs at least one person with values of the outcome and all predictors at two occasions.",
    fixed = TRUE
  )

  expect_error(
    suggest_dyad_model(diary_data, closeness, "lagged_outcome"),
    "needs lagged columns of `closeness`.",
    fixed = TRUE
  )

  uneven_data <- diary_data[diary_data$diaryday != 5, ]
  expect_error(
    suggest_dyad_model(uneven_data, closeness, "ar1"),
    "needs equally spaced occasions. The gaps",
    fixed = TRUE
  )

  factor_time <- dyads_ild |>
    dplyr::mutate(day = factor(diaryday)) |>
    prepare_dyad_data(
      dyad = coupleID, member = personID, role = gender, time = day, seed = 1
    )
  expect_error(
    suggest_dyad_model(factor_time, closeness, "ou"),
    "needs a numeric time or a date. Convert `day`",
    fixed = TRUE
  )

  no_contrast <- prepare_suggestion_ild(include_arbitrary_member_contrast = FALSE)
  expect_error(
    suggest_dyad_model(no_contrast, closeness),
    "include_arbitrary_member_contrast = TRUE",
    fixed = TRUE
  )
})

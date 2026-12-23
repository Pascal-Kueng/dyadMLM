# Diary data with all columns that the tests need. The contrast has a random
# sign per dyad, as in prepare_dyad_data().
block_sum_data <- function() {
  set.seed(228)
  data <- expand.grid(member = 1:2, day = 1:4, coupleID = seq_len(60))
  signs <- sample(c(-1, 1), 60, replace = TRUE)
  contrast <- signs[data$coupleID] * ifelse(data$member == 1, 1, -1)
  is_a <- data$coupleID <= 30

  data$personID <- paste(data$coupleID, data$member)
  data$couple_day <- paste(data$coupleID, data$day)
  data$day_f <- factor(data$day)
  data$x <- stats::rnorm(nrow(data))
  data$.member_contrast_arbitrary <- contrast
  data$.member_contrast_a_arbitrary <- contrast * is_a
  data$.member_contrast_b_arbitrary <- contrast * !is_a
  data$.is_a <- as.numeric(is_a)
  data$.is_b <- as.numeric(!is_a)

  effect <- function(ids, sd) {
    return(stats::rnorm(length(unique(ids)), sd = sd)[match(ids, unique(ids))])
  }
  data$outcome <- effect(data$coupleID, 1) + effect(data$personID, 0.8) +
    data$x * (effect(data$coupleID, 0.6) + effect(data$personID, 0.5)) +
    effect(data$couple_day, 0.7) + stats::rnorm(nrow(data), sd = 0.6)
  return(data)
}

# Fit random-effect terms in which D, D_a and D_b stand for the contrasts.
fit_block_sums <- function(terms, data, dispformula = ~0, ...) {
  terms <- gsub("\\bD\\b", ".member_contrast_arbitrary", terms)
  terms <- gsub("\\bD_([ab])\\b", ".member_contrast_\\1_arbitrary", terms)
  return(suppressWarnings(glmmTMB::glmmTMB(
    stats::as.formula(paste("outcome ~ 1 +", terms)),
    dispformula = dispformula,
    data = data,
    ...
  )))
}

# The covariance matrix of the two members on their first day, straight from the
# fitted random effects. It doesn't use any code of the package. `blocks` selects
# random-effect blocks by position.
fitted_covariance <- function(model, data, coupleID, blocks) {
  rows <- which(data$coupleID == coupleID & data$day == 1)
  design <- as.matrix(glmmTMB::getME(model, "Z")[rows, ])
  terms <- model$modelInfo$reTrms$cond
  covariances <- glmmTMB::VarCorr(model)$cond
  result <- matrix(0, 2L, 2L)
  last_column <- 0L
  for (i in seq_along(covariances)) {
    n_levels <- nlevels(terms$flist[[names(terms$cnms)[[i]]]])
    n_columns <- n_levels * length(terms$cnms[[i]])
    if (i %in% blocks) {
      block_design <- design[, last_column + seq_len(n_columns)]
      covariance <- matrix(covariances[[i]], length(terms$cnms[[i]]))
      result <- result +
        block_design %*% kronecker(diag(n_levels), covariance) %*% t(block_design)
    }
    last_column <- last_column + n_columns
  }
  return(unname(result))
}

# The covariance of the two members for given values of the terms.
result_covariance <- function(pair, values_1, values_2 = values_1) {
  design <- rbind(
    c(values_1, 0 * values_2),
    c(0 * values_1, values_2)
  )
  return(unname(design %*% pair$varcov %*% t(design)))
}

test_that("omitted terms and blocks give the fitted covariance and a warning", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  x <- data$x[data$coupleID == 1 & data$day == 1]
  same_day <- "+ us(1 | couple_day) + us(0 + D | couple_day)"
  cases <- list(
    list("us(1 + x | coupleID) + us(0 + D | coupleID)", 1:2, "x", character()),
    list("us(1 | coupleID) + us(0 + D + D:x | coupleID)", 1:2, character(), "x"),
    list("us(1 + x | coupleID)", 1L, c("(Intercept)", "x"), character()),
    list("us(0 + D + D:x | coupleID)", 1L, character(), c("(Intercept)", "x"))
  )

  for (case in cases) {
    model <- fit_block_sums(paste(case[[1L]], same_day), data)
    expect_warning(
      result <- suppressMessages(
        recover_exchangeable_covariance(model, dyad = coupleID)
      ),
      paste0(
        "so their correlation is ", if (length(case[[3L]]) > 0L) 1 else -1,
        ".\n\nIf this constraint was set on purpose, you can ignore this warning."
      ),
      fixed = TRUE
    )
    pair <- result$covariance_1
    expect_identical(pair$shared_only_terms, case[[3L]])
    expect_identical(pair$difference_only_terms, case[[4L]])
    expect_equal(
      result_covariance(pair, c(1, x[[1L]]), c(1, x[[2L]])),
      fitted_covariance(model, data, 1L, case[[2L]])
    )
  }
})

test_that("a missing shared block gives a warning, whatever else is there", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  first_day <- data[data$day == 1, ]
  models <- list(
    fit_block_sums("us(0 + D | coupleID)", first_day, dispformula = ~1),
    fit_block_sums("us(0 + D | coupleID) + us(1 | personID)", data),
    fit_block_sums("us(1 | coupleID) + us(0 + D | coupleID) + us(1 + x | personID)", data)
  )
  missing_terms <- c("(Intercept)", "(Intercept)", "x")
  for (i in seq_along(models)) {
    expect_warning(
      result <- recover_exchangeable_covariance(models[[i]], dyad = coupleID),
      paste0(
        "a random effect for `", missing_terms[[i]],
        "` that differs between the partners of a dyad, but it has no matching ",
        "random effect that both partners share. This means that the ",
        "correlation between the partners can only be zero or negative"
      ),
      fixed = TRUE
    )
    expect_identical(result$covariance_1$difference_only_terms, missing_terms[[i]])
  }

  # The residual makes the members differ, so nothing is missing here.
  model <- fit_block_sums("us(1 | coupleID)", first_day, dispformula = ~1)
  result <- expect_no_warning(
    recover_exchangeable_covariance(model, dyad = coupleID, data = first_day)
  )
  expect_identical(result$covariance_1$shared_only_terms, character())
})

test_that("a shared intercept and an independent difference slope stay separate", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  model <- fit_block_sums(
    "us(1 | coupleID) + us(0 + D:x | coupleID)", data, dispformula = ~1
  )
  result <- suppressMessages(suppressWarnings(
    recover_exchangeable_covariance(model, dyad = coupleID)
  ))
  expect_length(result, 2L)
  expect_identical(result$covariance_1$shared_only_terms, "(Intercept)")
  expect_identical(result$covariance_2$difference_only_terms, "x")
  x <- data$x[1:2]
  expect_equal(
    result_covariance(result$covariance_1, 1) +
      result_covariance(result$covariance_2, x[[1L]], x[[2L]]),
    fitted_covariance(model, data, 1L, 1:2)
  )
})

test_that("a split block and a person block give the same result as a pair", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  data$z <- stats::rnorm(nrow(data))
  x <- data$x[data$coupleID == 1 & data$day == 1]
  z <- data$z[data$coupleID == 1 & data$day == 1]

  # The slopes of x and z are uncorrelated. Both blocks have an intercept.
  split_model <- fit_block_sums(
    paste(
      "us(1 + x | coupleID) + us(1 + z | coupleID) +",
      "us(0 + D + D:x | coupleID) + us(0 + D + D:z | coupleID)"
    ),
    data,
    dispformula = ~1
  )
  split_result <- suppressWarnings(suppressMessages(
    recover_exchangeable_covariance(split_model, dyad = coupleID)
  ))
  expect_length(split_result, 1L)
  expect_equal(
    split_result$covariance_1$varcov["member_1: x", c("member_1: z", "member_2: z")],
    c(0, 0),
    ignore_attr = TRUE
  )
  expect_equal(
    result_covariance(
      split_result$covariance_1, c(1, x[[1L]], z[[1L]]), c(1, x[[2L]], z[[2L]])
    ),
    fitted_covariance(split_model, data, 1L, 1:4)
  )

  person_model <- fit_block_sums(
    "us(1 | coupleID) + us(1 | personID) + us(1 | couple_day)",
    data,
    dispformula = ~1
  )
  person_result <- expect_no_warning(recover_exchangeable_covariance(
    person_model,
    dyad = coupleID,
    data = data
  ))
  expect_equal(
    result_covariance(person_result$covariance_1, 1),
    fitted_covariance(person_model, data, 1L, 1:2)
  )
  # At the day level, the residual is each member's own variance.
  expect_equal(
    result_covariance(person_result$covariance_2, 1),
    fitted_covariance(person_model, data, 1L, 3L) +
      diag(stats::sigma(person_model)^2, 2L)
  )
  expect_match(person_result$covariance_1$member_blocks, "personID", fixed = TRUE)
  expect_identical(person_result$covariance_1$level, "coupleID")
  expect_identical(person_result$covariance_2$level, "couple_day")
})

test_that("blocks beyond the dyad are left out and named", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  # The partners of every fourth couple go to different schools.
  data$school <- data$coupleID %% 10
  moved <- data$coupleID %% 4 == 0 & data$member == 1
  data$school[moved] <- (data$school[moved] + 3) %% 10
  # The first person belongs to two dyads.
  data$shared_person <- data$personID
  data$shared_person[data$personID == "2 1"] <- "1 1"

  for (terms in c(
    "us(1 | coupleID) + us(0 + D | coupleID) + us(1 | school)",
    "us(1 | coupleID) + us(1 | school)"
  )) {
    model <- fit_block_sums(terms, data, dispformula = ~1)
    expect_message(
      result <- suppressWarnings(recover_exchangeable_covariance(
        model,
        dyad = coupleID,
        data = data
      )),
      "do not include `us(1 | school)`, because it does not seem",
      fixed = TRUE
    )
    n_blocks <- length(gregexpr("coupleID", terms, fixed = TRUE)[[1L]])
    expect_equal(
      result_covariance(result$covariance_1, 1),
      fitted_covariance(model, data, 1L, seq_len(n_blocks))
    )
  }

  model <- fit_block_sums(
    "us(1 | coupleID) + us(1 | shared_person)", data, dispformula = ~1
  )
  result <- suppressMessages(
    recover_exchangeable_covariance(model, dyad = coupleID, data = data)
  )
  expect_equal(
    result_covariance(result$covariance_1, 1),
    fitted_covariance(model, data, 1L, 1:2)
  )

  # A person-level slope without a dyad-level slope.
  model <- fit_block_sums(
    "us(1 | coupleID) + us(0 + D | coupleID) + us(0 + x | personID)",
    data,
    dispformula = ~1
  )
  expect_message(
    recover_exchangeable_covariance(model, dyad = coupleID),
    "do not include `us(0 + x | personID)`, because it does not seem",
    fixed = TRUE
  )
})

test_that("groups that join partners in some dyads only stop", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  data$household <- ifelse(data$.is_a == 1, data$coupleID, data$personID)
  model <- fit_block_sums(
    "us(1 | coupleID) + us(1 | household)", data, dispformula = ~1
  )
  expect_error(
    recover_exchangeable_covariance(model, dyad = coupleID, data = data),
    "In others, they never are (number of dyads: 30).",
    fixed = TRUE
  )

  # Per day, this can also be a missing common day, so it is a warning.
  data$household_day <- paste(data$household, data$day)
  model <- fit_block_sums("us(1 | household_day)", data, dispformula = ~1)
  expect_warning(
    recover_exchangeable_covariance(model, dyad = coupleID, data = data),
    "In others, they never are (number of dyads: 30).",
    fixed = TRUE
  )
})

test_that("a contrast must describe both members of a dyad", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  # Same-sex and mixed dyads, with a contrast per sex instead of per composition.
  is_woman <- data$.is_a == 1 | (data$coupleID > 50 & data$member == 1)
  data$diff_women <- data$.member_contrast_arbitrary * is_woman
  data$diff_men <- data$.member_contrast_arbitrary * !is_woman
  model <- fit_block_sums(
    "us(1 | coupleID) + us(0 + diff_women | coupleID) + us(0 + diff_men | coupleID)",
    data
  )
  expect_error(
    recover_exchangeable_covariance(
      model, dyad = coupleID, member = personID,
      member_contrast = c("diff_women", "diff_men"), data = data
    ),
    "Some dyads belong to more than one composition",
    fixed = TRUE
  )
})

test_that("a predictor whose name starts like an indicator is a slope", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  data$is_active <- as.numeric(data$x > 0)
  data <- prepare_dyad_data(
    data[c("coupleID", "personID", "day", "couple_day", "is_active", "outcome")],
    dyad = coupleID, member = personID, time = day, predictors = is_active,
    seed = 123
  )
  for (predictor in c(".is_active_actor", ".is_active_cwp_actor")) {
    model <- fit_block_sums(
      paste0(
        "us(0 + ", predictor, " | coupleID) + us(0 + D:", predictor,
        " | coupleID) + us(1 | couple_day)"
      ),
      data
    )
    result <- suppressWarnings(recover_exchangeable_covariance(model, coupleID))
    expect_length(result, 2L)
    variances <- unlist(glmmTMB::VarCorr(model)$cond)
    expect_identical(
      rownames(result$covariance_1$varcov), paste0("member_", 1:2, ": ", predictor)
    )
    expect_equal(
      unname(result$covariance_1$varcov[1L, ]),
      unname(c(sum(variances[1:2]), variances[[1L]] - variances[[2L]]))
    )
  }
})

test_that("each composition gets its own sum of blocks", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  model <- fit_block_sums(
    paste(
      "us(1 | coupleID) + us(0 + .is_a | coupleID) + us(0 + D_a | coupleID) +",
      "us(0 + D_b | coupleID) + us(0 + I(D_a + D_b) | couple_day)"
    ),
    data,
    dispformula = ~1
  )
  result <- suppressWarnings(suppressMessages(
    recover_exchangeable_covariance(model, dyad = coupleID)
  ))
  expect_identical(result$covariance_1$composition, "a")
  expect_equal(
    result_covariance(result$covariance_1, 1),
    fitted_covariance(model, data, 1L, 1:3)
  )
  expect_identical(result$covariance_2$composition, "b")
  expect_equal(
    result_covariance(result$covariance_2, 1),
    fitted_covariance(model, data, 60L, c(1L, 4L))
  )

  # Without a contrast for b, its dyads are not described.
  model <- fit_block_sums(
    "us(0 + .is_a | coupleID) + us(0 + D_a | coupleID) + us(0 + .is_b | coupleID)",
    data,
    dispformula = ~1
  )
  expect_message(
    result <- recover_exchangeable_covariance(model, dyad = coupleID),
    "The back-transformed result does not include 30 dyads",
    fixed = TRUE
  )
  expect_length(result, 1L)
  result <- suppressWarnings(suppressMessages(
    recover_exchangeable_covariance(model, dyad = coupleID, data = data)
  ))
  expect_equal(
    result_covariance(result$covariance_2, 1),
    fitted_covariance(model, data, 60L, 3L)
  )
})

test_that("compositions with a pooled difference block get their own names", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  # Split b, so that the shared block pools a and b1 but not b2.
  is_b2 <- data$coupleID > 45
  contrast <- data$.member_contrast_arbitrary
  data$.is_b1 <- data$.is_b * !is_b2
  data$.is_b2 <- data$.is_b * is_b2
  data$.member_contrast_b1_arbitrary <- contrast * data$.is_b1
  data$.member_contrast_b2_arbitrary <- contrast * data$.is_b2
  data$.member_contrast_arbitrary <- NULL
  data$.member_contrast_b_arbitrary <- NULL
  model <- fit_block_sums(
    paste(
      "us(0 + I(.is_a + .is_b1) | coupleID) + us(0 + .is_b2 | coupleID) +",
      "us(0 + I(D_a + .member_contrast_b1_arbitrary +",
      ".member_contrast_b2_arbitrary) | coupleID)"
    ),
    data
  )
  for (fitting_data in list(NULL, data)) {
    result <- recover_exchangeable_covariance(
      model, dyad = coupleID, data = fitting_data
    )
    expect_identical(result$covariance_1$composition, "a + b1")
    expect_identical(result$covariance_2$composition, "b2")
  }

  # Without `data`, the model only identifies the dyads with an additional block.
  model <- fit_block_sums(
    paste(
      "us(1 | coupleID) + us(0 + I(.is_a + .is_b1) | coupleID) +",
      "us(0 + I(D_a + .member_contrast_b1_arbitrary +",
      ".member_contrast_b2_arbitrary) | coupleID)"
    ),
    data
  )
  for (fitting_data in list(NULL, data)) {
    result <- recover_exchangeable_covariance(
      model, dyad = coupleID, data = fitting_data
    )
    expect_setequal(
      c(result$covariance_1$composition, result$covariance_2$composition),
      c("a + b1", if (is.null(fitting_data)) "" else "b2")
    )
  }
})

test_that("a composition that the model doesn't identify has no name", {
  skip_if_not_installed("glmmTMB")
  data <- prepare_dyad_data(
    dyads_cross, dyad = coupleID, member = personID, role = gender,
    model_types = "none", seed = 123,
    keep_compositions = c("male-male", "female-male")
  )
  model <- suppressWarnings(glmmTMB::glmmTMB(
    closeness ~ us(1 | coupleID) +
      us(0 + I(.is_female_x_male_female + .is_female_x_male_male) | coupleID) +
      us(0 + I(.member_contrast_male_x_male_arbitrary +
        .member_contrast_female_x_male_arbitrary) | coupleID),
    dispformula = ~0,
    data = data
  ))
  result <- recover_exchangeable_covariance(model, dyad = coupleID)
  names_without_data <- c(result$covariance_1$composition, result$covariance_2$composition)
  expect_true("" %in% names_without_data)
  expect_false("male_x_male + female_x_male" %in% names_without_data)

  result <- recover_exchangeable_covariance(model, dyad = coupleID, data = data)
  expect_setequal(
    c(result$covariance_1$composition, result$covariance_2$composition),
    c("male_x_male", "female_x_male")
  )
})

test_that("role slopes are left out", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  data$.is_b_first <- data$.is_b * (data$member == 1)
  data$.is_b_second <- data$.is_b * (data$member == 2)
  data$.member_contrast_b_arbitrary <- NULL
  data$.member_contrast_arbitrary <- NULL
  model <- fit_block_sums(
    paste(
      "us(0 + .is_a | coupleID) + us(0 + D_a | coupleID) +",
      "us(0 + .is_b_first + .is_b_second | coupleID) +",
      "us(0 + .is_b_first:x + .is_b_second:x | coupleID)"
    ),
    data
  )
  result <- suppressMessages(
    recover_exchangeable_covariance(model, dyad = coupleID, data = data)
  )
  expect_length(result, 1L)
  expect_identical(result$covariance_1$composition, "a")
})

test_that("generated factors work like the indicator columns", {
  skip_if_not_installed("glmmTMB")
  data <- prepare_dyad_data(
    dyads_cross,
    dyad = coupleID,
    member = personID,
    role = gender,
    model_types = "none",
    seed = 123
  )
  data$outcome <- data$closeness
  for (factor_name in c(".composition", ".composition_role")) {
    model <- fit_block_sums(
      paste(
        "diag(0 +", factor_name, "| coupleID) +",
        "us(0 + .member_contrast_female_x_female_arbitrary | coupleID) +",
        "us(0 + .member_contrast_male_x_male_arbitrary | coupleID)"
      ),
      data
    )
    result <- expect_no_warning(suppressMessages(
      recover_exchangeable_covariance(model, dyad = coupleID)
    ))
    # Female-male dyads have no contrast, so none of their terms may show up.
    expect_identical(
      vapply(result, `[[`, character(1L), "composition"),
      c(covariance_1 = "female_x_female", covariance_2 = "male_x_male")
    )
    for (i in 1:2) {
      dyad <- data$coupleID[data$.composition == result[[i]]$composition][[1L]]
      expect_equal(
        unname(result[[i]]$varcov),
        fitted_covariance(
          model, transform(data, day = 1), dyad, c(1L, i + 1L)
        )
      )
    }
  }
})

test_that("a composition factor can have slopes", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  data$type <- factor(ifelse(data$.is_a == 1, "a", "b"))
  model <- fit_block_sums(
    paste(
      "diag(0 + type + type:x | coupleID) + diag(0 + D_a + D_a:x | coupleID) +",
      "diag(0 + D_b + D_b:x | coupleID)"
    ),
    data,
    dispformula = ~1
  )
  result <- suppressMessages(
    recover_exchangeable_covariance(model, dyad = coupleID)
  )
  expect_length(result, 2L)
  for (i in 1:2) {
    dyad <- c(1L, 60L)[[i]]
    x <- data$x[data$coupleID == dyad & data$day == 1]
    expect_equal(
      result_covariance(result[[i]], c(1, x[[1L]]), c(1, x[[2L]])),
      fitted_covariance(model, data, dyad, c(1L, i + 1L))
    )
  }

  # A slope that only b has is no term of a, also with 0 at the first day.
  data$only_b <- data$.is_b
  data$time <- data$day - 1
  model <- fit_block_sums(
    "diag(0 + type + only_b:time | coupleID) + us(0 + D_a | coupleID)",
    data,
    dispformula = ~1
  )
  result <- expect_no_warning(suppressMessages(
    recover_exchangeable_covariance(model, dyad = coupleID)
  ))
  expect_equal(
    unname(result$covariance_1$varcov),
    fitted_covariance(model, data, 1L, 1:2)
  )
})

test_that("a logical column can select compositions", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  data$in_a <- data$.is_a == 1
  for (shared_block in c("us(0 + in_a | coupleID)", "diag(1 + in_a | coupleID)")) {
    model <- fit_block_sums(
      paste(shared_block, "+ us(0 + D_a | coupleID) + us(0 + D_b | coupleID)"),
      data,
      dispformula = ~1
    )
    result <- suppressMessages(
      recover_exchangeable_covariance(model, dyad = coupleID)
    )
    for (i in 1:2) {
      expect_equal(
        unname(result[[i]]$varcov),
        fitted_covariance(model, data, c(1L, 60L)[[i]], c(1L, i + 1L))
      )
    }
  }
})

test_that("a composition factor works in brms", {
  skip_if_not_installed("brms")

  data <- expand.grid(position = c(-1, 1), coupleID = seq_len(20))
  is_a <- data$coupleID <= 10
  data$type <- factor(ifelse(is_a, "a", "b"))
  data$.member_contrast_a_arbitrary <- data$position * is_a
  data$.member_contrast_b_arbitrary <- data$position * !is_a
  set.seed(456)
  data$outcome <- stats::rnorm(nrow(data))
  model <- brms::brm(
    outcome ~ 1 + (0 + type | coupleID) +
      (0 + .member_contrast_a_arbitrary | coupleID) +
      (0 + .member_contrast_b_arbitrary | coupleID),
    data = data,
    empty = TRUE
  )
  # Shared variances 1 and 2, difference variances 3 and 4.
  names <- unname(model$ranef$coef)
  sds <- sqrt(c(1, 2, 3, 4))
  covariance <- array(diag(sds^2), c(1L, 4L, 4L), list(NULL, names, names))
  testthat::local_mocked_bindings(
    VarCorr = function(...) {
      list(
        coupleID = list(
          sd = matrix(sds, nrow = 1L, dimnames = list(NULL, names)),
          cov = covariance
        ),
        residual__ = list(sd = matrix(1))
      )
    },
    .package = "brms"
  )
  # Both compositions share the residual variance, which is a part of their sums.
  expect_no_warning(
    result <- recover_exchangeable_covariance(model, dyad = coupleID)
  )
  expect_equal(unname(result$covariance_1$varcov), matrix(c(5, -2, -2, 5), 2L))
  expect_equal(unname(result$covariance_2$varcov), matrix(c(7, -2, -2, 7), 2L))
})

test_that("a missing partner does not make roles exchangeable", {
  skip_if_not_installed("glmmTMB")
  data <- prepare_dyad_data(
    dyads_cross,
    dyad = coupleID,
    member = personID,
    role = gender,
    model_types = "none",
    seed = 123
  )
  data$closeness[which(data$.is_female_x_male_male == 1)[[1L]]] <- NA
  role_blocks <- list(
    separate = "us(0 + .is_female_x_male_female + .is_female_x_male_male | coupleID)",
    summed = paste(
      "us(0 + I(.is_female_x_male_male + .is_female_x_male_female) | coupleID) +",
      "us(0 + .member_contrast_female_x_male_arbitrary | coupleID)"
    )
  )
  for (role_block in names(role_blocks)) {
    data$outcome <- data$closeness
    model <- fit_block_sums(
      paste(
        "us(0 + .is_female_x_female | coupleID) +",
        "us(0 + .member_contrast_female_x_female_arbitrary | coupleID) +",
        role_blocks[[role_block]]
      ),
      data
    )
    result <- suppressMessages(
      recover_exchangeable_covariance(model, dyad = coupleID)
    )
    # The male-male couples have no block.
    expected <- "female_x_female"
    if (role_block == "summed") {
      expected <- c(expected, "female_x_male")
    }
    expect_identical(
      vapply(result, `[[`, character(1L), "composition"),
      stats::setNames(expected, paste0("covariance_", seq_along(expected)))
    )
  }

})

test_that("role blocks are left out together with shared blocks", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  # Dyads of composition a have two roles.
  data$.is_a_first <- data$.is_a * (data$member == 1)
  data$.is_a_second <- data$.is_a * (data$member == 2)
  b_blocks <- "us(0 + .is_b | coupleID) + us(0 + D_b | coupleID)"
  roles <- "us(0 + .is_a_first + .is_a_second | coupleID)"

  model <- fit_block_sums(paste(b_blocks, "+", roles), data)
  expect_message(
    result <- expect_no_warning(
      recover_exchangeable_covariance(model, coupleID, data = data)
    ),
    "include `us(0 + .is_a_first + .is_a_second | coupleID)` (composition `a`),",
    fixed = TRUE
  )
  expect_identical(result$covariance_1$composition, "b")
  expect_length(result, 1L)

  model <- fit_block_sums(
    paste(b_blocks, "+", roles, "+ us(0 + .is_a | coupleID)"), data
  )
  # The warning names the blocks, so there is no message about them.
  expect_no_message(expect_warning(
    result <- recover_exchangeable_covariance(model, coupleID, data = data),
    "(composition `a`), because these random effects treat the members both",
    fixed = TRUE
  ))
  expect_length(result, 1L)
  expect_equal(
    unname(result$covariance_1$varcov), fitted_covariance(model, data, 60L, 1:2)
  )
})

test_that("own contrasts and indicators are named or recognized by value", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  data$my_diff_a <- data$.member_contrast_a_arbitrary
  data$my_diff_b <- -data$.member_contrast_b_arbitrary
  data$type <- factor(ifelse(data$.is_a == 1, "a", "b"))
  model <- fit_block_sums(
    paste(
      "diag(0 + type | coupleID) + us(0 + my_diff_a | coupleID) +",
      "us(0 + my_diff_b | coupleID)"
    ),
    data,
    dispformula = ~1
  )
  expect_error(
    recover_exchangeable_covariance(model, dyad = coupleID),
    "No member contrast was found",
    fixed = TRUE
  )
  result <- suppressMessages(recover_exchangeable_covariance(
    model,
    dyad = coupleID,
    member = personID,
    member_contrast = c("my_diff_a", "my_diff_b"),
    data = data
  ))
  expect_equal(
    result_covariance(result$covariance_1, 1),
    fitted_covariance(model, data, 1L, 1:2)
  )
  expect_equal(
    result_covariance(result$covariance_2, 1),
    fitted_covariance(model, data, 60L, c(1L, 3L))
  )

  # Without the contrast of b, its shared variance is not a term of a.
  result <- suppressMessages(recover_exchangeable_covariance(
    model, dyad = coupleID, member = personID,
    member_contrast = "my_diff_a", data = data
  ))
  expect_length(result, 1L)
  expect_equal(
    unname(result$covariance_1$varcov),
    fitted_covariance(model, data, 1L, 1:2)
  )
})

test_that("own contrasts can be named with or without quotes", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  data$my_diff_a <- data$.member_contrast_a_arbitrary
  data$my_diff_b <- data$.member_contrast_b_arbitrary
  data <- data[, !grepl("^\\.member_contrast", names(data))]
  model <- fit_block_sums(
    "us(1 | coupleID) + us(0 + I(my_diff_a + my_diff_b) | coupleID)",
    data,
    dispformula = ~1
  )
  recover <- function(contrast) {
    return(suppressMessages(recover_exchangeable_covariance(
      model, dyad = coupleID, member = personID,
      member_contrast = {{ contrast }}, data = data
    )))
  }
  expected <- recover(c("my_diff_a", "my_diff_b"))
  expect_identical(recover(c(my_diff_a, my_diff_b)), expected)
  my_names <- c("my_diff_a", "my_diff_b")
  expect_identical(recover(tidyselect::all_of(my_names)), expected)

  # The names in a sum don't need `data` if each dyad has one row per member.
  first_day <- data[data$day == 1, ]
  model <- fit_block_sums(
    "us(1 | coupleID) + us(0 + I(my_diff_a + my_diff_b) | coupleID)", first_day
  )
  expect_length(
    recover_exchangeable_covariance(
      model, dyad = coupleID, member_contrast = c(my_diff_a, my_diff_b)
    ),
    1L
  )

  # A name that doesn't exist, and a vector instead of a name.
  expect_error(
    recover_exchangeable_covariance(
      model, dyad = coupleID, member_contrast = my_dif
    ),
    "The function can't find the columns in `member_contrast`.",
    fixed = TRUE
  )
  expect_error(
    recover_exchangeable_covariance(
      model, dyad = coupleID, member_contrast = first_day$my_diff_a
    ),
    "The function can't find the columns in `member_contrast`.",
    fixed = TRUE
  )
})

test_that("a wrapper without `dyad` stops with a clear error", {
  skip_if_not_installed("glmmTMB")
  model <- fit_block_sums("us(1 | coupleID) + us(0 + D | coupleID)", block_sum_data())
  wrapper <- function(id) {
    return(recover_exchangeable_covariance(model, dyad = {{ id }}))
  }
  expect_error(wrapper(), "`dyad` is missing", fixed = TRUE)
  expect_length(suppressMessages(wrapper(coupleID)), 1L)
})

test_that("a wrapper without contrasts uses the generated ones in `data`", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  model <- fit_block_sums(
    "us(1 | coupleID) + us(1 | personID)", data, dispformula = ~1
  )
  # tidyselect recommends all_of() for names in a variable, once per session.
  withr::local_options(lifecycle_verbosity = "quiet")
  pass_value <- function(contrast = NULL) {
    return(recover_exchangeable_covariance(
      model, dyad = coupleID, member_contrast = contrast, data = data
    ))
  }
  pass_name <- function(contrast) {
    return(recover_exchangeable_covariance(
      model, dyad = coupleID, member_contrast = {{ contrast }}, data = data
    ))
  }
  expect_length(suppressMessages(pass_value()), 1L)
  expect_length(suppressMessages(pass_name()), 1L)
})

test_that("one own contrast can serve several compositions", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  data$my_diff <- -data$.member_contrast_arbitrary
  model <- fit_block_sums(
    paste(
      "us(0 + .is_a | coupleID) + us(0 + .is_b | coupleID) +",
      "us(0 + my_diff | coupleID)"
    ),
    data,
    dispformula = ~1
  )
  # The opposite sign of the generated contrasts in `data` doesn't matter.
  result <- suppressMessages(recover_exchangeable_covariance(
    model, dyad = coupleID, member = personID,
    member_contrast = my_diff, data = data
  ))
  expect_identical(result$covariance_1$composition, "a")
  expect_identical(result$covariance_2$composition, "b")
  expect_equal(
    result_covariance(result$covariance_2, 1),
    fitted_covariance(model, data, 60L, 2:3)
  )
})

test_that("wrong or unnamed contrasts stop", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  contrast <- data$.member_contrast_arbitrary
  data$role <- ifelse(data$member == 1, "a", "b")
  data$half <- contrast / 2
  data$x_d <- contrast * data$x
  data$sex <- ifelse(data$.is_a == 1, 1, contrast)
  same_day <- "+ us(1 | couple_day) + us(0 + D | couple_day)"

  # `role` differs between the members in the same way in every dyad, although
  # the generated contrast has a random sign.
  for (term in c("role", "half")) {
    model <- fit_block_sums(paste0("us(0 + ", term, " | coupleID)", same_day), data)
    expect_error(
      recover_exchangeable_covariance(model, dyad = coupleID),
      "tells the two members apart in the same way in every ",
      fixed = TRUE
    )
  }

  model <- fit_block_sums(
    paste("us(1 + x | coupleID) + us(0 + x_d | coupleID)", same_day), data
  )
  expect_error(
    recover_exchangeable_covariance(model, dyad = coupleID),
    "`x_d` and `x` differ only by a multiplication with the member contrast",
    fixed = TRUE
  )

  model <- fit_block_sums(
    "us(1 | coupleID) + us(0 + sex | coupleID) + us(1 | couple_day)", data
  )
  expect_error(
    recover_exchangeable_covariance(
      model, dyad = coupleID, member = personID,
      member_contrast = "sex", data = data
    ),
    "The member contrast is the same for both members",
    fixed = TRUE
  )

  # The two contrasts of a cancel each other out.
  model <- fit_block_sums(
    "us(1 | coupleID) + us(0 + D | coupleID) + us(0 + D:D_a | coupleID)", data
  )
  expect_error(
    recover_exchangeable_covariance(model, dyad = coupleID),
    "Use only one member contrast in each term",
    fixed = TRUE
  )

  data$opposite <- -contrast
  model <- fit_block_sums(
    "us(0 + D | coupleID) + us(0 + opposite | couple_day)", data
  )
  expect_error(
    recover_exchangeable_covariance(
      model, dyad = coupleID, member = personID,
      member_contrast = "opposite", data = data
    ),
    "The member contrasts contradict each other.",
    fixed = TRUE
  )

  model <- fit_block_sums("us(1 | coupleID) + us(0 + half | coupleID)", data)
  expect_error(
    recover_exchangeable_covariance(
      model, dyad = coupleID, member = personID,
      member_contrast = "half", data = data
    ),
    "`half` must be a numeric column that is 1 for one member of a dyad and -1 for the other",
    fixed = TRUE
  )
})

test_that("models without a member covariance for exchangeable dyads stop", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  expect_error(
    recover_exchangeable_covariance(list()),
    "`dyad` is missing",
    fixed = TRUE
  )

  model <- fit_block_sums("us(1 + D | coupleID)", data)
  expect_error(
    recover_exchangeable_covariance(model, dyad = coupleID),
    "combines shared random effects and random effects with the member contrast",
    fixed = TRUE
  )

  # `phase` in one block and an intercept in the other mean different things.
  data$phase <- factor(ifelse(data$day < 3, "early", "late"))
  model <- fit_block_sums("us(1 | coupleID) + us(0 + D:phase | coupleID)", data)
  expect_error(
    recover_exchangeable_covariance(model, dyad = coupleID),
    "describe the same thing in different ways",
    fixed = TRUE
  )

  # `phaseearly` is 1 and -1 in the shared block, but 1 and 0 in the difference block.
  stats::contrasts(data$phase) <- stats::contr.sum(2)
  colnames(attr(data$phase, "contrasts")) <- "early"
  model <- fit_block_sums(
    paste(
      "us(1 + phase | coupleID) + diag(0 + D:phase | coupleID) +",
      "us(0 + D | coupleID)"
    ),
    data
  )
  expect_error(
    recover_exchangeable_covariance(model, dyad = coupleID),
    "describe the same thing in different ways",
    fixed = TRUE
  )

  model <- glmmTMB::glmmTMB(outcome ~ x, data = data)
  expect_error(
    recover_exchangeable_covariance(model, dyad = coupleID, data = data),
    "The model has no random effects that this function can use.",
    fixed = TRUE
  )

  model <- fit_block_sums("us(1 | coupleID) + us(0 + D | coupleID)", data)
  expect_error(
    recover_exchangeable_covariance(model, dyad = personID, data = data),
    "found no random effect that groups the two members of a ",
    fixed = TRUE
  )
})

test_that("difference slopes are read in any order", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  for (slopes in c("D:day + D:I(day^2)", "day:D + I(day^2):D")) {
    model <- fit_block_sums(
      paste0("us(1 + day + I(day^2) | coupleID) + diag(0 + D + ", slopes, " | coupleID)"),
      data,
      dispformula = ~1
    )
    pair <- suppressWarnings(suppressMessages(
      recover_exchangeable_covariance(model, dyad = coupleID)
    ))$covariance_1
    expect_identical(pair$shared_only_terms, character())
    # Day 1 has the same value for all terms, so also compare the variance on
    # day 3 with the sum of the two blocks.
    expect_equal(
      result_covariance(pair, c(1, 1, 1)),
      fitted_covariance(model, data, 1L, 1:2)
    )
    covariances <- glmmTMB::VarCorr(model)$cond
    day_3 <- c(1, 3, 9)
    expect_equal(
      result_covariance(pair, day_3)[1L, 1L],
      sum(outer(day_3, day_3) * (covariances[[1L]] + covariances[[2L]]))
    )
  }
})

test_that("products inside `I()` with a contrast or an indicator stop", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  for (slope in c("I(D * x)", "I(D * x + 1)", "I(.is_a * x)", "D:I(.is_a * x)")) {
    model <- fit_block_sums(
      paste("us(1 + x | coupleID) + diag(0 + D +", slope, "| coupleID)"), data
    )
    expect_error(
      recover_exchangeable_covariance(model, dyad = coupleID),
      "as `contrast:day`, not as `I(contrast * day)`",
      fixed = TRUE
    )
  }
})

test_that("other calculations inside `I()` are terms of their own", {
  skip_if_not_installed("glmmTMB")
  # In a, I(pre + post * time) equals time.
  data <- block_sum_data()
  data$pre <- as.numeric(data$day == 1)
  data$post <- as.numeric(data$day >= ifelse(data$.is_a == 1, 2, 3))
  model <- fit_block_sums(
    paste(
      "diag(1 + day + I(pre + post * day) | coupleID) +",
      "diag(0 + D_a + D_a:day | coupleID) +",
      "diag(0 + D_b + D_b:day + D_b:I(pre + post * day) | coupleID)"
    ),
    data
  )
  result <- suppressMessages(suppressWarnings(
    recover_exchangeable_covariance(model, dyad = coupleID)
  ))
  expect_identical(result$covariance_1$shared_only_terms, "I(pre + post * day)")
  variances <- glmmTMB::VarCorr(model)$cond
  expect_equal(
    result$covariance_1$varcov["member_1: day", "member_2: day"],
    variances[[1L]][2L, 2L] - variances[[2L]][2L, 2L]
  )
})

test_that("a day that one composition lacks is no problem", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  data <- data[!(data$.is_b == 1 & data$day == 4), ]
  shared_blocks <- c(
    "ar1(0 + day_f | coupleID)",
    "ar1(0 + .is_a:day_f | coupleID) + ar1(0 + .is_b:day_f | coupleID)"
  )
  for (i in 1:2) {
    model <- fit_block_sums(
      paste(
        shared_blocks[[i]],
        "+ ar1(0 + D_a:day_f | coupleID) + ar1(0 + D_b:day_f | coupleID)"
      ),
      data
    )
    result <- suppressWarnings(suppressMessages(
      recover_exchangeable_covariance(model, dyad = coupleID)
    ))
    expect_length(result, 2L)
    expect_identical(result$covariance_2$shared_only_terms, character())
    # The result of b has its three days only.
    expect_equal(
      result_covariance(result$covariance_2, c(1, 0, 0)),
      fitted_covariance(model, data, 60L, c(i, i + 2L))
    )
  }
})

test_that("a day that only dyads without a contrast have is no term", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  data <- data[!(data$.is_a == 1 & data$day == 4), ]
  for (structure in c("ar1", "homdiag")) {
    model <- fit_block_sums(
      paste0(
        structure, "(0 + day_f | coupleID) + ",
        structure, "(0 + D_a:day_f | coupleID)"
      ),
      data
    )
    result <- suppressWarnings(suppressMessages(
      recover_exchangeable_covariance(model, dyad = coupleID)
    ))
    expect_length(result, 1L)
    expect_equal(
      result_covariance(result$covariance_1, c(1, 0, 0)),
      fitted_covariance(model, data, 1L, 1:2)
    )
  }
})

test_that("a day with a single row is no problem", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  contrast <- data$.member_contrast_arbitrary
  for (sign in c(-1, 1)) {
    lone_row <- which(data$day == 4 & contrast == sign)[[1L]]
    diary <- data[data$day < 4 | seq_len(nrow(data)) == lone_row, ]
    model <- fit_block_sums(
      "ar1(0 + day_f | coupleID) + ar1(0 + D:day_f | coupleID)", diary
    )
    result <- suppressWarnings(suppressMessages(
      recover_exchangeable_covariance(model, dyad = coupleID)
    ))
    expect_equal(
      result_covariance(result$covariance_1, c(1, 0, 0, 0)),
      fitted_covariance(model, diary, 1L, 1:2)
    )
  }
})

test_that("a composition can have one time point or one dyad only", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  # On their only day, `day` equals the intercept for the dyads of a.
  one_day <- data[data$.is_b == 1 | data$day == 1, ]
  # The members of the only dyad of a have different ages.
  data$age <- rep(stats::rnorm(120, 40, 5), each = 4)[
    match(data$personID, rep(unique(data$personID), each = 4))
  ]
  one_dyad <- data[data$.is_b == 1 | data$coupleID == 1, ]
  cases <- list(
    list("us(1 + day | coupleID)", one_day),
    list("us(1 | coupleID) + us(0 + age | coupleID)", one_dyad)
  )
  for (case in cases) {
    model <- fit_block_sums(
      paste(case[[1L]], "+ us(0 + D_a | coupleID) + us(0 + D_b | coupleID)"),
      case[[2L]],
      dispformula = ~1
    )
    result <- suppressWarnings(suppressMessages(
      recover_exchangeable_covariance(model, dyad = coupleID)
    ))
    expect_identical(result$covariance_1$composition, "a")
    expect_identical(result$covariance_2$composition, "b")
  }
})

test_that("different predictors with the same values stay different terms", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()

  # A holiday on the third day has the same values as the third AR(1) day.
  data$holiday <- as.numeric(data$day == 3)
  model <- fit_block_sums(
    paste(
      "us(1 + holiday | coupleID) + us(0 + D | coupleID) +",
      "ar1(0 + day_f | personID)"
    ),
    data
  )
  expect_message(
    expect_warning(
      result <- recover_exchangeable_covariance(model, dyad = coupleID),
      "a random effect for `holiday` that both partners of a dyad share",
      fixed = TRUE
    ),
    "do not include `ar1(0 + day_f | personID)`, because it does not seem",
    fixed = TRUE
  )
  expect_length(result, 1L)
  expect_identical(
    rownames(result$covariance_1$varcov)[1:2],
    c("member_1: (Intercept)", "member_1: holiday")
  )

  # In a, time is 0 or 1 and therefore equal to its square.
  data$time <- data$day - 1
  data <- data[!(data$.is_a == 1 & data$time > 1), ]
  model <- fit_block_sums(
    paste(
      "us(1 + time + I(time^2) | coupleID) +",
      "us(0 + D_a + D_a:time + D_a:I(time^2) | coupleID) +",
      "us(0 + D_b + D_b:time + D_b:I(time^2) | coupleID)"
    ),
    data
  )
  result <- suppressWarnings(
    recover_exchangeable_covariance(model, dyad = coupleID)
  )
  expect_length(result, 2L)
  for (pair in result) {
    expect_identical(pair$shared_only_terms, character())
    expect_identical(
      rownames(pair$varcov)[1:3],
      paste0("member_1: ", c("(Intercept)", "time", "I(time^2)"))
    )
  }
  expect_equal(
    result_covariance(result$covariance_1, c(1, 0, 0)),
    fitted_covariance(model, data, 1L, 1:3)
  )
})

test_that("an interaction stays its own term where it equals its main effect", {
  skip_if_not_installed("glmmTMB")
  # In a, `post` is 0 only at time 0, so time:post equals time.
  data <- block_sum_data()
  data$time <- data$day - 1
  data$post <- as.numeric(data$time >= ifelse(data$.is_a == 1, 1, 2))
  model <- fit_block_sums(
    paste(
      "diag(1 + time + time:post | coupleID) + diag(0 + D_a + D_a:time | coupleID) +",
      "diag(0 + D_b + D_b:time + D_b:time:post | coupleID)"
    ),
    data
  )
  result <- suppressMessages(suppressWarnings(
    recover_exchangeable_covariance(model, dyad = coupleID)
  ))
  expect_identical(result$covariance_1$shared_only_terms, "time:post")
  variances <- glmmTMB::VarCorr(model)$cond
  expect_equal(
    result$covariance_1$varcov["member_1: time", "member_2: time"],
    variances[[1L]][2L, 2L] - variances[[2L]][2L, 2L]
  )
})

test_that("indicator slopes match the other blocks in any order", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  data$own_a <- data$.is_a
  data$type <- ifelse(data$.is_a == 1, "a", "b")
  a_blocks <- "us(0 + D_a + D_a:x | coupleID) + us(1 + x | personID)"
  for (shared in c(
    "us(0 + .is_a + .is_a:x | coupleID)",
    "us(0 + own_a + own_a:x | coupleID)",
    "us(0 + type + type:x | coupleID)"
  )) {
    for (terms in c(
      paste(shared, "+", a_blocks),
      paste(a_blocks, "+", shared)
    )) {
      model <- fit_block_sums(terms, data)
      result <- suppressMessages(suppressWarnings(
        recover_exchangeable_covariance(model, dyad = coupleID)
      ))
      pair <- result$covariance_1
      expect_identical(
        rownames(pair$varcov)[1:2],
        c("member_1: (Intercept)", "member_1: x")
      )
      expect_identical(pair$shared_only_terms, character())
      expect_identical(pair$difference_only_terms, character())
      x <- data$x[1:2]
      expect_equal(
        result_covariance(pair, c(1, x[[1L]]), c(1, x[[2L]])),
        fitted_covariance(model, data, 1L, 1:3)
      )
    }
  }

  # Three spellings of one slope.
  model <- fit_block_sums(
    paste(
      "diag(0 + own_a + own_a:x | coupleID) + diag(0 + type + type:x | personID) +",
      "diag(0 + D_a + D_a:x | coupleID)"
    ),
    data
  )
  result <- suppressMessages(suppressWarnings(
    recover_exchangeable_covariance(model, dyad = coupleID)
  ))
  expect_length(result, 1L)
  expect_equal(dim(result$covariance_1$varcov), c(4L, 4L))
})

test_that("the residual variance is added once, or named", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  day_model <- fit_block_sums("us(1 | couple_day)", data, dispformula = ~1)
  result <- expect_no_message(
    recover_exchangeable_covariance(day_model, dyad = coupleID, data = data)
  )
  expect_equal(
    result_covariance(result$covariance_1, 1),
    fitted_covariance(day_model, data, 1L, 1L) +
      diag(stats::sigma(day_model)^2, 2L)
  )

  dyad_model <- fit_block_sums(
    "us(1 | coupleID) + us(0 + D | coupleID)", data, dispformula = ~1
  )
  expect_message(
    result <- recover_exchangeable_covariance(dyad_model, dyad = coupleID),
    "because the model has no random intercept for each dyad and measurement",
    fixed = TRUE
  )
  expect_equal(
    result_covariance(result$covariance_1, 1),
    fitted_covariance(dyad_model, data, 1L, 1:2)
  )

  # A second grouping joins different days of the partners.
  shifted_day <- (data$day + (data$member == 2)) %% 4
  data$other_day <- paste(data$coupleID, shifted_day)
  model <- suppressWarnings(fit_block_sums(
    "us(1 | couple_day) + us(1 | other_day)", data, dispformula = ~1
  ))
  expect_message(
    suppressWarnings(
      recover_exchangeable_covariance(model, dyad = coupleID, data = data)
    ),
    "several grouping variables: `couple_day`, `other_day`",
    fixed = TRUE
  )

  uneven_model <- fit_block_sums(
    "us(1 | couple_day) + us(0 + D | couple_day)", data, dispformula = ~.is_a
  )
  shared_model <- fit_block_sums("us(1 | couple_day)", data, dispformula = ~.is_a)
  expect_match(
    testthat::capture_warnings(
      recover_exchangeable_covariance(shared_model, dyad = coupleID, data = data)
    ),
    "the function can't add it when the model has `dispformula = ~.is_a`",
    fixed = TRUE,
    all = FALSE
  )
  # The residual variance would not be added to a slope of its own.
  slope_model <- fit_block_sums(
    "us(1 | couple_day) + us(0 + x | couple_day)", data, dispformula = ~.is_a
  )
  warnings <- testthat::capture_warnings(
    recover_exchangeable_covariance(slope_model, dyad = coupleID, data = data)
  )
  expect_identical(sum(grepl("the residual variance", warnings, fixed = TRUE)), 1L)
  # The two blocks can also take over a part of both residual variances. The
  # advice about the residual variance would contradict this warning.
  warnings <- testthat::capture_warnings(
    recover_exchangeable_covariance(uneven_model, dyad = coupleID, data = data)
  )
  expect_length(warnings, 1L)
  expect_match(
    warnings, "other values would fit the data equally well", fixed = TRUE
  )
})

test_that("brms draws are added up draw by draw", {
  skip_if_not_installed("brms")

  data <- expand.grid(position = c(-1, 1), coupleID = seq_len(20))
  data$coupleID <- factor(data$coupleID)
  data$.member_contrast_female_x_male_arbitrary <- data$position
  data$.is_female_x_male_female <- as.numeric(data$position == 1)
  data$.is_female_x_male_male <- as.numeric(data$position == -1)
  set.seed(456)
  data$outcome <- stats::rnorm(nrow(data))
  model <- brms::brm(
    outcome ~ 1 +
      (0 + I(.is_female_x_male_female + .is_female_x_male_male) | coupleID) +
      (0 + .member_contrast_female_x_male_arbitrary | coupleID),
    data = data,
    empty = TRUE
  )

  # Three draws of the shared, difference and residual variance.
  sd_draws <- matrix(
    sqrt(c(1, 4, 1, 0.5, 1, 2)),
    nrow = 3,
    dimnames = list(NULL, unname(model$ranef$coef))
  )
  recover <- function(posterior) {
    return(testthat::with_mocked_bindings(
      recover_exchangeable_covariance(
        model, dyad = coupleID, posterior = posterior
      ),
      VarCorr = function(...) {
        list(
          coupleID = list(sd = sd_draws),
          residual__ = list(sd = matrix(sqrt(c(0.25, 1, 1))))
        )
      },
      .package = "brms"
    ))
  }

  draws <- recover("draws")
  expect_equal(unname(draws$covariance_1$varcov[, 1L, 1L]), c(1.75, 6, 4))
  expect_equal(unname(draws$covariance_1$varcov[, 1L, 2L]), c(0.5, 3, -1))
  # Correlations are summarized over the draws, not taken from the mean.
  correlations <- c(0.5 / 1.75, 3 / 6, -1 / 4)
  means <- recover("mean")
  expect_equal(means$covariance_1$varcov[[1L, 2L]], mean(c(0.5, 3, -1)))
  expect_equal(means$covariance_1$sdcor[[1L, 2L]], mean(correlations))
  medians <- recover("median")
  expect_equal(medians$covariance_1$varcov[[1L, 1L]], 4)
  expect_equal(medians$covariance_1$sdcor[[1L, 2L]], 0.5 / 1.75)
})

test_that("a composition without the residual variance is named", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  data <- data[data$.is_b == 1 | data$day == 1, ]
  model <- fit_block_sums(
    paste(
      "us(0 + .is_a | coupleID) + us(0 + D_a | coupleID) +",
      "us(0 + .is_b | couple_day)"
    ),
    data,
    dispformula = ~1
  )
  expect_message(
    result <- suppressWarnings(
      recover_exchangeable_covariance(model, coupleID, data = data)
    ),
    "The result does not include the residual variance (composition `a`)",
    fixed = TRUE
  )
  expect_identical(result$covariance_1$member_blocks, character())
  expect_identical(result$covariance_2$member_blocks, "residual variance")
})

test_that("blocks with other covariance structures are added up", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  x <- data$x[data$coupleID == 1 & data$day == 1]
  structures <- c("diag", "cs", "toep", "rr")
  if (utils::packageVersion("glmmTMB") >= "1.1.12") {
    structures <- c(structures, "homcs", "homtoep")
  }
  for (structure in structures) {
    model <- fit_block_sums(
      paste0(
        structure, "(1 + x | coupleID) + ", structure, "(0 + D + D:x | coupleID)"
      ),
      data
    )
    result <- suppressWarnings(recover_exchangeable_covariance(model, coupleID))
    expect_equal(
      result_covariance(result$covariance_1, c(1, x[[1L]]), c(1, x[[2L]])),
      fitted_covariance(model, data, 1L, 1:2)
    )
  }

  model <- fit_block_sums("cs(1 + D | coupleID)", data)
  expect_error(
    recover_exchangeable_covariance(model, coupleID),
    "combines shared random effects and random effects with the member contrast",
    fixed = TRUE
  )
})

test_that("a pooled result does not hide a residual variance that is left out", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  model <- fit_block_sums(
    "us(1 | coupleID) + us(0 + I(D_a + D_b) | coupleID) + us(0 + .is_b | couple_day)",
    data,
    dispformula = ~1
  )
  expect_message(
    result <- recover_exchangeable_covariance(model, coupleID, data = data),
    "The result does not include the residual variance (composition `a`)",
    fixed = TRUE
  )
  expect_identical(result$covariance_1$composition, "a + b")
  expect_identical(result$covariance_2$member_blocks, "residual variance")
})

test_that("ou() processes give one matrix per composition", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  data$elapsed_time <- glmmTMB::numFactor(c(0, 1.5, 4, 9)[data$day])
  model <- fit_block_sums(
    paste(
      "ou(0 + .is_a:elapsed_time | coupleID) + ou(0 + D_a:elapsed_time | coupleID) +",
      "ou(0 + .is_b:elapsed_time | coupleID) + ou(0 + D_b:elapsed_time | coupleID)"
    ),
    data,
    dispformula = ~1
  )
  result <- suppressMessages(
    recover_exchangeable_covariance(model, coupleID, data = data)
  )
  covariances <- glmmTMB::VarCorr(model)$cond
  for (i in 1:2) {
    shared <- matrix(covariances[[2L * i - 1L]], 4L)
    difference <- matrix(covariances[[2L * i]], 4L)
    expect_identical(result[[i]]$composition, c("a", "b")[[i]])
    expect_identical(
      rownames(result[[i]]$varcov)[1:2],
      c("member_1: elapsed_time(0)", "member_1: elapsed_time(1.5)")
    )
    expect_equal(
      unname(result[[i]]$varcov),
      rbind(
        cbind(shared + difference, shared - difference),
        cbind(shared - difference, shared + difference)
      )
    )
  }
})

test_that("a brms residual with ar(), se() or mi(error) is not added", {
  skip_if_not_installed("brms")

  data <- expand.grid(position = c(-1, 1), day = 1:3, coupleID = seq_len(20))
  data$personID <- paste(data$coupleID, data$position)
  data$couple_day <- paste(data$coupleID, data$day)
  data$.member_contrast_arbitrary <- data$position
  data$error <- 1 + data$position / 2
  set.seed(456)
  data$outcome <- stats::rnorm(nrow(data))
  testthat::local_mocked_bindings(
    VarCorr = function(...) {
      list(
        couple_day = list(
          sd = matrix(1, dimnames = list(NULL, unname(model$ranef$coef)))
        ),
        residual__ = list(sd = matrix(1))
      )
    },
    .package = "brms"
  )
  measurement_error <- "known measurement errors, from `se()` or `mi()`"
  formulas <- list(
    outcome ~ 1 + (1 | couple_day) + ar(time = day, gr = personID),
    outcome | se(error, sigma = TRUE) ~ 1 + (1 | couple_day),
    outcome | mi(error) ~ 1 + (1 | couple_day)
  )
  obstacles <- c(
    "correlated residuals, such as `ar()` or `unstr()`",
    measurement_error,
    measurement_error
  )
  for (i in seq_along(formulas)) {
    model <- brms::brm(formulas[[i]], data = data, empty = TRUE)
    expect_warning(
      expect_warning(
        result <- recover_exchangeable_covariance(
          model, dyad = coupleID, data = data
        ),
        paste0("can't add it when the model has ", obstacles[[i]], ". "),
        fixed = TRUE
      ),
      "always get the same value for this random effect",
      fixed = TRUE
    )
    expect_equal(result$covariance_1$varcov[[1L, 1L]], 1)
  }
})

test_that("sums of own indicators and contrasts can have slopes", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  data$my_a <- data$.is_a
  data$my_b <- data$.is_b
  data$diff_a <- data$.member_contrast_a_arbitrary
  data$diff_b <- data$.member_contrast_b_arbitrary
  model <- fit_block_sums(
    paste(
      "us(0 + I(my_a + my_b) + I(my_a + my_b):x | coupleID) +",
      "us(0 + I(diff_a + diff_b) + I(diff_a + diff_b):x | coupleID)"
    ),
    data
  )
  result <- recover_exchangeable_covariance(
    model, dyad = coupleID, member = personID,
    member_contrast = c("diff_a", "diff_b"), data = data
  )
  expect_length(result, 1L)
  rows <- which(data$coupleID == 1L & data$day == 1)
  expect_equal(
    result_covariance(
      result$covariance_1, c(1, data$x[rows[[1L]]]), c(1, data$x[rows[[2L]]])
    ),
    fitted_covariance(model, data, 1L, 1:2)
  )
})

test_that("a contrast or role that hides in a slope stops", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  signs <- data$.member_contrast_a_arbitrary + data$.member_contrast_b_arbitrary
  data$my_diff <- -signs
  data$my_role <- as.numeric(signs == 1)
  formulas <- c(
    "ar1(0 + day_f | coupleID) + ar1(0 + my_diff:day_f | coupleID)",
    "us(1 + x + my_role:x | coupleID) + us(0 + D | coupleID)"
  )
  for (formula in formulas) {
    model <- fit_block_sums(formula, data)
    expect_error(
      recover_exchangeable_covariance(model, dyad = coupleID, data = data),
      "tells the two members apart in the same way in every ",
      fixed = TRUE
    )
  }
})

test_that("a sum-coded composition keeps its coefficient name", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  data$.composition <- factor(ifelse(data$.is_a == 1, "a", "b"))
  stats::contrasts(data$.composition) <- stats::contr.sum(2)
  data$phase <- factor(ifelse(data$day < 3, "early", "late"))
  model <- fit_block_sums(
    paste(
      "cs(0 + phase + .composition | coupleID) +",
      "cs(0 + phase + .composition | personID) + (1 | couple_day)"
    ),
    data
  )
  result <- suppressWarnings(
    recover_exchangeable_covariance(model, coupleID, data = data)
  )
  expect_identical(
    rownames(result$covariance_1$varcov)[[3L]], "member_1: .composition1"
  )
  expect_equal(
    result_covariance(result$covariance_1, c(1, 0, -1)),
    fitted_covariance(model, data, 60L, 1:2)
  )
})

test_that("the residual variance does not hide a term that is coded differently", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  data$phase <- factor(ifelse(data$day < 3, "early", "late"))
  model <- fit_block_sums(
    "us(1 | couple_day) + diag(0 + D:phase | couple_day)", data, dispformula = ~1
  )
  expect_error(
    recover_exchangeable_covariance(model, dyad = coupleID, data = data),
    "describe the same thing in different ways",
    fixed = TRUE
  )
})

test_that("a person ID that repeats in every dyad is left out", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  model <- fit_block_sums("(1 | coupleID) + (1 | member)", data)
  expect_message(
    expect_warning(
      result <- recover_exchangeable_covariance(
        model, dyad = coupleID, data = data
      ),
      "a random effect for `(Intercept)` that both partners of a dyad share",
      fixed = TRUE
    ),
    "do not include `us(1 | member)`, because",
    fixed = TRUE
  )
  expect_length(result$covariance_1$member_blocks, 0L)
})

test_that("a computed product that counts as a shared slope gives a hint", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  data$x_diff <- data$.member_contrast_arbitrary * data$x
  model <- fit_block_sums("(1 + x_diff | coupleID) + (0 + D | coupleID)", data)
  expect_warning(
    recover_exchangeable_covariance(model, dyad = coupleID),
    "If you calculated `x_diff` in the data as a predictor times the member",
    fixed = TRUE
  )
})

test_that("an own contrast must stay the same within persons", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  data$my_diff <- data$.member_contrast_arbitrary
  data$flips <- ifelse(data$day == 2, -1, 1) * data$my_diff
  data$gender <- ifelse(data$coupleID <= 30, 1, -1)
  recover <- function(contrast, ...) {
    model <- fit_block_sums(
      paste0("us(1 | coupleID) + us(0 + ", contrast, " | coupleID)"), data
    )
    return(recover_exchangeable_covariance(
      model, dyad = coupleID, member_contrast = tidyselect::all_of(contrast),
      data = data, ...
    ))
  }
  expect_error(
    recover("flips", member = personID),
    "changes within a person, for example in dyad `1` (dyads with this problem: 60)",
    fixed = TRUE
  )
  expect_error(
    recover("gender", member = personID),
    "for example in dyad `1` (dyads with this problem: 60)",
    fixed = TRUE
  )
  expect_error(recover("my_diff"), "`member = personID`", fixed = TRUE)

  # The contrasts from prepare_dyad_data() don't need `member`.
  expect_length(recover(".member_contrast_arbitrary"), 1L)

  # Cross-sectional data don't need `member`, and partners can be missing.
  data <- data[data$day == 1, ][-1L, ]
  expect_message(
    result <- recover("my_diff"),
    "Dyads with data from only one member: 1 of 60.",
    fixed = TRUE
  )
  expect_length(result, 1L)
  expect_error(
    recover("gender"),
    "for example in dyad `2` (dyads with this problem: 59)",
    fixed = TRUE
  )
})

test_that("two rows of the same member on one day stop", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  # A typo in the person column also changes the contrast made from it.
  data$label <- ifelse(data$member == 1, "A", "B")
  data$label[[2L]] <- "A"
  data$my_diff <- ifelse(data$label == "A", 1, -1)
  model <- fit_block_sums(
    "us(1 | couple_day) + us(0 + my_diff | couple_day)", data
  )
  expect_error(
    recover_exchangeable_covariance(
      model, dyad = coupleID, member = label, member_contrast = my_diff,
      data = data
    ),
    "Some groups of `couple_day` have two rows with the same member",
    fixed = TRUE
  )
})

test_that("a residual variance without a level says what to add", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  model <- fit_block_sums(
    "(1 | coupleID) + (0 + D | coupleID)", data, dispformula = ~1
  )
  expect_message(
    recover_exchangeable_covariance(model, dyad = coupleID),
    "no random intercept for each dyad and measurement, such as `(1 | coupleID:day)`",
    fixed = TRUE
  )
})

test_that("results that the data can't determine give a warning", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  data$time <- factor(data$day)
  data$half <- factor(data$day > 2)
  data$couple_half <- paste(data$coupleID, data$half)
  data$treatment <- data$coupleID %% 2
  data$year <- 2020 + data$day / 365
  find_warnings <- function(blocks, dispformula = ~1, data_used = data) {
    model <- fit_block_sums(blocks, data_used, dispformula = dispformula)
    warnings <- testthat::capture_warnings(suppressMessages(
      recover_exchangeable_covariance(model, dyad = coupleID, data = data_used)
    ))
    return(warnings[grepl("fit the data equally well", warnings)])
  }

  warnings <- find_warnings(
    "us(0 + time | coupleID) + us(1 | coupleID) + us(0 + D | coupleID)", ~0
  )
  expect_length(warnings, 1L)
  expect_match(
    warnings, "`covariance_1` and `covariance_2`: The data can't determine all of",
    fixed = TRUE
  )
  expect_match(
    warnings, "`us(0 + time | coupleID)`, `us(1 | coupleID)`.", fixed = TRUE
  )
  # The advice to add a random effect for each day would not help here.
  model <- fit_block_sums(
    "us(0 + time | coupleID) + us(1 | coupleID) + us(0 + D | coupleID)", data
  )
  expect_length(testthat::capture_warnings(
    recover_exchangeable_covariance(model, dyad = coupleID)
  ), 1L)

  undetermined <- c(
    # An intercept for each day.
    "us(0 + time | coupleID) + us(1 | coupleID:day) + us(0 + D | coupleID:day)",
    # A slope next to the intercept, and next to the days.
    "us(0 + time | coupleID) + us(1 + x | coupleID) + us(0 + D + D:x | coupleID)",
    "us(0 + time + x | coupleID) + us(1 | coupleID) + us(0 + D + D:x | coupleID)",
    # An intercept for the days before and after the middle.
    "us(0 + time | coupleID) + us(1 | couple_half) + us(0 + D | couple_half)",
    # The variance of each day, next to an intercept for each day.
    "diag(0 + time | coupleID) + us(1 | coupleID:day) + us(0 + D | coupleID:day)",
    # Two time points have only one correlation.
    "ar1(0 + half | coupleID) + us(1 | coupleID) + us(0 + D | coupleID)",
    # The days of each person.
    "us(1 | coupleID) + us(1 | personID) + us(0 + time | personID)",
    "us(1 | coupleID) + us(0 + D | coupleID) + us(0 + time | personID)",
    # The slope of a treatment that all rows of a couple have.
    "us(1 + treatment | coupleID) + us(0 + D + D:treatment | coupleID)"
  )
  for (blocks in undetermined) {
    expect_length(find_warnings(blocks), 1L)
  }

  # Nothing is left for the residual variance.
  days <- "us(0 + time | coupleID) + us(0 + D:time | coupleID)"
  expect_match(find_warnings(days), "set `dispformula = ~ 0`", fixed = TRUE)
  expect_length(find_warnings(days, ~0), 0L)
  # The same with two waves and a residual variance for each of them.
  waves <- data[data$day <= 2, ]
  waves$post <- waves$day - 1
  change <- "us(1 + post | coupleID) + us(0 + D + D:post | coupleID)"
  expect_length(find_warnings(change, ~post, waves), 1L)
  expect_length(find_warnings(change, ~ post + treatment, waves), 1L)
  expect_length(find_warnings(change, ~0, waves), 0L)
  data$post <- as.numeric(data$day > 2)
  expect_length(find_warnings(change, ~post), 0L)
  # toep() for three times plus an intercept has two solutions with the same fit.
  three_days <- data[data$day <= 3, ]
  three_days$time <- factor(three_days$day)
  toeplitz <- "toep(0 + time | coupleID) + toep(0 + D:time | coupleID)"
  intercepts <- "us(1 | coupleID) + us(0 + D | coupleID)"
  expect_length(
    find_warnings(paste(toeplitz, "+", intercepts), ~0, three_days), 1L
  )
  expect_length(find_warnings(toeplitz, ~0, three_days), 0L)
  expect_length(find_warnings(toeplitz, ~1, three_days), 0L)

  determined <- c(
    "ar1(0 + time | coupleID) + us(1 | coupleID) + us(0 + D | coupleID)",
    "cs(0 + time | coupleID) + us(1 | coupleID) + us(0 + D | coupleID)",
    "diag(0 + time | coupleID) + us(1 | coupleID) + us(0 + D | coupleID)",
    "us(1 + x | coupleID) + us(0 + D + D:x | coupleID) + us(1 | coupleID:day)",
    "us(1 | coupleID) + us(0 + time | personID)",
    # The values of a year hardly differ.
    "us(1 + year | coupleID) + us(0 + D + D:year | coupleID)",
    # The residual variance is a part of both blocks of a day, but the result is
    # their sum.
    "us(1 | coupleID) + us(1 | coupleID:day) + us(0 + D | coupleID:day)"
  )
  for (blocks in determined) {
    expect_length(find_warnings(blocks), 0L)
  }
})

test_that("the message says which dyads a left-out block concerns", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  # Only the first composition has a dyad slope that the person slope joins.
  data$first <- data$.is_a
  data$first_contrast <- data$.member_contrast_a_arbitrary
  data$.is_a <- data$.is_b <- NULL
  data$.member_contrast_a_arbitrary <- data$.member_contrast_b_arbitrary <- NULL
  model <- fit_block_sums(
    paste(
      "us(1 | coupleID) + us(0 + D | coupleID) + us(0 + first:x | coupleID) +",
      "us(0 + first_contrast:x | coupleID) + us(0 + x | personID)"
    ),
    data
  )
  messages <- testthat::capture_messages(suppressWarnings(
    recover_exchangeable_covariance(
      model, dyad = coupleID, member = personID,
      member_contrast = "first_contrast", data = data
    )
  ))
  expect_match(
    messages, "do not include `us(0 + x | personID)` (for 30 dyads), because",
    fixed = TRUE
  )
})

test_that("correlations that the model fixes are marked", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()

  # The intercept has both parts, x is only shared, and the two are unrelated.
  model <- fit_block_sums(
    "us(1 | coupleID) + us(0 + x | coupleID) + us(0 + D | coupleID)", data
  )
  result <- suppressWarnings(recover_exchangeable_covariance(model, coupleID))
  expect_length(result, 2L)
  expect_false(any(result$covariance_1$is_fixed))
  expect_identical(
    unname(result$covariance_2$is_fixed), !diag(TRUE, 2L)
  )

  # diag() has no correlation between the terms, but between the partners.
  model <- fit_block_sums(
    "diag(1 + x | coupleID) + diag(0 + D + D:x | coupleID)", data
  )
  result <- suppressWarnings(recover_exchangeable_covariance(model, coupleID))
  is_fixed <- unname(result$covariance_1$is_fixed)
  expect_identical(is_fixed, outer(1:4, 1:4, function(i, j) (i + j) %% 2 == 1))
  expect_true(all(result$covariance_1$sdcor[is_fixed] == 0))

  # A slope of each person is related within a member, not between the partners.
  model <- fit_block_sums(
    "us(1 | coupleID) + us(1 + x | personID)", data, dispformula = ~1
  )
  result <- suppressWarnings(suppressMessages(
    recover_exchangeable_covariance(model, coupleID, data = data)
  ))
  expected <- matrix(FALSE, 4L, 4L)
  expected[1:2, 3:4] <- c(FALSE, TRUE, TRUE, TRUE)
  expected[3:4, 1:2] <- c(FALSE, TRUE, TRUE, TRUE)
  expect_identical(unname(result$covariance_1$is_fixed), expected)

  # Both tables mark the same cells, each with its own explanation.
  count_marks <- function(printed) {
    return(sum(lengths(regmatches(printed, gregexpr("0\\.000\\*", printed)))))
  }
  covariances <- capture.output(print(result, "varcov"))
  correlations <- capture.output(print(result, "sdcor"))
  expect_equal(count_marks(covariances), 6L)
  expect_equal(count_marks(correlations), 6L)
  expect_true(paste(
    "* fixed by the model to be equal to the variance (or minus the variance),",
    "or zero"
  ) %in% covariances)
  expect_true("* fixed by the model, not estimated" %in% correlations)

  # An estimated correlation of 1 is not marked.
  model <- fit_block_sums("us(1 | coupleID) + us(0 + D | coupleID)", data)
  result <- suppressWarnings(recover_exchangeable_covariance(model, coupleID))
  result$covariance_1$sdcor[1:2, 2:1] <- 1
  expect_false(any(grepl("1.000*", capture.output(print(result)), fixed = TRUE)))
})

test_that("factor() and as.factor() work in shared and difference blocks", {
  skip_if_not_installed("glmmTMB")
  data <- block_sum_data()
  for (day in c("factor(day)", "as.factor(day)")) {
    model <- fit_block_sums(
      paste0("us(0 + ", day, " | coupleID) + us(0 + D:", day, " | coupleID)"),
      data
    )
    result <- suppressWarnings(recover_exchangeable_covariance(model, coupleID))
    expect_length(result, 1L)
    fitted <- glmmTMB::VarCorr(model)$cond
    first_member <- 1:4
    expect_equal(
      unname(result$covariance_1$varcov[first_member, first_member]),
      unname(fitted[[1L]] + fitted[[2L]]), ignore_attr = TRUE
    )
    expect_equal(
      unname(result$covariance_1$varcov[first_member, first_member + 4L]),
      unname(fitted[[1L]] - fitted[[2L]]), ignore_attr = TRUE
    )
  }
})

test_that("predictors of `sigma` in brms can make a result arbitrary", {
  skip_if_not_installed("brms")
  data <- expand.grid(position = c(-1, 1), day = 1:2, coupleID = seq_len(20))
  data$personID <- paste(data$coupleID, data$position)
  data$couple_day <- paste(data$coupleID, data$day)
  data$phase <- factor(ifelse(data$day == 1, "pre", "post"))
  data$.member_contrast_arbitrary <- data$position
  data$outcome <- 0
  testthat::local_mocked_bindings(
    VarCorr = function(...) {
      return(list(couple_day = list(
        sd = matrix(
          1, 1L, nrow(model$ranef), dimnames = list(NULL, model$ranef$coef)
        )
      )))
    },
    posterior_epred = function(...) {
      return(matrix(ifelse(data$day == 1, 1.5, 1), nrow = 1L))
    },
    .package = "brms"
  )
  find_warnings <- function(formula) {
    model <<- brms::brm(
      brms::bf(formula, sigma ~ phase), data = data, empty = TRUE
    )
    return(testthat::capture_warnings(
      recover_exchangeable_covariance(model, dyad = coupleID, data = data)
    ))
  }
  model <- NULL

  # Each phase has a shared, a difference, and a residual variance.
  warnings <- find_warnings(
    outcome ~ 1 + (0 + phase || couple_day) +
      (0 + .member_contrast_arbitrary:phase || couple_day)
  )
  expect_length(warnings, 1L)
  expect_match(
    warnings, "other values would fit the data equally well", fixed = TRUE
  )

  # The covariance between the partners determines a shared intercept.
  warnings <- find_warnings(outcome ~ 1 + (1 | couple_day))
  expect_false(any(grepl("equally well", warnings, fixed = TRUE)))
  expect_match(
    warnings, "a formula or value for `sigma`", fixed = TRUE, all = FALSE
  )
})

# Diary data with yes/no and ordinal answers.
answer_data <- function() {
  data <- block_sum_data()
  set.seed(229)
  latent <- as.vector(scale(data$outcome)) + stats::rlogis(nrow(data))
  data$answer <- as.numeric(latent > 0)
  data$rating <- cut(latent, c(-Inf, -1, 1, Inf), ordered_result = TRUE)
  data$n_yes <- stats::rbinom(nrow(data), 5, stats::plogis(data$outcome))
  return(data)
}

# The warnings of a binary or ordinal model. D, D_a and D_b stand for contrasts.
find_answer_warnings <- function(
  blocks,
  data,
  outcome = "answer",
  family = stats::binomial()
) {
  blocks <- gsub("\\bD\\b", ".member_contrast_arbitrary", blocks)
  blocks <- gsub("\\bD_([ab])\\b", ".member_contrast_\\1_arbitrary", blocks)
  model <- suppressWarnings(glmmTMB::glmmTMB(
    stats::as.formula(paste(outcome, "~ x +", blocks)),
    data = data, family = family
  ))
  return(testthat::capture_warnings(suppressMessages(
    recover_exchangeable_covariance(model, dyad = coupleID, data = data)
  )))
}

test_that("random effects for every yes/no answer give a warning", {
  skip_if_not_installed("glmmTMB")
  data <- answer_data()
  first_day <- data[data$day == 1, ]
  couple <- "us(1 | coupleID) + us(0 + D | coupleID)"
  day <- "us(1 | couple_day) + us(0 + D | couple_day)"
  unclear <- "Each row has only one yes/no or ordinal answer. This is not enough"

  # The new warning also replaces the one about a singular fit.
  warnings <- find_answer_warnings(couple, first_day)
  expect_length(warnings, 1L)
  expect_match(warnings, "`covariance_1`: Each row has only one yes/no", fixed = TRUE)
  expect_match(
    warnings,
    "as the model does with `us(1 | coupleID)`, `us(0 + .member_contrast_arbitrary | coupleID)`.",
    fixed = TRUE
  )
  expect_match(
    find_answer_warnings(couple, first_day, "cbind(answer, 1 - answer)"),
    unclear,
    fixed = TRUE
  )
  # Only the answers of a day have no size of their own. Some are missing.
  warnings <- find_answer_warnings(paste(couple, "+", day), data[-(1:9 * 7), ])
  warnings <- warnings[grepl(unclear, warnings, fixed = TRUE)]
  expect_length(warnings, 1L)
  expect_match(warnings, "`covariance_2`: Each row has only one", fixed = TRUE)
  # A random effect for each person also describes every answer.
  expect_match(
    find_answer_warnings("us(1 | coupleID) + us(1 | personID)", first_day),
    "as the model does with `us(1 | coupleID)`, `us(1 | personID)`.",
    fixed = TRUE
  )

  determined <- c(
    couple,
    paste(couple, "+ us(1 | couple_day)"),
    "us(1 + x | coupleID) + us(0 + D + D:x | coupleID)"
  )
  for (blocks in determined) {
    warnings <- find_answer_warnings(blocks, data)
    expect_false(any(grepl(unclear, warnings, fixed = TRUE)))
  }
  # Several trials per row determine the variances.
  warnings <- find_answer_warnings(couple, first_day, "cbind(n_yes, 5 - n_yes)")
  expect_false(any(grepl(unclear, warnings, fixed = TRUE)))
})

test_that("only compositions with both blocks for an answer are named", {
  skip_if_not_installed("glmmTMB")
  data <- answer_data()
  data <- data[data$day == 1, ]
  data$.member_contrast_arbitrary <- NULL

  warnings <- find_answer_warnings(
    paste(
      "us(0 + .is_a | coupleID) + us(0 + D_a | coupleID) +",
      "us(0 + .is_b | coupleID)"
    ),
    data
  )
  is_unclear <- grepl("Each row has only one yes/no", warnings, fixed = TRUE)
  expect_identical(sum(is_unclear), 1L)
  expect_match(
    warnings[is_unclear],
    "as the model does with `us(0 + .is_a | coupleID)`, `us(0 + .member_contrast_a_arbitrary | coupleID)`.",
    fixed = TRUE
  )
})

test_that("a single block for the answers gets no advice to add the other", {
  skip_if_not_installed("glmmTMB")
  data <- answer_data()
  first_day <- data[data$day == 1, ]

  shared <- find_answer_warnings("us(1 | coupleID)", first_day)
  expect_match(shared, "this is the usual choice here", fixed = TRUE, all = FALSE)
  expect_false(any(grepl("add a separate random effect", shared, fixed = TRUE)))
  difference <- find_answer_warnings("us(0 + D | coupleID)", first_day)
  expect_match(difference, "Do not use both", fixed = TRUE, all = FALSE)
  # Only the warning about the intercept says so, not the one about the slope.
  mixed <- find_answer_warnings(
    "diag(0 + x + day | coupleID) + diag(0 + D + D:x | coupleID)",
    transform(first_day, day = stats::rnorm(nrow(first_day)))
  )
  expect_identical(sum(grepl("Do not use both", mixed, fixed = TRUE)), 1L)
  expect_false(any(grepl("the usual choice here", mixed, fixed = TRUE)))

  # Several answers per person can show both.
  shared <- find_answer_warnings("us(1 | coupleID)", data)
  expect_match(shared, "add a separate random effect", fixed = TRUE)
  expect_match(
    shared, "if enough people have several yes/no or ordinal answers", fixed = TRUE
  )
})

test_that("random effects for every ordinal answer give a warning", {
  skip_if_not_installed("glmmTMB")
  skip_if_not("ordinal" %in% getNamespaceExports("glmmTMB"))
  data <- answer_data()
  warnings <- find_answer_warnings(
    "us(1 | coupleID) + us(0 + D | coupleID)", data[data$day == 1, ],
    "rating", glmmTMB::ordinal()
  )
  expect_length(warnings, 1L)
  expect_match(warnings, "Each row has only one yes/no or ordinal", fixed = TRUE)
})

test_that("brms models with one answer per row give the same warning", {
  skip_if_not_installed("brms")
  data <- answer_data()
  data <- data[data$day == 1, ]
  model <- NULL
  testthat::local_mocked_bindings(
    VarCorr = function(...) {
      return(list(coupleID = list(
        sd = matrix(
          1, 1L, nrow(model$ranef), dimnames = list(NULL, model$ranef$coef)
        )
      )))
    },
    .package = "brms"
  )
  find_warnings <- function(outcome, family) {
    model <<- brms::brm(
      stats::as.formula(paste(
        outcome,
        "~ 1 + (1 | coupleID) + (0 + .member_contrast_arbitrary | coupleID)"
      )),
      data = data, family = family, empty = TRUE
    )
    return(testthat::capture_warnings(
      recover_exchangeable_covariance(model, dyad = coupleID)
    ))
  }

  unclear <- "Each row has only one yes/no or ordinal answer"
  expect_match(find_warnings("answer", brms::bernoulli()), unclear, fixed = TRUE)
  expect_match(find_warnings("rating", brms::cumulative()), unclear, fixed = TRUE)
  expect_match(
    find_warnings("answer | trials(1)", stats::binomial()), unclear, fixed = TRUE
  )
  expect_length(find_warnings("n_yes | trials(5)", stats::binomial()), 0L)
})

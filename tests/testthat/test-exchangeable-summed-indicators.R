summed_test_data <- function() {
  data <- prepare_dyad_data(
    dyads_cross,
    dyad = coupleID,
    member = personID,
    role = gender,
    model_types = "none",
    include_arbitrary_member_contrast = TRUE,
    seed = 123
  )
  data$.is_female_x_male <- data$.is_female_x_male_female +
    data$.is_female_x_male_male
  return(data)
}

summed_test_fit <- function(shared_term, data) {
  formula <- stats::as.formula(paste(
    "closeness ~ 0 + .is_female_x_female + .is_male_x_male +",
    ".is_female_x_male_female + .is_female_x_male_male +",
    "us(0 + .is_female_x_female | coupleID) +",
    "us(0 + .member_contrast_female_x_female_arbitrary | coupleID) +",
    "us(0 + .is_male_x_male | coupleID) +",
    "us(0 + .member_contrast_male_x_male_arbitrary | coupleID) +",
    "us(0 +", shared_term, "| coupleID) +",
    "us(0 + .member_contrast_female_x_male_arbitrary | coupleID)"
  ))
  return(glmmTMB::glmmTMB(
    formula,
    dispformula = ~0,
    family = gaussian(),
    data = data
  ))
}

summed_test_covariances <- function(result) {
  return(lapply(result, `[[`, "varcov"))
}

test_that("columns_in_indicator_sum reads only sums of distinct columns", {
  expect_equal(columns_in_indicator_sum("a"), "a")
  expect_equal(columns_in_indicator_sum("I(a + b + c)"), c("a", "b", "c"))
  expect_null(columns_in_indicator_sum("I(a * b)"))
  expect_null(columns_in_indicator_sum("I(a + 1)"))
  expect_null(columns_in_indicator_sum("I(a + a)"))
  expect_null(columns_in_indicator_sum("I(time^2)"))
})

test_that("a sum of role indicators is matched like a composition indicator", {
  skip_if_not_installed("glmmTMB")
  data <- summed_test_data()

  column_model <- summed_test_fit(".is_female_x_male", data)
  # The order of the columns in the sum does not matter.
  summed_model <- summed_test_fit(
    "I(.is_female_x_male_male + .is_female_x_male_female)",
    data
  )
  column_result <- recover_exchangeable_covariance(column_model)
  summed_result <- recover_exchangeable_covariance(summed_model)
  supplied_result <- recover_exchangeable_covariance(
    summed_model,
    block_pairings = list(
      shared_block =
        "(0 + I(.is_female_x_male_male + .is_female_x_male_female) | coupleID)",
      difference_block =
        "(0 + .member_contrast_female_x_male_arbitrary | coupleID)",
      difference_indicator = ".member_contrast_female_x_male_arbitrary",
      shared_indicator = "I(.is_female_x_male_female + .is_female_x_male_male)"
    )
  )

  expect_equal(
    summed_test_covariances(summed_result),
    summed_test_covariances(column_result),
    tolerance = 1e-6
  )
  # The female-male pair is the third, in the order of the difference blocks.
  expect_equal(supplied_result[[1L]]$varcov, summed_result$pair_3$varcov)
})

test_that("a sum across compositions needs its own difference column", {
  skip_if_not_installed("glmmTMB")
  data <- summed_test_data()
  data$pooled <- data$.is_female_x_male + data$.is_male_x_male
  data$pooled_contrast <- data$.member_contrast_female_x_male_arbitrary +
    data$.member_contrast_male_x_male_arbitrary

  fit_pooled <- function(shared_term) {
    glmmTMB::glmmTMB(
      stats::as.formula(paste(
        "closeness ~ 0 + .is_female_x_female + pooled +",
        "us(0 + .is_female_x_female | coupleID) +",
        "us(0 + .member_contrast_female_x_female_arbitrary | coupleID) +",
        "us(0 +", shared_term, "| coupleID) +",
        "us(0 + pooled_contrast | coupleID)"
      )),
      dispformula = ~0,
      family = gaussian(),
      data = data
    )
  }
  pairing <- function(shared_term) {
    list(
      shared_block = paste("(0 +", shared_term, "| coupleID)"),
      difference_block = "(0 + pooled_contrast | coupleID)",
      difference_indicator = "pooled_contrast",
      shared_indicator = shared_term
    )
  }
  summed_term <- paste(
    "I(.is_male_x_male + .is_female_x_male_female +",
    ".is_female_x_male_male)"
  )

  column_result <- recover_exchangeable_covariance(
    fit_pooled("pooled"),
    block_pairings = pairing("pooled")
  )
  summed_result <- recover_exchangeable_covariance(
    fit_pooled(summed_term),
    block_pairings = pairing(summed_term)
  )
  expect_equal(summed_result[[1L]]$varcov, column_result[[1L]]$varcov,
    tolerance = 1e-6
  )

  # The female-male contrast alone is 0 on male-male rows, where the sum is 1.
  data$pooled_contrast <- data$.member_contrast_female_x_male_arbitrary
  expect_error(
    recover_exchangeable_covariance(
      fit_pooled(summed_term),
      block_pairings = pairing(summed_term)
    ),
    "incompatible coding"
  )
})

test_that("other I() terms are not read as indicators", {
  blocks <- list(
    list(
      group = "coupleID",
      term = "us(0 + I(.is_female_x_male_female + .is_female_x_male_male) + I(.is_female_x_male_female + .is_female_x_male_male):I(time^2) | coupleID)",
      coefficients = c(
        "I(.is_female_x_male_female + .is_female_x_male_male)",
        "I(.is_female_x_male_female + .is_female_x_male_male):I(time^2)"
      )
    ),
    list(
      group = "coupleID",
      term = "us(0 + .member_contrast_female_x_male_arbitrary + .member_contrast_female_x_male_arbitrary:I(time^2) | coupleID)",
      coefficients = c(
        ".member_contrast_female_x_male_arbitrary",
        ".member_contrast_female_x_male_arbitrary:I(time^2)"
      )
    ),
    list(
      group = "personID",
      term = "us(1 + I(time^2) | personID)",
      coefficients = c("(Intercept)", "I(time^2)")
    )
  )

  pair <- match_exchangeable_residual_blocks(blocks)[[1L]]
  expect_equal(pair$shared_block_index, 1L)
  expect_equal(pair$difference_block_index, 2L)
  expect_equal(pair$underlying_terms, c("(Intercept)", "I(time^2)"))

  # Only the two role indicators of the composition form its sum.
  blocks[[1L]]$coefficients <- "I(.is_female_x_male_female + .is_male_x_male)"
  blocks[[2L]]$coefficients <- ".member_contrast_female_x_male_arbitrary"
  expect_error(
    match_exchangeable_residual_blocks(blocks),
    "No shared block matched"
  )
})

test_that("a sum of role indicators is matched in brms", {
  skip_if_not_installed("brms")

  data <- expand.grid(position = c(-1, 1), coupleID = seq_len(20))
  data$coupleID <- factor(data$coupleID)
  data$.member_contrast_female_x_male_arbitrary <- data$position
  data$.is_female_x_male_female <- as.numeric(data$position == 1)
  data$.is_female_x_male_male <- as.numeric(data$position == -1)
  set.seed(456)
  data$outcome <- stats::rnorm(nrow(data))

  brms_model <- brms::brm(
    outcome ~ 1 +
      (0 + I(.is_female_x_male_male + .is_female_x_male_female) | coupleID) +
      (0 + .member_contrast_female_x_male_arbitrary | coupleID),
    data = data,
    empty = TRUE
  )

  # Shared variance 1 and difference variance 0.5 in both draws.
  covariance_names <- unname(brms_model$ranef$coef)
  sd_draws <- matrix(
    c(1, 1, sqrt(0.5), sqrt(0.5)),
    nrow = 2,
    dimnames = list(NULL, covariance_names)
  )
  covariance_draws <- array(
    0,
    dim = c(2, 2, 2),
    dimnames = list(NULL, covariance_names, covariance_names)
  )
  covariance_draws[, 1, 1] <- 1
  covariance_draws[, 2, 2] <- 0.5

  # Two rows per couple make this block residual-level, which is expected here.
  expect_warning(
    result <- testthat::with_mocked_bindings(
      recover_exchangeable_covariance(brms_model),
      VarCorr = function(...) {
        list(coupleID = list(sd = sd_draws, cov = covariance_draws))
      },
      .package = "brms"
    ),
    "residual-level"
  )
  expect_equal(unname(result[[1L]]$varcov), matrix(c(1.5, 0.5, 0.5, 1.5), 2))
})

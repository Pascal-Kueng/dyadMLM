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

test_that("a sum of role indicators is matched like a composition indicator", {
  skip_if_not_installed("glmmTMB")
  data <- summed_test_data()
  # The role indicators are added up in the reverse order on purpose.
  sum_term <- "I(.is_female_x_male_male + .is_female_x_male_female)"
  column_model <- summed_test_fit(".is_female_x_male", data)
  summed_model <- summed_test_fit(sum_term, data)

  column_result <- recover_exchangeable_covariance(column_model)
  # Without a warning, the coding check found the sum in the model frame.
  summed_result <- expect_no_warning(
    recover_exchangeable_covariance(summed_model)
  )
  expect_equal(
    lapply(summed_result, `[[`, "varcov"),
    lapply(column_result, `[[`, "varcov"),
    tolerance = 1e-6
  )

  # The same pair, supplied by hand. It is the third automatic pair, in the
  # order of the difference blocks.
  pairing <- list(
    shared_block = paste("(0 +", sum_term, "| coupleID)"),
    difference_block =
      "(0 + .member_contrast_female_x_male_arbitrary | coupleID)",
    difference_indicator = ".member_contrast_female_x_male_arbitrary",
    shared_indicator = sum_term
  )
  supplied_result <- recover_exchangeable_covariance(
    summed_model,
    block_pairings = pairing
  )
  expect_equal(supplied_result[[1L]]$varcov, summed_result$pair_3$varcov)

  # The coding check uses the values of the sum. The male-male contrast is not
  # 0 where the sum is 0.
  pairing$difference_block <-
    "(0 + .member_contrast_male_x_male_arbitrary | coupleID)"
  pairing$difference_indicator <- ".member_contrast_male_x_male_arbitrary"
  expect_error(
    recover_exchangeable_covariance(summed_model, block_pairings = pairing),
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

})

test_that("a composition uses only the sum of its own role indicators", {
  # The role labels "male" and "male_partner" start the same way.
  block <- function(coefficient) {
    list(group = "coupleID", term = coefficient, coefficients = coefficient)
  }
  blocks <- list(
    block(paste(
      "I(.is_female_x_male_partner_female +",
      ".is_female_x_male_partner_male_partner)"
    )),
    block(".member_contrast_female_x_male_partner_arbitrary"),
    block("I(.is_female_x_male_female + .is_female_x_male_male)"),
    block(".member_contrast_female_x_male_arbitrary")
  )

  pairs <- match_exchangeable_residual_blocks(blocks)
  expect_length(pairs, 2L)
  # Each difference block pairs with the shared block right before it.
  for (pair in pairs) {
    expect_equal(pair$shared_block_index, pair$difference_block_index - 1L)
  }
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

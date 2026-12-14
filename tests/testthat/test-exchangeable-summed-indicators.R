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

# A random-effect block as the matching functions receive it from a model.
summed_test_block <- function(..., group = "coupleID") {
  coefficients <- c(...)
  return(list(
    group = group,
    term = paste(coefficients, collapse = " + "),
    coefficients = coefficients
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
  sum_term <- "I(.is_female_x_male_female + .is_female_x_male_male)"
  contrast <- ".member_contrast_female_x_male_arbitrary"
  blocks <- list(
    summed_test_block(sum_term, paste0(sum_term, ":I(time^2)")),
    summed_test_block(contrast, paste0(contrast, ":I(time^2)")),
    summed_test_block("(Intercept)", "I(time^2)", group = "personID")
  )

  pair <- match_exchangeable_residual_blocks(blocks)[[1L]]
  expect_equal(pair$shared_block_index, 1L)
  expect_equal(pair$difference_block_index, 2L)
  expect_equal(pair$underlying_terms, c("(Intercept)", "I(time^2)"))
})

test_that("a composition uses only the sum of its own role indicators", {
  # The role labels "male" and "male_partner" start the same way.
  blocks <- list(
    summed_test_block(paste(
      "I(.is_female_x_male_partner_female +",
      ".is_female_x_male_partner_male_partner)"
    )),
    summed_test_block(".member_contrast_female_x_male_partner_arbitrary"),
    summed_test_block("I(.is_female_x_male_female + .is_female_x_male_male)"),
    summed_test_block(".member_contrast_female_x_male_arbitrary")
  )

  pairs <- match_exchangeable_residual_blocks(blocks)
  expect_length(pairs, 2L)
  # Each difference block pairs with the shared block right before it.
  for (pair in pairs) {
    expect_equal(pair$shared_block_index, pair$difference_block_index - 1L)
  }
})

test_that("a sum gets the same block checks as an indicator column", {
  sum_term <- "I(.is_female_x_male_female + .is_female_x_male_male)"
  reversed_sum <- "I(.is_female_x_male_male + .is_female_x_male_female)"
  contrast <- ".member_contrast_female_x_male_arbitrary"

  # Blocks that use more than one shared indicator are ambiguous.
  other_shared_terms <- c(
    reversed_sum,
    ".is_female_x_male",
    "I(.is_female_x_male * time)"
  )
  for (other_shared_term in other_shared_terms) {
    expect_error(
      match_exchangeable_residual_blocks(list(
        summed_test_block(sum_term),
        summed_test_block(other_shared_term),
        summed_test_block(contrast)
      )),
      "more than one shared indicator"
    )
  }

  # A fitted shared block cannot be declared as omitted, also when the sum
  # sits inside another term.
  pairing <- list(
    shared_block = NULL,
    difference_block = contrast,
    difference_indicator = contrast,
    shared_indicator = sum_term
  )
  for (shared_terms in list(
    c(sum_term, "time"),
    paste0("I(", sum_term, " * time)")
  )) {
    expect_error(
      match_supplied_exchangeable_residual_blocks(
        list(summed_test_block(shared_terms), summed_test_block(contrast)),
        pairing
      ),
      "but a compatible fitted block exists"
    )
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
  sd_draws <- matrix(
    c(1, 1, sqrt(0.5), sqrt(0.5)),
    nrow = 2,
    dimnames = list(NULL, unname(brms_model$ranef$coef))
  )

  # Two rows per couple make this block residual-level, which is expected here.
  expect_warning(
    result <- testthat::with_mocked_bindings(
      recover_exchangeable_covariance(brms_model),
      VarCorr = function(...) {
        list(coupleID = list(sd = sd_draws))
      },
      .package = "brms"
    ),
    "residual-level"
  )
  expect_equal(unname(result[[1L]]$varcov), matrix(c(1.5, 0.5, 0.5, 1.5), 2))
})

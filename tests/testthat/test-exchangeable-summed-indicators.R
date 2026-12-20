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

# The covariance matrix of each pair in a result.
extract_pair_varcov <- function(result) {
  varcov <- list()
  for (pair_name in names(result)) {
    varcov[[pair_name]] <- result[[pair_name]]$varcov
  }
  return(varcov)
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
  sum_term <- "I(.is_female_x_male_female + .is_female_x_male_male)"
  column_model <- summed_test_fit(".is_female_x_male", data)
  summed_model <- summed_test_fit(sum_term, data)

  column_result <- recover_exchangeable_covariance(column_model)
  # Without a warning, the coding check found the sum in the model frame.
  summed_result <- expect_no_warning(
    recover_exchangeable_covariance(summed_model)
  )
  expect_equal(
    extract_pair_varcov(summed_result),
    extract_pair_varcov(column_result),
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
    "incompatible coding",
    fixed = TRUE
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

test_that("pooled compositions are matched automatically", {
  skip_if_not_installed("glmmTMB")
  data <- summed_test_data()
  data$.is_same_sex <- data$.is_female_x_female + data$.is_male_x_male
  data$.member_contrast_same_sex_arbitrary <-
    data$.member_contrast_female_x_female_arbitrary +
    data$.member_contrast_male_x_male_arbitrary
  pooled_test_fit <- function(shared_term, difference_term) {
    formula <- stats::as.formula(paste(
      "closeness ~ 0 + .is_female_x_female + .is_male_x_male +",
      ".is_female_x_male_female + .is_female_x_male_male +",
      "us(0 +", shared_term, "| coupleID) +",
      "us(0 +", difference_term, "| coupleID) +",
      "us(0 + I(.is_female_x_male_female + .is_female_x_male_male) | coupleID) +",
      "us(0 + .member_contrast_female_x_male_arbitrary | coupleID)"
    ))
    return(glmmTMB::glmmTMB(formula, dispformula = ~0, data = data))
  }

  # The same pool, once as sums and once as columns made by hand.
  pooled_model <- pooled_test_fit(
    "I(.is_female_x_female + .is_male_x_male)",
    paste(
      "I(.member_contrast_female_x_female_arbitrary +",
      ".member_contrast_male_x_male_arbitrary)"
    )
  )
  column_model <- pooled_test_fit(
    ".is_same_sex",
    ".member_contrast_same_sex_arbitrary"
  )

  pooled_result <- expect_no_warning(
    recover_exchangeable_covariance(pooled_model)
  )
  expect_equal(
    extract_pair_varcov(pooled_result),
    extract_pair_varcov(recover_exchangeable_covariance(column_model)),
    tolerance = 1e-6
  )
})

test_that("the shared indicator is found by its name", {
  ff <- ".is_female_x_female"
  mm <- ".is_male_x_male"
  contrast_ff <- ".member_contrast_female_x_female_arbitrary"
  contrast_mm <- ".member_contrast_male_x_male_arbitrary"
  contrast_fm <- ".member_contrast_female_x_male_arbitrary"
  pair_indices <- function(blocks) {
    indices <- list()
    for (pair in match_exchangeable_residual_blocks(blocks)) {
      indices[[length(indices) + 1L]] <- c(
        pair$shared_block_index,
        pair$difference_block_index
      )
    }
    return(indices)
  }

  # A pool with a distinguishable composition adds up its role indicators.
  expect_equal(
    pair_indices(list(
      summed_test_block(paste(
        "I(.is_female_x_female + .is_female_x_male_female +",
        ".is_female_x_male_male)"
      )),
      summed_test_block(paste0("I(", contrast_ff, " + ", contrast_fm, ")"))
    )),
    list(c(1L, 2L))
  )

  # Separate pairs at one level and a pool at another level.
  expect_equal(
    pair_indices(list(
      summed_test_block(ff),
      summed_test_block(contrast_ff),
      summed_test_block(mm),
      summed_test_block(contrast_mm),
      summed_test_block(paste0("I(", ff, " + ", mm, ")"), group = "day"),
      summed_test_block(
        paste0("I(", contrast_ff, " + ", contrast_mm, ")"),
        group = "day"
      )
    )),
    list(c(1L, 2L), c(3L, 4L), c(5L, 6L))
  )

  # A composition indicator made by hand is tried before the role sum, also
  # next to a block of role-specific slopes.
  expect_equal(
    pair_indices(list(
      summed_test_block(".is_female_x_male"),
      summed_test_block(contrast_fm),
      summed_test_block(
        ".is_female_x_male_female:time",
        ".is_female_x_male_male:time"
      ),
      summed_test_block("I(.is_female_x_male_female + .is_female_x_male_male)")
    )),
    list(c(1L, 2L))
  )
})

test_that("other forms of sums and contrasts stop with an error", {
  ff <- ".is_female_x_female"
  mm <- ".is_male_x_male"
  contrast_ff <- ".member_contrast_female_x_female_arbitrary"
  contrast_mm <- ".member_contrast_male_x_male_arbitrary"
  pooled_shared <- paste0("I(", ff, " + ", mm, ")")

  # Only a sum of contrasts can pool compositions.
  for (difference_term in c(
    paste0("I(", contrast_ff, " - ", contrast_mm, ")"),
    paste0("I(", contrast_ff, " + abs(", contrast_mm, "))")
  )) {
    expect_error(
      match_exchangeable_residual_blocks(list(
        summed_test_block(pooled_shared),
        summed_test_block(difference_term)
      )),
      "can't find one contrast or one sum of contrasts",
      fixed = TRUE
    )
    expect_error(
      match_exchangeable_residual_blocks(list(
        summed_test_block(pooled_shared),
        summed_test_block(difference_term)
      )),
      paste0("in difference block `", difference_term, "`"),
      fixed = TRUE
    )
  }
})

test_that("a shared sum matches in any order", {
  ff <- ".is_female_x_female"
  mm <- ".is_male_x_male"
  contrast_ff <- ".member_contrast_female_x_female_arbitrary"
  contrast_mm <- ".member_contrast_male_x_male_arbitrary"

  # The pooled shared sum lists the compositions in the other order.
  pooled_pairs <- match_exchangeable_residual_blocks(list(
    summed_test_block(paste0("I(", mm, " + ", ff, ")")),
    summed_test_block(paste0("I(", contrast_ff, " + ", contrast_mm, ")"))
  ))
  expect_equal(pooled_pairs[[1L]]$shared_block_index, 1L)

  # The role sum lists male before female.
  role_sum <- "I(.is_female_x_male_male + .is_female_x_male_female)"
  role_pairs <- match_exchangeable_residual_blocks(list(
    summed_test_block(role_sum),
    summed_test_block(".member_contrast_female_x_male_arbitrary")
  ))
  expect_equal(role_pairs[[1L]]$shared_block_index, 1L)

  # A reversed sum also matches with slopes.
  slope_pairs <- match_exchangeable_residual_blocks(list(
    summed_test_block(role_sum, paste0(role_sum, ":time")),
    summed_test_block(
      ".member_contrast_female_x_male_arbitrary",
      ".member_contrast_female_x_male_arbitrary:time"
    )
  ))
  expect_equal(slope_pairs[[1L]]$shared_block_index, 1L)

  # Each group can spell the sum in its own order.
  in_order <- "I(.is_female_x_male_female + .is_female_x_male_male)"
  group_pairs <- match_exchangeable_residual_blocks(list(
    summed_test_block(in_order),
    summed_test_block(".member_contrast_female_x_male_arbitrary"),
    summed_test_block(role_sum, group = "day"),
    summed_test_block(
      ".member_contrast_female_x_male_arbitrary",
      group = "day"
    )
  ))
  expect_equal(group_pairs[[1L]]$shared_block_index, 1L)
  expect_equal(group_pairs[[2L]]$shared_block_index, 3L)

  # One block can also mix both orders.
  mixed_pairs <- match_exchangeable_residual_blocks(list(
    summed_test_block(in_order, paste0(role_sum, ":time")),
    summed_test_block(
      ".member_contrast_female_x_male_arbitrary",
      ".member_contrast_female_x_male_arbitrary:time"
    )
  ))
  expect_equal(mixed_pairs[[1L]]$shared_block_index, 1L)

  # Two shared blocks with the same sum in different orders are ambiguous.
  expect_error(
    match_exchangeable_residual_blocks(list(
      summed_test_block(in_order),
      summed_test_block(role_sum),
      summed_test_block(".member_contrast_female_x_male_arbitrary")
    )),
    "Shared blocks [1], [2] match",
    fixed = TRUE
  )

  # A pool can mix an exchangeable composition, by its composition indicator,
  # with a distinguishable one, by its role indicators.
  mixed_pool_pairs <- match_exchangeable_residual_blocks(list(
    summed_test_block("I(.is_a_x_b + .is_a_x_c_a + .is_a_x_c_c)"),
    summed_test_block(paste(
      "I(.member_contrast_a_x_b_arbitrary +",
      ".member_contrast_a_x_c_arbitrary)"
    ))
  ))
  expect_equal(mixed_pool_pairs[[1L]]$shared_block_index, 1L)
})

test_that("a supplied sum may be written in any order", {
  in_order <- "I(.is_female_x_male_female + .is_female_x_male_male)"
  reversed <- "I(.is_female_x_male_male + .is_female_x_male_female)"
  contrast <- ".member_contrast_female_x_male_arbitrary"
  blocks <- list(summed_test_block(in_order), summed_test_block(contrast))

  pairs <- match_supplied_exchangeable_residual_blocks(blocks, list(
    shared_block = in_order,
    shared_indicator = reversed,
    difference_block = contrast,
    difference_indicator = contrast
  ))
  expect_equal(pairs[[1L]]$shared_block_index, 1L)

  # The fitted shared block is found, so it cannot be declared as omitted.
  expect_error(
    match_supplied_exchangeable_residual_blocks(blocks, list(
      shared_block = NULL,
      shared_indicator = reversed,
      difference_block = contrast,
      difference_indicator = contrast
    )),
    "but a compatible fitted block exists",
    fixed = TRUE
  )

  # Only a sum is accepted, not another I() term, also for an omitted block.
  for (difference_block in list("I(c1 - c2)", NULL)) {
    expect_error(
      match_supplied_exchangeable_residual_blocks(
        list(summed_test_block("(Intercept)"), summed_test_block("I(c1 - c2)")),
        list(
          shared_block = "(Intercept)",
          difference_block = difference_block,
          difference_indicator = "I(c1 - c2)"
        )
      ),
      "`block_pairings$difference_indicator` is `I(c1 - c2)`",
      fixed = TRUE
    )
  }

  # A name on the indicator is dropped.
  named_pairs <- match_supplied_exchangeable_residual_blocks(blocks, list(
    shared_block = in_order,
    shared_indicator = c(fm = reversed),
    difference_block = contrast,
    difference_indicator = contrast
  ))
  expect_equal(named_pairs[[1L]]$shared_block_index, 1L)
})

test_that("a sum is found inside other terms, and only a sum", {
  has_sum <- function(coefficient) {
    return(has_block_indicator(summed_test_block(coefficient), "I(a + b)"))
  }
  expect_true(has_sum("I(b + a):time"))
  expect_true(has_sum("I((b + a) * time)"))
  expect_false(has_sum("I(a - b)"))
  expect_false(has_sum("I(a + b + c)"))
  expect_false(has_sum("I((a + b) + c)"))
  expect_true(has_block_indicator(
    summed_test_block("I((a + b) + c)"),
    "I(a + b + c)"
  ))

  # An empty argument, as in m[, 1], is skipped.
  expect_false(has_sum("m[, 1]"))

  # So a fitted difference block with the sum in a product cannot be omitted.
  expect_error(
    match_supplied_exchangeable_residual_blocks(
      list(summed_test_block("time"), summed_test_block("I((b + a) * time)")),
      list(
        shared_block = "time",
        difference_block = NULL,
        difference_indicator = "I(a + b)"
      )
    ),
    "but a compatible fitted block exists",
    fixed = TRUE
  )
})

test_that("a difference in a slope does not count as the shared sum", {
  pairs <- match_supplied_exchangeable_residual_blocks(
    list(
      summed_test_block("I(a + b)", "I(a + b):I(a - b)"),
      summed_test_block("idiff", "idiff:I(a - b)")
    ),
    list(
      shared_block = "I(a + b) + I(a + b):I(a - b)",
      shared_indicator = "I(b + a)",
      difference_block = "idiff + idiff:I(a - b)",
      difference_indicator = "idiff"
    )
  )
  expect_equal(pairs[[1L]]$underlying_terms, c("(Intercept)", "I(a - b)"))
})

test_that("a fitted role sum gives the same result in either order", {
  skip_if_not_installed("glmmTMB")
  data <- summed_test_data()
  female_first <- summed_test_fit(
    "I(.is_female_x_male_female + .is_female_x_male_male)",
    data
  )
  male_first <- summed_test_fit(
    "I(.is_female_x_male_male + .is_female_x_male_female)",
    data
  )

  # Without a warning, the coding check found the sum in the model frame.
  male_first_result <- expect_no_warning(
    recover_exchangeable_covariance(male_first)
  )
  expect_equal(
    extract_pair_varcov(male_first_result),
    extract_pair_varcov(recover_exchangeable_covariance(female_first)),
    tolerance = 1e-6
  )

  # A supplied pairing may write the sum as the model does, unsorted.
  supplied_result <- expect_no_warning(recover_exchangeable_covariance(
    male_first,
    block_pairings = list(
      shared_block =
        "0 + I(.is_female_x_male_male + .is_female_x_male_female) | coupleID",
      shared_indicator = "I(.is_female_x_male_male + .is_female_x_male_female)",
      difference_block = "0 + .member_contrast_female_x_male_arbitrary | coupleID",
      difference_indicator = ".member_contrast_female_x_male_arbitrary"
    )
  ))
  expect_equal(
    supplied_result[[1L]]$varcov,
    male_first_result[[3L]]$varcov,
    tolerance = 1e-6
  )
})

test_that("a pooled contrast passes the coding check like a generated one", {
  # Two couples of different compositions, observed on two days.
  frame <- data.frame(
    .member_contrast_female_x_female_arbitrary = c(-1, 1, -1, 1, 0, 0, 0, 0),
    .member_contrast_male_x_male_arbitrary = c(0, 0, 0, 0, -1, 1, -1, 1),
    check.names = FALSE
  )
  contrast_sum <- paste(
    "I(.member_contrast_female_x_female_arbitrary +",
    ".member_contrast_male_x_male_arbitrary)"
  )
  frame[[contrast_sum]] <- rowSums(frame)
  frame[["I(.is_female_x_female + .is_male_x_male)"]] <- 1

  # A custom indicator would warn that stable member positions could not be
  # verified across the repeated rows.
  expect_no_warning(validate_exchangeable_coding(
    frame,
    contrast_sum,
    "I(.is_female_x_female + .is_male_x_male)",
    group_ids = rep(1:2, each = 4L),
    group_name = "coupleID"
  ))
})

test_that("a fitted summed shared block cannot be declared as omitted", {
  sum_term <- "I(.is_female_x_male_female + .is_female_x_male_male)"
  contrast <- ".member_contrast_female_x_male_arbitrary"
  pairing <- list(
    shared_block = NULL,
    difference_block = contrast,
    difference_indicator = contrast,
    shared_indicator = sum_term
  )

  # Also when the sum sits inside another term.
  for (shared_terms in list(
    c(sum_term, "time"),
    paste0("I(", sum_term, " * time)")
  )) {
    expect_error(
      match_supplied_exchangeable_residual_blocks(
        list(summed_test_block(shared_terms), summed_test_block(contrast)),
        pairing
      ),
      "but a compatible fitted block exists",
      fixed = TRUE
    )
  }
})

test_that("an intercept is not accepted as a difference indicator", {
  pairing <- list(
    shared_block = NULL,
    difference_block = "(Intercept)",
    difference_indicator = "(Intercept)"
  )
  expect_error(
    match_supplied_exchangeable_residual_blocks(
      list(summed_test_block("(Intercept)")),
      pairing
    ),
    "Can't match `(Intercept)` in difference block `(Intercept)`",
    fixed = TRUE
  )
})

test_that("a pooled sum with slopes pairs with an ordinary intercept block", {
  pooled <- paste0(
    "I(.member_contrast_female_x_female_arbitrary + ",
    ".member_contrast_male_x_male_arbitrary)"
  )
  pairs <- match_exchangeable_residual_blocks(list(
    summed_test_block("(Intercept)", "time"),
    summed_test_block(pooled, paste0(pooled, ":time"))
  ))
  expect_length(pairs, 1L)
  expect_equal(pairs[[1L]]$shared_block_index, 1L)
  expect_equal(pairs[[1L]]$difference_block_index, 2L)

  # Without a matching block, the error also names the intercept form.
  expect_error(
    match_exchangeable_residual_blocks(list(
      summed_test_block("(Intercept)"),
      summed_test_block(pooled, paste0(pooled, ":time"))
    )),
    "`, or with no indicator.",
    fixed = TRUE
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
      (0 + I(.is_female_x_male_female + .is_female_x_male_male) | coupleID) +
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
    "residual-level",
    fixed = TRUE
  )
  expect_equal(unname(result[[1L]]$varcov), matrix(c(1.5, 0.5, 0.5, 1.5), 2))
})

test_that("a slope on a reversed sum keeps its singular-fit warning", {
  skip_if_not_installed("glmmTMB")
  set.seed(170)
  data <- data.frame(outcome = stats::rnorm(50), x = stats::rnorm(50), z = 1)
  model <- glmmTMB::glmmTMB(outcome ~ I(z + x), data = data)

  # recover_exchangeable_covariance() sorts the sum in the frame's names.
  frame <- stats::model.frame(model)
  for (i in seq_along(frame)) {
    names(frame)[[i]] <- sort_indicator_sum(names(frame)[[i]])
  }
  sdcor <- diag(0.001 * stats::sd(data$outcome), 2L)
  pair <- list(
    underlying_terms = "I(x + z)",
    shared_term_indices = 1L,
    difference_term_indices = 1L
  )
  expect_warning(
    warn_about_singular_fit(
      model,
      list(pair_1 = list(sdcor = sdcor)),
      list(pair),
      frame
    ),
    "`I(x + z)` in `pair_1`: the SD is practically zero",
    fixed = TRUE
  )
})

test_that("a reversed sum in a supplied block matches the fitted block", {
  shared_sum <- "I(.is_female_x_male_female + .is_female_x_male_male)"
  reversed_sum <- "I(.is_female_x_male_male + .is_female_x_male_female)"
  contrast <- ".member_contrast_female_x_male_arbitrary"
  blocks <- list(
    list(
      group = "coupleID",
      term = paste0("us(0 + ", shared_sum, " + ", shared_sum,
                    ":time | coupleID)"),
      coefficients = c(shared_sum, paste0(shared_sum, ":time"))
    ),
    list(
      group = "coupleID",
      term = paste0("us(0 + ", contrast, " + ", contrast, ":time | coupleID)"),
      coefficients = c(contrast, paste0(contrast, ":time"))
    )
  )

  pairs <- match_supplied_exchangeable_residual_blocks(blocks, list(
    shared_block = paste0(
      "us(0 + ", reversed_sum, " + time:", reversed_sum, " | coupleID)"
    ),
    shared_indicator = shared_sum,
    difference_block = blocks[[2L]]$term,
    difference_indicator = contrast
  ))
  expect_equal(pairs[[1L]]$shared_block_index, 1L)
  expect_equal(pairs[[1L]]$underlying_terms, c("(Intercept)", "time"))

  # The same for a pooled difference block.
  pooled_shared <- "I(.is_female_x_female + .is_male_x_male)"
  pooled_contrast <- paste0(
    "I(.member_contrast_female_x_female_arbitrary + ",
    ".member_contrast_male_x_male_arbitrary)"
  )
  reversed_contrast <- paste0(
    "I(.member_contrast_male_x_male_arbitrary + ",
    ".member_contrast_female_x_female_arbitrary)"
  )
  pooled_blocks <- list(
    list(
      group = "coupleID",
      term = paste0("us(0 + ", pooled_shared, " | coupleID)"),
      coefficients = pooled_shared
    ),
    list(
      group = "coupleID",
      term = paste0("us(0 + ", pooled_contrast, " | coupleID)"),
      coefficients = pooled_contrast
    )
  )
  pooled_pairs <- match_supplied_exchangeable_residual_blocks(
    pooled_blocks,
    list(
      shared_block = pooled_blocks[[1L]]$term,
      shared_indicator = pooled_shared,
      difference_block = paste0("us(0 + ", reversed_contrast, " | coupleID)"),
      difference_indicator = reversed_contrast
    )
  )
  expect_equal(pooled_pairs[[1L]]$difference_block_index, 2L)
})

test_that("a reversed sum in a supplied block gives the fitted result", {
  skip_if_not_installed("glmmTMB")
  data <- summed_test_data()
  model <- summed_test_fit(
    "I(.is_female_x_male_female + .is_female_x_male_male)",
    data
  )
  automatic_result <- recover_exchangeable_covariance(model)

  supplied_result <- recover_exchangeable_covariance(
    model,
    block_pairings = list(
      shared_block =
        "us(0 + I(.is_female_x_male_male + .is_female_x_male_female) | coupleID)",
      shared_indicator = "I(.is_female_x_male_female + .is_female_x_male_male)",
      difference_block =
        "us(0 + .member_contrast_female_x_male_arbitrary | coupleID)",
      difference_indicator = ".member_contrast_female_x_male_arbitrary"
    )
  )
  expect_equal(
    supplied_result[[1L]]$varcov,
    automatic_result$pair_3$varcov,
    tolerance = 1e-6
  )
})

test_that("a compact sum of role indicators matches like an intercept", {
  skip_if_not_installed("glmmTMB")
  data <- prepare_dyad_data(
    dyads_cross,
    dyad = coupleID,
    member = personID,
    role = gender,
    keep_compositions = "female-male",
    model_types = "none",
    include_arbitrary_member_contrast = TRUE,
    seed = 123
  )
  fit <- function(shared_term) {
    formula <- stats::as.formula(paste(
      "closeness ~ 0 + .is_female + .is_male +",
      "us(0 +", shared_term, "| coupleID) +",
      "us(0 + .member_contrast_arbitrary | coupleID)"
    ))
    return(glmmTMB::glmmTMB(formula, dispformula = ~0, data = data))
  }

  intercept_result <- recover_exchangeable_covariance(fit("1"))
  role_sums <- c("I(.is_female + .is_male)", "I(.is_male + .is_female)")
  for (shared_term in role_sums) {
    sum_result <- recover_exchangeable_covariance(fit(shared_term))
    expect_equal(
      extract_pair_varcov(sum_result),
      extract_pair_varcov(intercept_result),
      tolerance = 1e-6
    )
  }
})

# A model frame of one female-male couple observed twice, with compact names.
compact_test_frame <- function() {
  frame <- data.frame(
    .is_female = c(1, 0, 1, 0),
    .is_male = c(0, 1, 0, 1),
    .is_a = c(1, 0, 1, 0),
    .is_b = c(0, 1, 0, 1),
    .member_contrast_arbitrary = c(-1, 1, -1, 1),
    check.names = FALSE
  )
  frame[["I(.is_female + .is_male)"]] <- 1
  frame[["I(.is_a + .is_b)"]] <- 1
  frame[["I(.is_a + .is_female)"]] <- c(2, 0, 2, 0)
  return(frame)
}

test_that("a compact role sum is matched, but after an intercept", {
  frame <- compact_test_frame()
  contrast_block <- summed_test_block(".member_contrast_arbitrary")

  pairs <- match_exchangeable_residual_blocks(
    list(summed_test_block("I(.is_female + .is_male)"), contrast_block),
    model_frame = frame
  )
  expect_equal(pairs[[1L]]$shared_block_index, 1L)

  pairs <- match_exchangeable_residual_blocks(
    list(
      summed_test_block("I(.is_female + .is_male)"),
      summed_test_block("(Intercept)"),
      contrast_block
    ),
    model_frame = frame
  )
  expect_equal(pairs[[1L]]$shared_block_index, 2L)
})

test_that("two compact role sums that are 1 on every row are ambiguous", {
  frame <- compact_test_frame()
  for (sums in list(
    c("I(.is_female + .is_male)", "I(.is_a + .is_b)"),
    c("I(.is_a + .is_b)", "I(.is_female + .is_male)")
  )) {
    expect_error(
      match_exchangeable_residual_blocks(
        list(
          summed_test_block(sums[[1L]]),
          summed_test_block(sums[[2L]]),
          summed_test_block(".member_contrast_arbitrary")
        ),
        model_frame = frame
      ),
      "Shared blocks [1], [2] match",
      fixed = TRUE
    )
  }
})

test_that("other compact shared blocks are not matched like an intercept", {
  frame <- compact_test_frame()
  # Not 1 on every row, one role only, or the same role twice.
  for (shared_term in c(
    "I(.is_a + .is_female)",
    ".is_female",
    "I(.is_female + .is_female)"
  )) {
    expect_error(
      match_exchangeable_residual_blocks(
        list(
          summed_test_block(shared_term),
          summed_test_block(".member_contrast_arbitrary")
        ),
        model_frame = frame
      ),
      "No shared block matches",
      fixed = TRUE
    )
  }

  # A compact contrast that is 0 on some rows, next to another contrast, can't
  # use an intercept, so it can't use a role sum either.
  frame$.member_contrast_arbitrary <- c(-1, 1, 0, 0)
  frame$.member_contrast_male_x_male_arbitrary <- c(0, 0, -1, 1)
  frame$.is_male_x_male <- c(0, 0, 1, 1)
  expect_error(
    match_exchangeable_residual_blocks(
      list(
        summed_test_block("I(.is_female + .is_male)"),
        summed_test_block(".member_contrast_arbitrary"),
        summed_test_block(".is_male_x_male"),
        summed_test_block(".member_contrast_male_x_male_arbitrary")
      ),
      model_frame = frame
    ),
    "No shared block matches",
    fixed = TRUE
  )
})

test_that("a contrast on every row may pair with an intercept next to others", {
  data <- summed_test_data()
  pooled_contrast <- paste0(
    "I(.member_contrast_female_x_female_arbitrary + ",
    ".member_contrast_female_x_male_arbitrary + ",
    ".member_contrast_male_x_male_arbitrary)"
  )
  data[[pooled_contrast]] <- data$.member_contrast_female_x_female_arbitrary +
    data$.member_contrast_female_x_male_arbitrary +
    data$.member_contrast_male_x_male_arbitrary
  ff_contrast <- ".member_contrast_female_x_female_arbitrary"

  # Pooled at the dyad level, female-female only at the day level.
  pairs <- match_exchangeable_residual_blocks(
    list(
      summed_test_block("(Intercept)"),
      summed_test_block(pooled_contrast),
      summed_test_block(".is_female_x_female", group = "coupleID:day"),
      summed_test_block(ff_contrast, group = "coupleID:day")
    ),
    model_frame = data
  )
  expect_length(pairs, 2L)
  expect_equal(pairs[[1L]]$shared_block_index, 1L)
  expect_equal(pairs[[2L]]$shared_block_index, 3L)

  # A slope contrast for one composition still does not pair with an ordinary
  # slope. The frame keeps only the product, as glmmTMB does.
  data[[paste0("I(", ff_contrast, " * time)")]] <- 0
  expect_error(
    match_exchangeable_residual_blocks(
      list(
        summed_test_block("time"),
        summed_test_block(paste0("I(", ff_contrast, " * time)")),
        summed_test_block(".is_male_x_male"),
        summed_test_block(".member_contrast_male_x_male_arbitrary")
      ),
      model_frame = data[, setdiff(names(data), ff_contrast)]
    ),
    "No shared block matches",
    fixed = TRUE
  )
})

test_that("matching errors name the failing term and the fix", {
  contrast <- ".member_contrast_arbitrary"

  # Only the coefficients that don't fit the indicator are named, also for a
  # supplied pairing.
  expect_error(
    match_supplied_exchangeable_residual_blocks(
      list(
        summed_test_block("(Intercept)"),
        summed_test_block(
          paste0("time:", contrast),
          paste0("I(", contrast, " * x)"),
          "z",
          "w"
        )
      ),
      list(
        shared_block = "(Intercept)",
        difference_block = paste0("time:", contrast, " + I(", contrast,
          " * x) + z + w"),
        difference_indicator = contrast
      )
    ),
    paste0("`z`, `w` in difference block `time:", contrast, " + I(", contrast,
      " * x) + z + w` with the difference indicator `", contrast, "`. Check ",
      "`difference_indicator`. For example, use `0 + indicator` for the ",
      "intercept and `indicator:term` for slopes."),
    fixed = TRUE
  )

  # Only the coefficient that doesn't fit the contrast is named.
  expect_error(
    match_exchangeable_residual_blocks(list(
      summed_test_block("(Intercept)"),
      summed_test_block(
        paste0("time:", contrast),
        paste0("I(", contrast, " * x)"),
        "z"
      )
    )),
    paste0("Can't match `z` in difference block `time:", contrast),
    fixed = TRUE
  )

  # A block with an intercept gets the advice to start with 0 +.
  expect_error(
    match_exchangeable_residual_blocks(list(
      summed_test_block("(Intercept)"),
      summed_test_block("(Intercept)", contrast)
    )),
    paste0("Can't match `(Intercept)` in difference block `(Intercept) + ",
      contrast, "` with the member contrast `", contrast, "`. Use `0 + ",
      contrast, "` for the intercept"),
    fixed = TRUE
  )

  # A contrast inside another expression.
  expect_error(
    match_exchangeable_residual_blocks(list(
      summed_test_block("(Intercept)"),
      summed_test_block(paste0("I(", contrast, "^2)"))
    )),
    paste0("can't read the member contrast in difference block `I(", contrast,
      "^2)`. Use `0 + ", contrast, "` for the intercept"),
    fixed = TRUE
  )

  # The group is named when no shared block matches.
  expect_error(
    match_exchangeable_residual_blocks(list(
      summed_test_block("(Intercept)"),
      summed_test_block(contrast, group = "coupleID:day")
    )),
    paste0("To pair blocks with other indicators or other terms, or if no ",
      "shared block was fitted, use `block_pairings`. The blocks must have ",
      "the same group. Automatic matching looks for a block with the group ",
      "`coupleID:day` and the same terms"),
    fixed = TRUE
  )

  # A supplied sum must be written as R prints it.
  expect_error(
    match_supplied_exchangeable_residual_blocks(
      list(summed_test_block("(Intercept)"), summed_test_block("I(a + b)")),
      list(
        shared_block = "(Intercept)",
        difference_block = "I(a + b)",
        difference_indicator = "I(a+b)"
      )
    ),
    paste0("`block_pairings$difference_indicator` is `I(a+b)`. Write one ",
      "column by its name, or a sum as `I(a + b)`: different columns whose ",
      "names need no backticks, with single spaces around `+` and no inner ",
      "parentheses. If the fitted block uses an unsupported indicator such as ",
      "`I(a)`, correct it and refit the model."),
    fixed = TRUE
  )
})

test_that("matching errors give the advice that fits the blocks", {
  ff <- ".member_contrast_female_x_female_arbitrary"
  mm <- ".member_contrast_male_x_male_arbitrary"
  pooled <- paste0("I(", ff, " + ", mm, ")")

  # Several contrasts: one block per contrast, or their sum.
  expect_error(
    match_exchangeable_residual_blocks(list(
      summed_test_block("(Intercept)"),
      summed_test_block(ff, mm)
    )),
    paste0("Use one difference block per contrast. To pool compositions, ",
      "use `0 + ", pooled, "` for the intercept and `", pooled,
      ":term` for slopes."),
    fixed = TRUE
  )

  # Several shared indicators tried, and no block without one.
  expect_error(
    match_exchangeable_residual_blocks(list(
      summed_test_block("x"),
      summed_test_block(".member_contrast_a_x_b_arbitrary", group = "day"),
      summed_test_block(".member_contrast_a_x_b_arbitrary")
    )),
    "marked by `.is_a_x_b` or `I(.is_a_x_b_a + .is_a_x_b_b)`, or with no indicator.",
    fixed = TRUE
  )

  # Two shared blocks with an indicator: the pairing also needs it.
  role_sum <- "I(.is_female_x_male_female + .is_female_x_male_male)"
  expect_error(
    match_exchangeable_residual_blocks(list(
      summed_test_block(role_sum),
      summed_test_block(role_sum),
      summed_test_block(".member_contrast_female_x_male_arbitrary")
    )),
    paste0("copy its term into `block_pairings`, and set ",
      "`shared_indicator` to the indicator it uses."),
    fixed = TRUE
  )
})

test_that("a block without an indicator is tried before a role sum", {
  role_sum <- "I(.is_female_x_male_female + .is_female_x_male_male)"
  contrast <- ".member_contrast_female_x_male_arbitrary"
  blocks <- list(
    summed_test_block("(Intercept)"),
    summed_test_block(role_sum),
    summed_test_block(contrast)
  )

  # With a contrast on every row, as main paired it before role sums. Also
  # when the contrast has no column, so its rows are unknown.
  frame <- data.frame(c(-1, 1), 1, check.names = FALSE)
  names(frame) <- c(contrast, role_sum)
  pairs <- match_exchangeable_residual_blocks(blocks, model_frame = frame)
  expect_equal(pairs[[1L]]$shared_block_index, 1L)
  pairs <- match_exchangeable_residual_blocks(blocks)
  expect_equal(pairs[[1L]]$shared_block_index, 1L)

  # With other compositions, the block without an indicator can't fit.
  frame <- data.frame(c(-1, 1, 0, 0), c(1, 1, 0, 0), check.names = FALSE)
  names(frame) <- c(contrast, role_sum)
  pairs <- match_exchangeable_residual_blocks(blocks, model_frame = frame)
  expect_equal(pairs[[1L]]$shared_block_index, 2L)
})

test_that("a colon inside a call or quotes stays in its part", {
  contrast <- ".member_contrast_arbitrary"
  # Split at every colon, each pair of names would have the same parts.
  for (texts in list(c("a:b:c:d", "a:c:b:d"), c("a):b:c:(d", "a):c:b:(d"))) {
    expect_error(
      match_exchangeable_residual_blocks(list(
        summed_test_block(paste0('factor(slot == "', texts[[1L]], '")TRUE')),
        summed_test_block(
          paste0(contrast, ':factor(slot == "', texts[[2L]], '")TRUE')
        )
      )),
      "No shared block matches",
      fixed = TRUE
    )
  }

  # Each term keeps its own name, so terms in another order pair by name.
  shared_terms <- c(
    "factor(day %in% 1:5)TRUE:factor(hour %in% 1:3)TRUE",
    "factor(day %in% 1:3)TRUE:factor(hour %in% 1:5)TRUE"
  )
  pairs <- match_exchangeable_residual_blocks(list(
    do.call(summed_test_block, as.list(shared_terms)),
    do.call(
      summed_test_block,
      as.list(paste0(contrast, ":", rev(shared_terms)))
    )
  ))
  expect_equal(pairs[[1L]]$difference_term_indices, c(2L, 1L))

  # The same names in both blocks match, also with quotes and brackets in
  # them.
  for (term in c(
    "factor(day %in% 1:3)TRUE",
    'factor(day, labels = c("a", "b"))b',
    "day_f1) Monday",
    "condit's"
  )) {
    pairs <- match_exchangeable_residual_blocks(list(
      summed_test_block(term),
      summed_test_block(paste0(contrast, ":", term))
    ))
    expect_equal(pairs[[1L]]$shared_block_index, 1L)
  }
})

test_that("two columns that sort to the same sum must hold the same values", {
  skip_if_not_installed("glmmTMB")
  data <- prepare_dyad_data(
    dyads_ild[dyads_ild$diaryday < 4, ],
    dyad = coupleID,
    member = personID,
    role = gender,
    time = diaryday,
    keep_compositions = "female-female",
    seed = 123
  )
  data$a <- data$.member_contrast_arbitrary
  data$b <- data$.member_contrast_arbitrary
  # A column whose name reads like the sum, but with other values.
  data[["I(b + a)"]] <- data$.member_contrast_arbitrary
  model <- suppressWarnings(glmmTMB::glmmTMB(
    closeness ~ `I(b + a)` + (1 | coupleID) + (0 + I(a + b) | coupleID),
    data = data
  ))
  expect_error(
    recover_exchangeable_covariance(model, block_pairings = list(
      shared_block = "(1 | coupleID)",
      difference_block = "(0 + I(a + b) | coupleID)",
      difference_indicator = "I(a + b)"
    )),
    paste0("The model-frame columns `I(b + a)` and `I(a + b)` hold different ",
      "values, but matching reads them as the same sum."),
    fixed = TRUE
  )

  # Columns with the same values, apart from rounding, are fine.
  set.seed(1)
  data$x1 <- stats::rnorm(nrow(data))
  data$x2 <- stats::rnorm(nrow(data))
  data$x3 <- stats::rnorm(nrow(data))
  model <- suppressWarnings(glmmTMB::glmmTMB(
    closeness ~ I(x1 + x2 + x3) + I(x3 + x2 + x1):diaryday + (1 | coupleID) +
      (0 + .member_contrast_arbitrary | coupleID),
    data = data
  ))
  expect_no_error(suppressWarnings(recover_exchangeable_covariance(model)))
})

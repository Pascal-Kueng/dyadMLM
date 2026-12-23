test_that("backend adapters return aligned common block records", {
  skip_if_not_installed("glmmTMB")
  skip_if_not_installed("brms")

  data <- expand.grid(
    member = c(-1, 1),
    day = 0:2,
    coupleID = seq_len(20)
  )
  data <- data[order(data$coupleID, data$day, data$member), ]
  data$coupleID <- factor(data$coupleID)
  data$familyID <- factor((as.integer(data$coupleID) - 1L) %/% 4L + 1L)
  data$idiff <- data$member
  data$shared2 <- 1
  data$diff2 <- data$member
  set.seed(123)
  data$outcome <- stats::rnorm(nrow(data))

  glmm_model <- suppressWarnings(glmmTMB::glmmTMB(
    outcome ~ 1 +
      (1 + day | coupleID) +
      (0 + idiff + idiff:day || coupleID) +
      (0 + shared2 | familyID) +
      homdiag(0 + diff2 | familyID),
    dispformula = ~0,
    data = data
  ))
  brms_model <- brms::brm(
    outcome ~ 1 +
      (1 + day | coupleID) +
      (0 + idiff + idiff:day || coupleID) +
      (0 + shared2 | familyID) +
      (0 + diff2 || familyID),
    data = data,
    empty = TRUE
  )

  couple_names <- c("Intercept", "day", "idiff", "idiff:day")
  couple_sd <- matrix(
    seq(1, 1.7, length.out = 8),
    nrow = 2,
    dimnames = list(NULL, couple_names)
  )
  couple_cov <- array(
    0,
    dim = c(2, 4, 4),
    dimnames = list(NULL, couple_names, couple_names)
  )
  for (i in seq_along(couple_names)) {
    couple_cov[, i, i] <- couple_sd[, i]^2
  }
  couple_cov[, 1, 2] <- 0.2
  couple_cov[, 2, 1] <- 0.2

  family_names <- c("shared2", "diff2")
  family_sd <- matrix(
    seq(0.5, 0.8, length.out = 4),
    nrow = 2,
    dimnames = list(NULL, family_names)
  )

  brms_blocks <- testthat::with_mocked_bindings(
    brms_extract_exchangeable_residual_blocks(brms_model),
    VarCorr = function(...) {
      list(
        coupleID = list(sd = couple_sd, cov = couple_cov),
        familyID = list(sd = family_sd)
      )
    },
    .package = "brms"
  )
  glmm_blocks <- glmmTMB_extract_exchangeable_residual_blocks(glmm_model)

  expect_named(
    glmm_blocks,
    c(
      "backend", "blocks", "group_ids", "residual_variance",
      "residual_obstacles", "residual_changes", "has_single_answers"
    )
  )
  expect_named(brms_blocks, names(glmm_blocks))
  expect_length(glmm_blocks$blocks, 4)
  expect_length(brms_blocks$blocks, 4)
  expect_equal(glmm_blocks$group_ids, brms_blocks$group_ids)
  expect_equal(
    unname(lengths(glmm_blocks$group_ids)),
    rep(nrow(data), 2L)
  )
  expect_equal(
    as.vector(table(glmm_blocks$group_ids$coupleID)),
    rep(6L, 20L)
  )

  # The column values of the coefficients, one row per fitted row.
  for (blocks in list(glmm_blocks$blocks, brms_blocks$blocks)) {
    expect_equal(
      unname(blocks[[2L]]$values),
      cbind(data$idiff, data$idiff * data$day),
      ignore_attr = TRUE
    )
  }

  descriptor <- function(block) {
    block[c("group", "coefficients")]
  }
  expect_equal(
    lapply(glmm_blocks$blocks, descriptor),
    lapply(brms_blocks$blocks, descriptor)
  )
  expect_equal(
    lapply(glmm_blocks$blocks, names),
    lapply(brms_blocks$blocks, names)
  )

  for (i in seq_along(glmm_blocks$blocks)) {
    expect_equal(dim(glmm_blocks$blocks[[i]]$covariance)[1L], 1L)
    expect_equal(dim(brms_blocks$blocks[[i]]$covariance)[1L], 2L)
    expect_equal(
      dim(glmm_blocks$blocks[[i]]$covariance)[2:3],
      dim(brms_blocks$blocks[[i]]$covariance)[2:3]
    )
  }
  expect_equal(
    unname(brms_blocks$blocks[[1L]]$covariance),
    unname(couple_cov[, 1:2, 1:2, drop = FALSE])
  )
  expect_equal(
    unname(brms_blocks$blocks[[2L]]$covariance),
    unname(couple_cov[, 3:4, 3:4, drop = FALSE])
  )
  expect_equal(
    unname(brms_blocks$blocks[[3L]]$covariance[, 1L, 1L]),
    family_sd[, 1L]^2
  )
  expect_equal(
    unname(brms_blocks$blocks[[4L]]$covariance[, 1L, 1L]),
    family_sd[, 2L]^2
  )
})

test_that("glmmTMB extractor warns about non-conditional random effects", {
  skip_if_not_installed("glmmTMB")

  model <- suppressWarnings(glmmTMB::glmmTMB(
    count ~ 1 + (1 | site),
    ziformula = ~1 + (1 | site),
    family = poisson(),
    data = glmmTMB::Salamanders
  ))

  expect_warning(
    extracted <- glmmTMB_extract_exchangeable_residual_blocks(model),
    "does not include the random effects in these parts of the model: zero-inflation.",
    fixed = TRUE
  )
  expect_length(extracted$blocks, 1L)
  expect_equal(extracted$blocks[[1L]]$group, "site")
})

test_that("unsupported brms random-effect structures fail clearly", {
  skip_if_not_installed("brms")

  data <- data.frame(
    outcome = stats::rnorm(20),
    second_outcome = stats::rnorm(20),
    couple = factor(rep(seq_len(10), each = 2)),
    time = rep(0:1, 10),
    role = factor(rep(rep(c("a", "b"), each = 5), each = 2))
  )

  multivariate <- brms::brm(
    brms::bf(outcome ~ 1 + (1 | couple)) +
      brms::bf(second_outcome ~ 1 + (1 | couple)) +
      brms::set_rescor(FALSE),
    data = data,
    empty = TRUE
  )
  expect_error(
    brms_extract_exchangeable_residual_blocks(multivariate),
    "models with one outcome",
    fixed = TRUE
  )

  linked <- brms::brm(
    outcome ~ 1 + (1 | block | couple) + (0 + time | block | couple),
    data = data,
    empty = TRUE
  )
  expect_error(
    brms_extract_exchangeable_residual_blocks(linked),
    "linked by the same `|ID|` label",
    fixed = TRUE
  )

  relatedness <- diag(nlevels(data$couple))
  dimnames(relatedness) <- list(levels(data$couple), levels(data$couple))
  formulas <- list(
    outcome ~ 1 + (1 + time | gr(couple, by = role)),
    outcome ~ 1 + (1 | gr(couple, cov = relatedness)),
    outcome ~ 1 + (1 | gr(couple, dist = "student"))
  )
  options <- c("by = ...", "cov = ...", "dist = \"student\"")
  for (i in seq_along(formulas)) {
    grouped <- brms::brm(
      formulas[[i]], data = data, data2 = list(relatedness = relatedness), empty = TRUE
    )
    error <- expect_error(
      brms_extract_exchangeable_residual_blocks(grouped),
      paste0("can't use random effects with `gr(..., ", options[[i]], ")`."),
      fixed = TRUE
    )
    # The formulas of the vignette hold only with `by`.
    expect_identical(
      grepl("back-transform", conditionMessage(error), fixed = TRUE), i == 1L
    )
  }
})

test_that("brms ignores non-mean random effects", {
  skip_if_not_installed("brms")

  data <- data.frame(
    outcome = stats::rnorm(20),
    couple = factor(rep(seq_len(10), each = 2)),
    time = rep(0:1, 10)
  )
  model <- brms::brm(
    brms::bf(
      outcome ~ 1 + (1 + time | mean | couple),
      sigma ~ 1 + (1 | scale | couple)
    ),
    data = data,
    empty = TRUE
  )

  names <- c("Intercept", "time", "sigma_Intercept")
  sd <- matrix(1, nrow = 2, ncol = 3, dimnames = list(NULL, names))
  covariance <- array(
    0,
    dim = c(2, 3, 3),
    dimnames = list(NULL, names, names)
  )
  for (i in seq_along(names)) {
    covariance[, i, i] <- 1
  }

  expect_warning(
    blocks <- testthat::with_mocked_bindings(
      brms_extract_exchangeable_residual_blocks(model),
      VarCorr = function(...) {
        list(couple = list(sd = sd, cov = covariance))
      },
      posterior_epred = function(...) matrix(1, 2L, nrow(data)),
      .package = "brms"
    ),
    "does not include the random effects for other parameters than",
    fixed = TRUE
  )
  expect_length(blocks$blocks, 1L)
  expect_equal(blocks$blocks[[1L]]$coefficients, c("(Intercept)", "time"))
})

test_that("a brms `unstr()` term gives a message", {
  skip_if_not_installed("brms")

  data <- data.frame(
    outcome = stats::rnorm(20),
    couple = factor(rep(seq_len(10), each = 2)),
    position = rep(c("a", "b"), 10)
  )
  model <- brms::brm(
    outcome ~ 1 + unstr(time = position, gr = couple),
    data = data,
    empty = TRUE
  )

  # The model has no random-effect blocks, so the function still stops.
  expect_message(
    expect_error(
      recover_exchangeable_covariance(model, dyad = couple),
      "The model has no random effects that this function can use.",
      fixed = TRUE
    ),
    "does not include the residual correlations from `unstr()`",
    fixed = TRUE
  )
})

test_that("the SD-correlation representation handles boundaries explicitly", {
  varcov <- array(matrix(c(1.5, 0.9, 0.9, 1.5), 2), dim = c(1, 2, 2))
  sdcor <- covariance_array_to_sdcor(varcov)
  expect_equal(unname(diag(sdcor[1, , ])), rep(sqrt(1.5), 2))
  expect_equal(sdcor[1, 1, 2], 0.6)
  expect_equal(sdcor[1, 2, 1], 0.6)

  zero_variance <- array(
    matrix(c(0, 0, 0, 1), 2),
    dim = c(1, 2, 2)
  )
  zero_sdcor <- covariance_array_to_sdcor(zero_variance)
  expect_equal(diag(zero_sdcor[1, , ]), c(0, 1))
  expect_true(is.na(zero_sdcor[1, 1, 2]))
  expect_true(is.na(zero_sdcor[1, 2, 1]))

  zero_variance[1, 2, 2] <- NaN
  expect_error(
    covariance_array_to_sdcor(zero_variance),
    "are missing or infinite",
    fixed = TRUE
  )
})

test_that("the public function returns member-level glmmTMB matrices", {
  skip_if_not_installed("glmmTMB")

  marker <- ".member_contrast_assumed_exchangeable_arbitrary"
  data <- expand.grid(member = c(-1, 1), coupleID = seq_len(30))
  data$coupleID <- factor(data$coupleID)
  data[[marker]] <- data$member
  set.seed(456)
  data$outcome <- stats::rnorm(nrow(data))

  model <- suppressWarnings(glmmTMB::glmmTMB(
    outcome ~ 1 + (1 | coupleID) +
      (0 + .member_contrast_assumed_exchangeable_arbitrary || coupleID),
    dispformula = ~0,
    data = data
  ))
  result <- recover_exchangeable_covariance(model, dyad = coupleID)
  extracted <- glmmTMB_extract_exchangeable_residual_blocks(model)
  shared_variance <- extracted$blocks[[1L]]$covariance[1L, 1L, 1L]
  difference_variance <- extracted$blocks[[2L]]$covariance[1L, 1L, 1L]
  member_variance <- shared_variance + difference_variance
  member_covariance <- shared_variance - difference_variance

  expect_s3_class(result, "exchangeable_covariance")
  expect_length(result, 1L)
  expect_named(
    result[[1L]],
    c(
      "composition",
      "level",
      "shared_blocks",
      "difference_blocks",
      "member_blocks",
      "varcov",
      "sdcor",
      "is_fixed",
      "shared_only_terms",
      "difference_only_terms"
    )
  )
  expect_true(is.matrix(result[[1L]]$varcov))
  expect_true(is.matrix(result[[1L]]$sdcor))
  expect_equal(
    unname(result[[1L]]$varcov),
    matrix(
      c(
        member_variance, member_covariance,
        member_covariance, member_variance
      ),
      2L
    )
  )
  expect_equal(
    unname(diag(result[[1L]]$sdcor)),
    rep(sqrt(member_variance), 2L)
  )
  expect_equal(
    result[[1L]]$sdcor[1L, 2L],
    member_covariance / member_variance
  )
  expect_named(result, "covariance_1")
  expect_identical(result[[1L]]$shared_blocks, extracted$blocks[[1L]]$term)
  expect_identical(result[[1L]]$difference_blocks, extracted$blocks[[2L]]$term)
})

test_that("the rules for a singular fit flag the right terms", {
  skip_if_not_installed("glmmTMB")

  set.seed(170)
  frame <- data.frame(
    outcome = stats::rnorm(200),
    slope = 100 * stats::rnorm(200)
  )
  sizes <- tibble::tibble(term = c("(Intercept)", "slope"), scale = c(1, 100))
  model <- glmmTMB::glmmTMB(outcome ~ slope, data = frame)
  tiny <- 0.001 * stats::sd(frame$outcome)
  # Rows and columns: both terms of member 1, then both terms of member 2.
  terms <- c("(Intercept)", "slope")
  warn <- function(intercept_sd, slope_sd, partner_correlation = 0.5,
                   shared_only_terms = character()) {
    sdcor <- matrix(0.5, nrow = 4, ncol = 4)
    diag(sdcor) <- c(intercept_sd, slope_sd, intercept_sd, slope_sd)
    sdcor[1, 3] <- partner_correlation
    rownames(sdcor) <- c(paste("member_1:", terms), paste("member_2:", terms))
    pair <- list(
      sdcor = sdcor,
      shared_only_terms = shared_only_terms,
      difference_only_terms = character()
    )
    covariances <- list(covariance_1 = list(coefficients = sizes))
    warn_about_singular_fit(model, list(covariance_1 = pair), covariances)
  }

  expect_no_warning(warn(0.5, 0.5))

  # 1. Practically zero SD
  expect_warning(
    warn(tiny, 0.5),
    "`(Intercept)` in `covariance_1`: This random effect explains almost no variation",
    fixed = TRUE
  )
  # A slope counts with the size of its predictor: 0.001 x 100 is not small.
  expect_no_warning(warn(0.5, tiny))
  expect_warning(
    warn(0.5, tiny / 100),
    "`slope` in `covariance_1`: This random effect explains almost no variation",
    fixed = TRUE
  )

  # 2. Partner correlation of +1 or -1
  expect_warning(
    warn(0.5, 0.5, partner_correlation = 1),
    "The partner correlation is almost +1. This means that the two members hardly differ in it",
    fixed = TRUE
  )
  expect_warning(
    warn(0.5, 0.5, partner_correlation = -0.9999),
    "The partner correlation is almost -1. This means that the shared random effect is almost zero",
    fixed = TRUE
  )
  # A term left out of the difference block is at +1 by design.
  expect_no_warning(warn(
    0.5, 0.5, partner_correlation = 1, shared_only_terms = "(Intercept)"
  ))
})

test_that("a random effect near zero is flagged on the link scale", {
  set.seed(229)
  frame <- data.frame(count = stats::rpois(200, lambda = 5) + 1)
  terms <- c("(Intercept)", "slope")
  sizes <- tibble::tibble(term = terms, scale = c(1, 100))
  find_warnings <- function(family, intercept_sd, slope_sd) {
    # Only the family is read from the model.
    model <- stats::glm(count ~ 1, data = frame, family = family)
    sdcor <- matrix(0.5, nrow = 4, ncol = 4)
    diag(sdcor) <- c(intercept_sd, slope_sd, intercept_sd, slope_sd)
    rownames(sdcor) <- c(paste("member_1:", terms), paste("member_2:", terms))
    return(testthat::capture_warnings(warn_about_singular_fit(
      model,
      list(covariance_1 = list(sdcor = sdcor)),
      list(covariance_1 = list(coefficients = sizes)),
      frame
    )))
  }

  expect_length(find_warnings(stats::poisson(), 0.02, 0.02), 0L)
  expect_match(
    find_warnings(stats::poisson(), 0.005, 0.02),
    "`(Intercept)` in `covariance_1`: This random effect is estimated to be almost zero.",
    fixed = TRUE
  )
  # A slope counts with the size of its predictor.
  expect_length(find_warnings(stats::poisson(), 0.02, 0.005), 0L)
  expect_match(
    find_warnings(stats::poisson(), 0.02, 0.00005),
    "`slope` in `covariance_1`: This random effect is estimated to be almost zero.",
    fixed = TRUE
  )
  # The inverse of the outcome has no fixed scale.
  expect_length(find_warnings(stats::Gamma("inverse"), 0.005, 0.02), 0L)
})

test_that("a count model without dependence between partners gives a warning", {
  skip_if_not_installed("glmmTMB")
  data <- suppressMessages(prepare_dyad_data(
    dyads_nbinom_cross,
    dyad = coupleID,
    member = personID,
    role = gender,
    predictors = stress,
    add_apim_gmc_predictors = TRUE,
    keep_compositions = "male-male",
    seed = 123
  ))
  model <- glmmTMB::glmmTMB(
    conflict_count ~ 1 + .stress_gmc_actor + .stress_gmc_partner +
      us(1 | coupleID) + us(0 + .member_contrast_arbitrary | coupleID),
    family = glmmTMB::nbinom2(),
    data = data
  )
  # Both variances are zero, so any partner correlation can come out.
  expect_warning(
    recover_exchangeable_covariance(model, dyad = coupleID),
    "`(Intercept)` in `covariance_1`: This random effect is estimated to be almost zero.",
    fixed = TRUE
  )
})

test_that("a random effect near zero is flagged for a level of a factor", {
  skip_if_not_installed("glmmTMB")
  data <- expand.grid(member = c(-1, 1), day = 1:6, coupleID = seq_len(80))
  data$phase <- factor(ifelse(data$day <= 3, "A", "B"))
  data$.member_contrast_arbitrary <- data$member
  set.seed(1)
  couple_effect <- stats::rnorm(80, sd = 0.6)[data$coupleID]
  member_effect <- data$member * stats::rnorm(80, sd = 0.4)[data$coupleID]
  data$count <- stats::rpois(nrow(data), exp(1 + couple_effect + member_effect))
  # Nobody differs in phase B.
  data$count[data$phase == "B"] <- 3
  model <- suppressWarnings(glmmTMB::glmmTMB(
    count ~ phase + diag(0 + phase | coupleID) +
      diag(0 + .member_contrast_arbitrary:phase | coupleID),
    family = stats::poisson(), data = data
  ))
  warnings <- testthat::capture_warnings(
    recover_exchangeable_covariance(model, dyad = coupleID)
  )
  expect_length(warnings, 1L)
  expect_match(
    warnings,
    "`phaseB` in `covariance_1`: This random effect is estimated to be almost zero.",
    fixed = TRUE
  )
  expect_no_match(warnings, "phaseA", fixed = TRUE)
})

test_that("singular fits of diary models are flagged", {
  skip_if_not_installed("glmmTMB")

  recover_from_diary <- function(stable_dyad_sd) {
    data <- expand.grid(day = 1:8, member = c(-1, 1), coupleID = seq_len(60))
    data$coupleID <- factor(data$coupleID)
    data$couple_day <- interaction(data$coupleID, data$day)
    data$.member_contrast_arbitrary <- data$member
    set.seed(2)
    dyad_effect <- stats::rnorm(60, 0, stable_dyad_sd)
    day_effect <- stats::rnorm(nlevels(data$couple_day), 0, 0.6)
    data$outcome <- dyad_effect[as.integer(data$coupleID)] +
      day_effect[as.integer(data$couple_day)] +
      stats::rnorm(nrow(data), 0, 0.8)
    model <- suppressWarnings(glmmTMB::glmmTMB(
      outcome ~ 1 + us(1 | coupleID) +
        us(0 + .member_contrast_arbitrary | coupleID) +
        us(1 | couple_day) + us(0 + .member_contrast_arbitrary | couple_day),
      dispformula = ~0, data = data
    ))
    recover_exchangeable_covariance(model, dyad = coupleID)
  }

  # No stable dyad-level variance at all.
  expect_warning(
    recover_from_diary(stable_dyad_sd = 0),
    "`(Intercept)` in `covariance_1`: This random effect explains almost no variation",
    fixed = TRUE
  )
  # Stable dyad-level variance, but no stable differences between members.
  expect_warning(
    recover_from_diary(stable_dyad_sd = 1),
    "`(Intercept)` in `covariance_1`: The partner correlation is almost +1",
    fixed = TRUE
  )
})

test_that("a time-structured term outside the pairs is flagged", {
  skip_if_not_installed("glmmTMB")

  data <- expand.grid(member = c(-1, 1), day = 1:8, coupleID = seq_len(40))
  data$coupleID <- factor(data$coupleID)
  data$personID <- interaction(data$coupleID, data$member)
  data$couple_day <- interaction(data$coupleID, data$day)
  data$.member_contrast_arbitrary <- data$member
  set.seed(199)
  # Each person's noise carries over to the next day.
  persistent <- stats::ave(
    stats::rnorm(nrow(data)), data$personID,
    FUN = function(noise) stats::filter(noise, 0.7, method = "recursive")
  )
  data$outcome <- stats::rnorm(80)[as.integer(data$personID)] +
    stats::rnorm(nrow(data)) + persistent +
    stats::rnorm(40)[as.integer(data$coupleID)] +
    stats::rnorm(nlevels(data$couple_day))[as.integer(data$couple_day)]
  model_formula <- outcome ~ 1 + us(1 | coupleID) +
    us(0 + .member_contrast_arbitrary | coupleID) +
    us(1 | couple_day) + us(0 + .member_contrast_arbitrary | couple_day)

  # Without a time-structured term, the pairs hold the whole residual.
  base_model <- suppressWarnings(glmmTMB::glmmTMB(
    model_formula, dispformula = ~0, data = data
  ))
  expect_no_warning(recover_exchangeable_covariance(base_model, dyad = coupleID))

  # The AR(1) variance is outside the same-day pair.
  ar1_model <- suppressWarnings(glmmTMB::glmmTMB(
    update(model_formula, . ~ . + ar1(0 + factor(day) | personID)),
    dispformula = ~0, data = data
  ))
  expect_message(
    expect_no_warning(
      recover_exchangeable_covariance(ar1_model, dyad = coupleID)
    ),
    "do not include `ar1(0 + factor(day) | personID)`",
    fixed = TRUE
  )
})

# Fit the same AR(1) terms twice, with the factor column day_f and with
# factor(diaryday) in the formula. Five diary days keep the fits fast.
fit_ar1_day_factor_models <- function(ar1_terms, keep_compositions) {
  data <- prepare_dyad_data(
    dyads_ild[dyads_ild$diaryday < 5, ],
    dyad = coupleID,
    member = personID,
    role = gender,
    time = diaryday,
    keep_compositions = keep_compositions,
    seed = 123
  )
  data$day_f <- factor(data$diaryday)

  models <- list()
  for (day_term in c("day_f", "factor(diaryday)")) {
    formula <- stats::as.formula(paste(
      "closeness ~ 1 +",
      gsub("day_f", day_term, ar1_terms, fixed = TRUE)
    ))
    models[[day_term]] <- glmmTMB::glmmTMB(
      formula,
      dispformula = ~0,
      control = glmmTMB::glmmTMBControl(
        zerodisp_val = log(0.001 * stats::sd(data$closeness))
      ),
      data = data
    )
  }
  return(models)
}

test_that("AR(1) terms with factor() in the formula pair like a factor column", {
  skip_if_not_installed("glmmTMB")
  models <- fit_ar1_day_factor_models(
    "ar1(0 + day_f | coupleID) +
      ar1(0 + .member_contrast_arbitrary:day_f | coupleID)",
    keep_compositions = "female-female"
  )

  column_result <- recover_exchangeable_covariance(
    models[["day_f"]],
    dyad = coupleID
  )
  inline_result <- recover_exchangeable_covariance(
    models[["factor(diaryday)"]],
    dyad = coupleID
  )
  expect_identical(dim(inline_result$covariance_1$varcov), c(10L, 10L))
  expect_equal(
    unname(inline_result$covariance_1$varcov),
    unname(column_result$covariance_1$varcov),
    tolerance = 1e-6
  )
})

test_that("composition AR(1) terms with factor() in the formula are paired", {
  skip_if_not_installed("glmmTMB")
  female_sum <- "I(.is_female_x_male_female + .is_female_x_male_male)"
  models <- fit_ar1_day_factor_models(
    paste0(
      "ar1(0 + .is_female_x_female:day_f | coupleID) +
        ar1(0 + .member_contrast_female_x_female_arbitrary:day_f | coupleID) +
        ar1(0 + ", female_sum, ":day_f | coupleID) +
        ar1(0 + .member_contrast_female_x_male_arbitrary:day_f | coupleID)"
    ),
    keep_compositions = c("female-female", "female-male")
  )

  column_result <- recover_exchangeable_covariance(
    models[["day_f"]],
    dyad = coupleID
  )
  inline_result <- recover_exchangeable_covariance(
    models[["factor(diaryday)"]],
    dyad = coupleID
  )
  expect_named(inline_result, c("covariance_1", "covariance_2"))
  for (pair_name in names(inline_result)) {
    expect_equal(
      unname(inline_result[[pair_name]]$varcov),
      unname(column_result[[pair_name]]$varcov),
      tolerance = 1e-6
    )
  }
})

test_that("colons in factor levels and variable names are no problem", {
  skip_if_not_installed("glmmTMB")
  data <- expand.grid(member = c(-1, 1), hour = 8:10, coupleID = seq_len(40))
  data$.member_contrast_arbitrary <- data$member
  data$slot <- sprintf("%02d:00", data$hour)
  data$hour_f <- factor(data$hour)
  set.seed(5)
  data$outcome <- stats::rnorm(nrow(data)) + stats::rnorm(40)[data$coupleID]

  # The same model three times, with other names for its coefficients.
  results <- list()
  for (day in c("hour_f", "slot", "factor(slot)")) {
    model <- suppressWarnings(glmmTMB::glmmTMB(
      stats::as.formula(paste0(
        "outcome ~ 1 + homdiag(0 + ", day, " | coupleID) + ",
        "homdiag(0 + .member_contrast_arbitrary:", day, " | coupleID)"
      )),
      dispformula = ~0,
      data = data
    ))
    result <- suppressMessages(
      recover_exchangeable_covariance(model, dyad = coupleID)
    )
    expect_length(result, 1L)
    results[[day]] <- result$covariance_1$varcov
  }
  expect_equal(dim(results$hour_f), c(6L, 6L))
  expect_identical(rownames(results$slot)[[1L]], "member_1: slot08:00")
  for (result in results[-1L]) {
    expect_equal(unname(result), unname(results$hour_f), tolerance = 1e-5)
  }
})

test_that("the public function returns fitted link-scale covariance for Poisson models", {
  skip_if_not_installed("glmmTMB")

  marker <- ".member_contrast_assumed_exchangeable_arbitrary"
  n_dyads <- 300L
  data <- expand.grid(member = c(-1, 1), coupleID = seq_len(n_dyads))
  data$coupleID <- factor(data$coupleID)
  data[[marker]] <- data$member

  set.seed(20260811)
  shared_effect <- rep(stats::rnorm(n_dyads, sd = 0.45), each = 2L)
  difference_effect <- rep(stats::rnorm(n_dyads, sd = 0.25), each = 2L)
  linear_predictor <- 1.4 + shared_effect + data[[marker]] * difference_effect
  data$count <- stats::rpois(nrow(data), lambda = exp(linear_predictor))

  model <- glmmTMB::glmmTMB(
    count ~ 1 + (1 | coupleID) +
      (0 + .member_contrast_assumed_exchangeable_arbitrary || coupleID),
    family = poisson(),
    data = data
  )

  expect_identical(model$fit$convergence, 0L)
  expect_true(model$sdr$pdHess)

  result <- recover_exchangeable_covariance(model, dyad = coupleID)
  extracted <- glmmTMB_extract_exchangeable_residual_blocks(model)
  shared_variance <- extracted$blocks[[1L]]$covariance[1L, 1L, 1L]
  difference_variance <- extracted$blocks[[2L]]$covariance[1L, 1L, 1L]
  expected_varcov <- matrix(
    c(
      shared_variance + difference_variance,
      shared_variance - difference_variance,
      shared_variance - difference_variance,
      shared_variance + difference_variance
    ),
    2L
  )

  expect_s3_class(result, "exchangeable_covariance")
  expect_equal(unname(result[[1L]]$varcov), expected_varcov)
})

test_that("exchangeable covariance results print structured pairings", {
  varcov <- matrix(
    c(1.5, 0.9, 0.9, 1.5),
    2L,
    dimnames = rep(
      list(c("member_1: (Intercept)", "member_2: (Intercept)")),
      2L
    )
  )
  sdcor <- matrix(
    c(sqrt(1.5), 0.6, 0.6, sqrt(1.5)),
    2L,
    dimnames = dimnames(varcov)
  )
  result <- structure(
    list(covariance_1 = list(
      composition = "",
      level = "coupleID",
      shared_blocks = "us(1 | coupleID)",
      difference_blocks = "us(0 + IDIFF | coupleID)",
      varcov = varcov,
      sdcor = sdcor,
      is_fixed = matrix(FALSE, 2L, 2L)
    )),
    class = c("exchangeable_covariance", "list")
  )

  printed <- capture.output(returned <- print(result))
  expect_identical(returned, result)
  expect_true(any(grepl(
    "Estimates for the members of exchangeable dyads",
    printed,
    fixed = TRUE
  )))
  expect_true(any(grepl("Shared:     us(1 | coupleID)", printed, fixed = TRUE)))
  expect_true(any(grepl(
    "Difference: us(0 + IDIFF | coupleID)",
    printed,
    fixed = TRUE
  )))
  expect_equal(sum(grepl("us(1 | coupleID)", printed, fixed = TRUE)), 1L)
  expect_true(any(grepl("Variances (diagonal) and covariances:", printed, fixed = TRUE)))
  expect_true(any(grepl(
    "Standard deviations (diagonal) and correlations:",
    printed,
    fixed = TRUE
  )))
  expect_false(any(grepl("Coefficient key", printed, fixed = TRUE)))
  expect_true(any(grepl("1 member_1: (Intercept)", printed, fixed = TRUE)))
  expect_true(any(grepl("2 member_2: (Intercept)", printed, fixed = TRUE)))
  expect_true(any(grepl("1.225", printed, fixed = TRUE)))

  varcov_only <- capture.output(print(result, "varcov"))
  expect_true(any(grepl("Variances (diagonal) and covariances:", varcov_only, fixed = TRUE)))
  expect_false(any(grepl(
    "Standard deviations (diagonal) and correlations:",
    varcov_only,
    fixed = TRUE
  )))

  sdcor_only <- capture.output(print(result, representation = "sdcor"))
  expect_false(any(grepl("Variances (diagonal) and covariances:", sdcor_only, fixed = TRUE)))
  expect_true(any(grepl(
    "Standard deviations (diagonal) and correlations:",
    sdcor_only,
    fixed = TRUE
  )))

  multiple <- structure(
    c(unclass(result), unclass(result)),
    class = c("exchangeable_covariance", "list")
  )
  names(multiple) <- c("covariance_1", "covariance_2")
  multiple[[2L]]$composition <- "female_x_male"
  multiple[[2L]]$level <- "coupleID:day"
  multiple[[2L]]$shared_blocks <- "us(1 | coupleID:day)"
  multiple[[2L]]$difference_blocks <- "us(0 + IDIFF | coupleID:day)"
  multiple_printed <- capture.output(print(multiple, representation = "varcov"))
  expect_true(any(grepl(
    "Estimates for the members of exchangeable dyads (2 results)",
    multiple_printed,
    fixed = TRUE
  )))
  first_heading <- format_title_line("Covariance 1: level coupleID")
  second_heading <- format_title_line(
    "Covariance 2: female_x_male, level coupleID:day"
  )
  expect_match(second_heading, " Covariance 2: female_x_male, level coupleID:day ")
  expect_equal(sum(multiple_printed == first_heading), 1L)
  expect_equal(sum(multiple_printed == second_heading), 1L)
  expect_false(any(grepl("Only shared", multiple_printed, fixed = TRUE)))

  # A subset keeps the class and prints like the full result.
  expect_s3_class(multiple[2], "exchangeable_covariance")
  expect_identical(multiple["covariance_2"], multiple[2])
  subset_printed <- capture.output(print(multiple[2], "sdcor"))
  expect_true(any(subset_printed == second_heading))
  expect_false(any(subset_printed == first_heading))
  expect_error(
    multiple["covariance_3"],
    paste(
      "You selected a covariance that is not in the result.",
      "Choose from `covariance_1`, `covariance_2`."
    ),
    fixed = TRUE
  )
  expect_error(multiple[3], "not in the result", fixed = TRUE)
  expect_error(multiple[NA], "not in the result", fixed = TRUE)

  # Each block gets one line for the terms fitted only there.
  one_sided <- result
  one_sided$covariance_1$shared_only_terms <- c("time", "support")
  one_sided$covariance_1$difference_only_terms <- "stress"
  one_sided_printed <- capture.output(print(one_sided, "varcov"))
  expect_true(any(
    one_sided_printed ==
      "Only shared: `time`, `support` (the same for both members, partner correlation of 1)"
  ))
  expect_true(any(
    one_sided_printed ==
      "Not shared: `stress` (partner correlation of 0 or below)"
  ))
})

test_that("printing brms results does not dump posterior draw arrays", {
  draws <- array(
    1,
    dim = c(5, 2, 2),
    dimnames = list(NULL, c("member_1", "member_2"), c("member_1", "member_2"))
  )
  result <- structure(
    list(
      covariance_1 = list(
        composition = "",
        level = "coupleID",
        shared_blocks = "(1 | coupleID)",
        difference_blocks = NULL,
        varcov = draws,
        sdcor = draws
      )
    ),
    class = c("exchangeable_covariance", "list")
  )

  printed <- capture.output(print(result, representation = "sdcor"))
  expect_true(any(grepl(
    "5 posterior draws x 2 coefficients x 2 coefficients",
    printed,
    fixed = TRUE
  )))
  expect_true(any(grepl(
    "To get the draws, use `result$covariance_1$sdcor`",
    printed,
    fixed = TRUE
  )))
  expect_false(any(grepl("Difference:", printed, fixed = TRUE)))
})

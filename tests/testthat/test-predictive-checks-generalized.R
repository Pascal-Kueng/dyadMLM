# Scalar-family fixtures adapted from simple-generalized-checks (ba2fd5e).
# These exercise backend agreement and statistic calculations, not calibration.
generalized_check_test_data <- function(family) {
  withr::local_seed(8110)
  n_dyads <- 60L
  data <- data.frame(
    dyad = factor(rep(seq_len(n_dyads), each = 2L)),
    role = factor(rep(c("female", "male"), times = n_dyads)),
    predictor = rep(c(-0.75, 0.25, 0.75, -0.25), length.out = 2L * n_dyads)
  )
  eta <- 1 + 0.25 * data$predictor + 0.15 * (data$role == "male") +
    stats::rnorm(n_dyads, sd = 0.35)[as.integer(data$dyad)]
  mu <- family$linkinv(if (family$family == "beta") eta - 1 else eta)
  n <- nrow(data)
  data$outcome <- switch(
    family$family,
    gaussian = stats::rnorm(n, mean = mu, sd = 0.3),
    poisson = , compois = , genpois = stats::rpois(n, mu),
    # Zero-truncated Poisson draws suit every truncated count family.
    truncated_nbinom1 = , truncated_nbinom2 = , truncated_compois = ,
    truncated_genpois = stats::qpois(stats::runif(n, stats::dpois(0, mu), 1), mu),
    nbinom1 = stats::rnbinom(n, mu = mu, size = mu / 0.8),
    nbinom2 = , nbinom12 = stats::rnbinom(n, mu = mu, size = 2.5),
    lognormal = stats::rlnorm(n, meanlog = log(mu), sdlog = 0.3),
    skewnormal = stats::rnorm(n, mean = mu, sd = 0.3),
    tweedie = {
      # Compound Poisson-Gamma draws with power 1.5 and dispersion 0.8.
      events <- stats::rpois(n, sqrt(mu) / 0.4)
      values <- numeric(n)
      positive <- events > 0L
      values[positive] <- stats::rgamma(
        sum(positive), shape = events[positive],
        scale = 0.4 * sqrt(mu[positive])
      )
      values
    },
    Gamma = stats::rgamma(n, shape = 5, scale = mu / 5),
    beta = stats::rbeta(n, shape1 = mu * 20, shape2 = (1 - mu) * 20)
  )
  data
}


test_that("supported scalar families and alternative links share the response-check path", {
  skip_if_not_installed("glmmTMB")
  families <- list(
    stats::gaussian(link = "log"),
    stats::poisson(link = "log"),
    stats::poisson(link = "sqrt"),
    glmmTMB::nbinom1(link = "log"),
    glmmTMB::nbinom2(link = "log"),
    glmmTMB::tweedie(link = "log"),
    stats::Gamma(link = "log"),
    glmmTMB::beta_family(link = "logit"),
    glmmTMB::beta_family(link = "probit"),
    glmmTMB::nbinom12(), glmmTMB::genpois(), glmmTMB::truncated_nbinom1(),
    glmmTMB::truncated_nbinom2(), glmmTMB::truncated_genpois(),
    glmmTMB::lognormal(), glmmTMB::skewnormal()
  )
  # Conway-Maxwell-Poisson fits take several seconds each.
  if (identical(Sys.getenv("NOT_CRAN"), "true")) {
    families <- c(families, list(glmmTMB::compois(), glmmTMB::truncated_compois()))
  }

  for (family in families) {
    data <- generalized_check_test_data(family)
    model <- glmmTMB::glmmTMB(
      outcome ~ predictor + role + (1 | dyad), data = data, family = family
    )
    expect_identical(model$fit$convergence, 0L,
                     info = paste(family$family, family$link))
    # These data leave skewness and the NB2 part of nbinom12 nearly unidentified.
    if (!family$family %in% c("skewnormal", "nbinom12")) {
      expect_true(model$sdr$pdHess, info = paste(family$family, family$link))
    }
    simulations <- simulate_dyad_responses(model, nsim = 20, seed = 459)
    center <- as.numeric(stats::predict(
      model, newdata = NULL, type = "response", re.form = NA
    ))
    expect_identical(dim(simulations$simulated_responses), c(20L, 120L))
    expect_identical(simulations$predicted_response, center)
    expect_identical(
      simulations$simulated_responses,
      t(as.matrix(stats::simulate(model, nsim = 20, seed = 459)))
    )

    # Formula and raw/centred behavior are covered by the deterministic pair tests.
    result <- check_partner_dependence(
      simulations, dyad = "dyad", role = "role", plot = FALSE
    )
    expect_identical(result$n_pairs, 60L)
    simulated_statistics <- as.matrix(result$compositions$statistics[[1]][-1, -1])
    expect_identical(dim(simulated_statistics), c(20L, 6L))
    expect_true(all(is.finite(simulated_statistics)))

    rows_by_role <- split(seq_len(nrow(data)), data$role)
    # 20 simulated datasets are too few for limits, which the check warns about.
    expect_warning(outcomes <- check_dyad_outcomes(
      simulations, dyad = "dyad", role = "role", plot = FALSE
    ), "Fewer than 39", fixed = TRUE)
    expect_s3_class(outcomes, "dyadMLM_outcome_check")
    expect_identical(outcomes$compositions[[1]]$rows, rows_by_role)
    for (statistics in outcomes$compositions[[1]]$statistics) {
      expect_true(nrow(statistics) %in% c(2L, 3L))
      expect_identical(ncol(statistics), 21L)
      expect_true(all(is.finite(statistics)))
    }
  }
})


test_that("NB2 offsets and dispersion-only missing values preserve fitted rows", {
  skip_if_not_installed("glmmTMB")
  withr::local_seed(8120)
  data <- generalized_check_test_data(glmmTMB::nbinom2())
  data$exposure <- exp(stats::runif(nrow(data), -0.4, 0.4))
  data$dispersion_predictor <- stats::rnorm(nrow(data))
  mu <- data$exposure * exp(
    1 + 0.25 * data$predictor + 0.15 * (data$role == "male") +
      stats::rnorm(60L, sd = 0.5)[as.integer(data$dyad)]
  )
  data$outcome <- stats::rnbinom(
    nrow(data), mu = mu, size = exp(1 + 0.4 * data$dispersion_predictor)
  )
  data$exposure[2L] <- NA_real_
  data$dispersion_predictor[5L] <- NA_real_
  model <- glmmTMB::glmmTMB(
    outcome ~ predictor + role + offset(log(exposure)) + (1 | dyad),
    dispformula = ~dispersion_predictor,
    family = glmmTMB::nbinom2(), data = data, na.action = stats::na.exclude
  )
  expect_identical(model$fit$convergence, 0L)
  expect_true(model$sdr$pdHess)
  simulations <- simulate_dyad_responses(model, nsim = 10, seed = 8121)
  expect_identical(simulations$model_frame, stats::model.frame(model))
  expect_identical(simulations$observed_response, data$outcome[-c(2L, 5L)])
  expect_identical(dim(simulations$simulated_responses), c(10L, 118L))
  expect_identical(simulations$predicted_response, as.numeric(stats::predict(
    model, newdata = NULL, type = "response", re.form = NA
  )))
  expect_identical(
    simulations$simulated_responses,
    t(as.matrix(stats::simulate(model, nsim = 10, seed = 8121)))
  )
  expect_warning(result <- check_partner_dependence(
    simulations, dyad = "dyad", role = "role", plot = FALSE
  ), "Omitted: 2 incomplete dyads, with IDs: 1, 3.", fixed = TRUE)
  expect_identical(result$n_pairs, 58L)
  expect_identical(result$n_incomplete_dyads, 2L)
})


test_that("sparse Poisson references retain each statistic's defined draws", {
  skip_if_not_installed("glmmTMB")
  withr::local_seed(44001)
  data <- data.frame(
    dyad = factor(rep(seq_len(40L), each = 2L)),
    role = factor(rep(c("female", "male"), times = 40L)),
    outcome = stats::rpois(80L, lambda = 0.12)
  )
  model <- glmmTMB::glmmTMB(outcome ~ role, data = data, family = stats::poisson())
  simulations <- simulate_dyad_responses(model, nsim = 199, seed = 44002)
  correlations <- apply(simulations$simulated_responses, 1L, function(values) {
    first <- values[data$role == "female"]
    second <- values[data$role == "male"]
    if (stats::sd(first) == 0 || stats::sd(second) == 0) return(NA_real_)
    stats::cor(first, second)
  })
  defined <- correlations[is.finite(correlations)]
  expect_gt(length(defined), 0L)
  expect_lt(length(defined), nrow(simulations$simulated_responses))
  expect_warning(result <- check_partner_dependence(
    simulations, dyad = dyad, role = "role", data = data,
    response = "raw", plot = FALSE
  ), "Undefined simulated summaries")
  statistics <- result$compositions$statistics[[1]]
  expect_equal(
    statistics[["Partner correlation (female and male)"]][-1],
    unname(correlations)
  )
  count <- paste0(length(defined), "/", nrow(simulations$simulated_responses))

  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  captions <- character()
  limits <- list()
  original_abline <- graphics::abline
  original_mtext <- graphics::mtext
  testthat::local_mocked_bindings(
    mtext = function(text, ...) {
      captions <<- c(captions, text)
      original_mtext(text, ...)
    },
    .package = "graphics"
  )
  testthat::local_mocked_bindings(
    abline = function(...) {
      arguments <- list(...)
      if (identical(arguments$lty, 2)) limits[[length(limits) + 1L]] <<- arguments$v
      original_abline(...)
    },
    .package = "graphics"
  )
  plot(result, ask = FALSE)
  expect_true(any(grepl(count, captions, fixed = TRUE)))
  partner_column <- match("Partner correlation (female and male)",
                          names(statistics)[-1])
  expect_equal(unname(limits[[partner_column]]),
               simulated_rank_limits(defined))
})


test_that("binary outcomes run all three checks", {
  skip_if_not_installed("glmmTMB")
  data <- generalized_check_test_data(stats::gaussian())
  withr::local_seed(8130)
  eta <- 0.25 * data$predictor + 0.3 * (data$role == "male") +
    stats::rnorm(60L, sd = 1)[as.integer(data$dyad)]
  outcome <- stats::rbinom(nrow(data), 1, stats::plogis(eta))
  responses <- list(outcome, outcome == 1, factor(c("no", "yes")[outcome + 1]))

  for (response in responses) {
    data$outcome <- response
    model <- glmmTMB::glmmTMB(
      outcome ~ predictor + role + (1 | dyad), data = data, family = stats::binomial()
    )
    expect_identical(model$fit$convergence, 0L)
    simulations <- simulate_dyad_responses(model, nsim = 200, seed = 8131)
    expect_identical(simulations$observed_response, as.numeric(outcome))
    expect_identical(dim(simulations$simulated_responses), c(200L, 120L))
    expect_true(all(simulations$simulated_responses %in% c(0, 1)))
    # glmmTMB returns successes and failures; the successes are the 0/1 draws.
    native <- stats::simulate(model, nsim = 200, seed = 8131)
    native[] <- lapply(native, function(draw) draw[, 1])
    expect_identical(simulations$simulated_responses, t(as.matrix(native)))
    expect_identical(simulations$predicted_response, as.numeric(stats::predict(
      model, newdata = NULL, type = "response", re.form = NA
    )))
    expect_true(attr(simulations, "dyadMLM")$free_conditional_intercept)
  }

  # All three response types give the same draws, so run the checks once.
  dependence <- check_partner_dependence(
    simulations, dyad = "dyad", role = "role", plot = FALSE
  )
  expect_identical(dependence$n_pairs, 60L)
  expect_true(all(is.finite(as.matrix(dependence$compositions$statistics[[1]][, -1]))))

  residuals <- check_dyad_residuals(simulations, dyad = "dyad", role = "role", plot = FALSE)
  expect_identical(dim(residuals$pit), c(120L, 201L))
  expect_true(all(residuals$pit > 0 & residuals$pit < 1))

  outcomes <- check_dyad_outcomes(simulations, dyad = "dyad", role = "role", plot = FALSE)
  expect_identical(outcomes$compositions[[1]]$distribution$labels, c("no", "yes"))
  for (statistics in outcomes$compositions[[1]]$statistics) {
    expect_identical(rownames(statistics), c("Response SD", "Largest absolute deviation"))
  }
})


test_that("binomial factor outcomes need exactly two levels", {
  skip_if_not_installed("glmmTMB")
  data <- data.frame(outcome = factor(rep(c("no", "maybe", "yes"), 10)))
  model <- glmmTMB::glmmTMB(outcome ~ 1, data = data, family = stats::binomial())
  expect_error(
    simulate_dyad_responses(model, nsim = 2),
    "A factor outcome in a binomial model must have exactly two levels.",
    fixed = TRUE
  )
})


test_that("grouped binomial responses and proportions are not supported", {
  skip_if_not_installed("glmmTMB")
  data <- data.frame(successes = c(1, 3, 2, 5, 4, 7), trials = rep(10, 6))
  message <- "Binomial models are supported only for one 0/1 outcome per row."
  model <- glmmTMB::glmmTMB(
    cbind(successes, trials - successes) ~ 1, data = data, family = stats::binomial()
  )
  expect_error(simulate_dyad_responses(model, nsim = 2), message, fixed = TRUE)

  # glmmTMB warns about non-integer successes for unweighted proportions.
  model <- suppressWarnings(glmmTMB::glmmTMB(
    successes / trials ~ 1, data = data, family = stats::binomial()
  ))
  expect_error(simulate_dyad_responses(model, nsim = 2), message, fixed = TRUE)
  model <- glmmTMB::glmmTMB(
    successes / trials ~ 1, weights = trials, data = data, family = stats::binomial()
  )
  expect_error(simulate_dyad_responses(model, nsim = 2), message, fixed = TRUE)
})

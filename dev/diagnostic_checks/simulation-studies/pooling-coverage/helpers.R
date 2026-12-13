# Closed-form maximum likelihood for two exchangeable compositions, each with its
# own intercept. In every matrix, a column is one dataset and a row one dyad.
#
# Within a dyad, the sum and the difference of the two members' responses are
# independent. Their variances, 2 sigma^2 (1 + rho) and 2 sigma^2 (1 - rho), map
# one-to-one to the member SD sigma and the partner correlation rho. So maximum
# likelihood can work with sums and differences.

# Dyad sums and differences for one composition with a true intercept of 0.
simulate_composition <- function(dyads, datasets, member_sd, correlation) {
  first <- matrix(rnorm(dyads * datasets), dyads)
  second <- correlation * first + sqrt(1 - correlation^2) * matrix(rnorm(dyads * datasets), dyads)
  list(sums = member_sd * (first + second), differences = member_sd * (first - second))
}

# Fits the separate and the pooled model to each dataset. Returns the difference
# between the small and the large composition's intercepts, its SE under each
# model, and the likelihood-ratio test of the pooled against the separate model.
fit_closed_form <- function(small, large) {
  # 1. Separate model: each composition has its own sum and difference variance.
  #    An intercept is half the mean sum, so its variance is the sum variance / (4 n).
  small_dyads <- nrow(small$sums)
  large_dyads <- nrow(large$sums)
  small_sum_mean <- colMeans(small$sums)
  large_sum_mean <- colMeans(large$sums)
  small_sum_variance <- colMeans(small$sums^2) - small_sum_mean^2
  large_sum_variance <- colMeans(large$sums^2) - large_sum_mean^2
  small_difference_variance <- colMeans(small$differences^2)
  large_difference_variance <- colMeans(large$differences^2)

  # 2. Pooled model: the same intercepts, but one sum and one difference variance
  #    for all dyads, so each is the dyad-weighted mean of the separate ones.
  small_share <- small_dyads / (small_dyads + large_dyads)
  pooled_sum_variance <- small_share * small_sum_variance + (1 - small_share) * large_sum_variance
  pooled_difference_variance <- small_share * small_difference_variance +
    (1 - small_share) * large_difference_variance

  # 3. Likelihood ratio. Up to a constant shared by both models, a composition adds
  #    -n / 2 * (log(sum variance) + log(difference variance)) to the maximum
  #    log-likelihood.
  pooled_product <- pooled_sum_variance * pooled_difference_variance
  likelihood_ratio <-
    small_dyads * log(pooled_product / (small_sum_variance * small_difference_variance)) +
    large_dyads * log(pooled_product / (large_sum_variance * large_difference_variance))

  tibble::tibble(
    contrast = (small_sum_mean - large_sum_mean) / 2,
    se_pooled = sqrt(pooled_sum_variance / 4 * (1 / small_dyads + 1 / large_dyads)),
    se_separate = sqrt(small_sum_variance / (4 * small_dyads) +
      large_sum_variance / (4 * large_dyads)),
    likelihood_ratio = likelihood_ratio,
    p_value = pchisq(likelihood_ratio, df = 2, lower.tail = FALSE)
  )
}

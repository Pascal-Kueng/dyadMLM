# Public interface ------------------------------------------------------------

#' Recover member-level covariance from exchangeable random-effect blocks
#'
#' Models for exchangeable dyads split random effects into a shared part and a
#' member-difference part, which are hard to interpret. This function turns them
#' back into the variances of the two members and the covariance between them.
#' The result is on the fitted random effects' linear-predictor scale.
#' In non-Gaussian models, it therefore describes a Gaussian latent covariance,
#' not response-scale residual covariance. For the model specification,
#' derivation, and interpretation, see the
#' [exchangeable APIM vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#exchangeable-residual-structure).
#'
#' @param model A fitted `glmmTMB` or single-response `brmsfit` model. For
#'   `glmmTMB`, only conditional-model random effects are processed.
#' @param dyad Column that identifies the dyads, such as `coupleID`.
#' @param member_contrast Names of your own member contrasts, as a character
#'   vector. A member contrast is `1` for one member and `-1` for the other, and
#'   `0` for dyads of other compositions. The contrasts that
#'   [prepare_dyad_data()] adds are found without this argument.
#' @param posterior For `brms` models, return posterior `"mean"` matrices
#'   (default), `"median"` matrices, or full posterior `"draws"`. Ignored for
#'   `glmmTMB` models.
#' @param data The data used to fit the model. Needed when the model formula does
#'   not use the `dyad` column or a member contrast, for example because you left
#'   out all difference blocks.
#'
#' @details
#' If the model uses the member contrasts from [prepare_dyad_data()], the model and
#' the dyad column are usually enough:
#'
#' ```r
#' result <- dyadMLM::recover_exchangeable_covariance(model, dyad = coupleID)
#' print(result)
#' ```
#'
#' A block or slope with a member contrast is a difference block, any other block
#' of the dyad is a shared block. The function adds up all blocks of the same
#' level, such as the couple or the couple on one day. You can therefore also split
#' a block, for example to leave out the correlation between two slopes.
#'
#' Terms are compared by name, so write them the same way in every block. For
#' example, `x:day` and `I(x * day)` count as two terms.
#'
#' For your own contrast:
#'
#' ```r
#' # us(1 + time | coupleID) + us(0 + my_diff + my_diff:time | coupleID)
#' recover_exchangeable_covariance(
#'   model,
#'   dyad = coupleID,
#'   member_contrast = "my_diff"
#' )
#' ```
#'
#' To fit a distinguishable composition as exchangeable, for example to test
#' whether it is distinguishable with [compare_nested_models()], add up its role
#' indicators in the shared block and use its member contrast in the difference
#' block:
#'
#' ```r
#' us(0 + I(.is_female_x_male_female + .is_female_x_male_male) | coupleID) +
#'   us(0 + .member_contrast_female_x_male_arbitrary | coupleID)
#' ```
#'
#' To pool compositions, add up their indicators in the shared block and their
#' member contrasts in the difference block:
#'
#' ```r
#' us(0 + I(.is_female_x_female + .is_male_x_male) | coupleID) +
#'   us(0 + I(.member_contrast_female_x_female_arbitrary +
#'            .member_contrast_male_x_male_arbitrary) | coupleID)
#' ```
#'
#' @section What omitted blocks and terms mean:
#' You can leave out terms, or a whole shared or difference block. The result
#' then shows the model as it was fitted, and a warning names what is missing, in
#' case you left it out by accident:
#'
#' - If only a shared block has the term, both members have the same random effect.
#'   Their correlation is `1`.
#' - If only a difference block has it, the members have opposite random effects.
#'   Their correlation is `-1`.
#' - If only a block such as `(1 | personID)` has it, the members' effects are
#'   unrelated. Their correlation is `0`.
#'
#' A block such as `(1 | personID)` or a residual variance also counts as the
#' difference part of its terms. There is no warning then.
#'
#' See the example in the
#' [exchangeable APIM vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#fitted-constraints-and-omitted-blocks).
#'
#' @section Which blocks count:
#' - Blocks that group by dyad, or by a part of a dyad such as `coupleID:day`,
#'   count as shared and difference blocks. Each such level gets its own result.
#' - Blocks that never group the two members together, such as `(1 | personID)`,
#'   add to each member's own variance, but not to the covariance between them.
#'   If no block of the dyad has the same terms, they are left out, and a message
#'   names them.
#' - Blocks that group members together with other dyads, such as `(1 | school)`,
#'   are left out, and a message names them. The result is then the covariance
#'   beyond these blocks.
#' - If a composition has no data for a day, its result has no term for that day.
#' - Only dyads with a member contrast are described. Role-specific blocks of
#'   distinguishable dyads are on the member scale already, see
#'   `glmmTMB::VarCorr()`.
#'
#' The residual variance of a Gaussian model with an identity link is added at
#' the level where each member has one row, such as `coupleID:day` in diary data.
#' If there is no such level, more than one, or no intercept at that level, a
#' message gives the residual variance. With a dispersion formula, a t model or a
#' residual correlation such as `ar()` in `brms`, it is not added, and a result at
#' that level gets a warning. A residual variance that `dispformula = ~ 0` fixes is
#' not added either.
#'
#' A product computed in the data, such as `x_diff <- my_diff * x`, cannot be
#' recognized as a difference slope of `x`. Write `my_diff:x` in the formula, not
#' `I(my_diff * x)`.
#'
#' @section Backend note:
#' In `brms`, cross-sectional and same-occasion partner dependence can be
#' represented directly with
#' `unstr(time = member_position, gr = residual_group)`. With Gaussian
#' outcomes, `sigma ~ 1` supplies the common residual scale. For families
#' such as Poisson and negative binomial, `unstr()` adds a latent residual
#' scale and correlation on the linear-predictor scale. Here, `member_position`
#' identifies the same two arbitrary positions within every group, and
#' `residual_group` identifies dyads in cross-sectional data or dyad-occasions in
#' longitudinal data. This direct specification applies when
#' one covariance structure is sufficient. Separate composition-specific
#' `unstr()` structures for mixed dyad types are not currently supported in a
#' standard single-response `brms` model. For Gaussian mixed-dyad residual
#' covariance, use `glmmTMB`. Shared/difference blocks remain relevant for
#' higher-level random effects and can represent latent link-scale covariance
#' in non-Gaussian models.
#'
#' @return An `exchangeable_covariance` object: a named list with one element
#'   per level, composition, and set of terms, named `pair_1`, `pair_2`, and so
#'   on. Each element contains:
#'
#'   - `composition`: the composition it describes, or `""` if there is only
#'     one. It is also `""` if the model doesn't identify it. In that case, supply
#'     the fitting data in `data`, or name one contrast per composition in
#'     `member_contrast`.
#'   - `shared_term`, `difference_term` and `member_term`: the blocks that were
#'     added up, as text.
#'   - `varcov`: the member-level variance-covariance matrix. `member_1` and
#'     `member_2` are arbitrary positions, not roles.
#'   - `sdcor`: the same matrix as standard deviations (diagonal) and
#'     correlations.
#'   - `shared_only_terms` and `difference_only_terms`: the terms without a
#'     difference or without a shared part.
#'
#'   `varcov` and `sdcor` are matrices, except when `posterior = "draws"` for a
#'   `brms` model, where they are draw by coefficient by coefficient arrays.
#'   `brms` quantities are transformed draw by draw before summarizing.
#'   For `brms` summaries (`posterior = "mean"` or `"median"`), `varcov` and
#'   `sdcor` are summarized separately, element by element, and therefore need
#'   not agree. The median is also taken element by element, so the resulting
#'   matrix need not be a valid covariance matrix.
#'
#' @seealso The
#'   [exchangeable APIM vignette](https://pascal-kueng.github.io/dyadMLM/articles/apim.html#exchangeable-residual-structure)
#'   for the model specification, covariance derivation, and an example with
#'   omitted terms. Run `vignette("apim", package = "dyadMLM")` to open the
#'   installed version.
#'
#' @examples
#' if (requireNamespace("glmmTMB", quietly = TRUE)) {
#'   example_data <- prepare_dyad_data(
#'     dyads_cross,
#'     dyad = coupleID,
#'     member = personID,
#'     role = gender,
#'     model_types = "none",
#'     # All three observed compositions in `dyads_cross` are detected and retained
#'     # by default. This example focuses on `female-female` dyads, so we restrict
#'     # the analysis here.
#'     keep_compositions = "female-female",
#'     seed = 123
#'   )
#'
#'   model <- glmmTMB::glmmTMB(
#'     closeness ~ 1 +
#'       us(1 | coupleID) +
#'       us(0 + .member_contrast_arbitrary | coupleID),
#'     dispformula = ~ 0,
#'     data = example_data
#'   )
#'
#'   recover_exchangeable_covariance(model, dyad = coupleID)
#' }
#'
#' @export
recover_exchangeable_covariance <- function(
  model,
  dyad,
  member_contrast = NULL,
  posterior = c("mean", "median", "draws"),
  data = NULL
) {
  posterior <- match.arg(posterior)
  if (missing(dyad)) {
    stop(
      "Supply the column that identifies the dyads, such as ",
      "`dyad = coupleID`.",
      call. = FALSE
    )
  }

  # 1. Get the random-effect blocks and the fitted rows.
  extracted <- extract_exchangeable_residual_blocks(model)
  if (identical(extracted$backend, "brms") &&
      "unstr" %in% all.names(model$formula$formula)) {
    message(
      "The model has an `unstr()` term. It estimates the residual ",
      "correlation directly, so this output does not include it. Read it ",
      "from `summary(model)` (`cortime`)."
    )
  }
  if (length(extracted$blocks) == 0L) {
    stop("The model has no random effects.", call. = FALSE)
  }
  model_frame <- stats::model.frame(model)
  dyad_ids <- resolve_fitted_row_argument(
    rlang::enquo(dyad), "dyad", model_frame, data
  )

  # 2. Find out which member and which composition each row belongs to.
  contrasts <- find_member_contrasts(member_contrast, model_frame, data)
  rows <- describe_fitted_rows(dyad_ids, contrasts, model_frame)

  # 3. Sort the grouping factors: dyad level, member level, or neither. Keep
  # the blocks of the first two.
  groups <- sort_exchangeable_groups(extracted$group_ids, rows)
  validate_member_signs(extracted$group_ids, groups, rows, member_contrast)
  all_blocks <- extracted$blocks
  kept_groups <- groups$group[!is.na(groups$level)]
  is_kept <- logical(length(all_blocks))
  for (i in seq_along(all_blocks)) {
    is_kept[[i]] <- all_blocks[[i]]$group %in% kept_groups
  }
  extracted$blocks <- all_blocks[is_kept]
  if (!any(is_kept)) {
    stop(
      "No random-effect block groups by `dyad`, or by a part of a dyad such ",
      "as a day. Check the column in `dyad`.",
      call. = FALSE
    )
  }

  # 4. Add up the blocks of each dyad level, and name what is not included.
  coefficients <- read_exchangeable_coefficients(
    extracted$blocks, groups, names(contrasts), model_frame, dyad_ids
  )
  collected <- collect_exchangeable_covariances(
    extracted, coefficients, rows, model_frame
  )
  covariances <- collected$results
  if (length(covariances) == 0L) {
    stop(
      "No random-effect block describes exchangeable members. Role-specific ",
      "blocks are on the member scale already, see `VarCorr()`.",
      call. = FALSE
    )
  }
  names(covariances) <- paste0("pair_", seq_along(covariances))
  message_about_left_out_blocks(all_blocks[!is_kept], collected$left_out, rows)
  warn_about_one_sided_terms(covariances)
  report_exchangeable_residual(extracted, covariances)

  # 5. Turn covariances into correlations, and summarize the brms draws.
  results <- vector("list", length(covariances))
  names(results) <- names(covariances)
  has_undefined_correlations <- FALSE
  for (i in seq_along(covariances)) {
    varcov <- covariances[[i]]$varcov
    sdcor <- covariance_array_to_sdcor(varcov)
    has_undefined_correlations <- has_undefined_correlations || anyNA(sdcor)

    if (identical(extracted$backend, "glmmTMB")) {
      varcov <- varcov[1L, , , drop = TRUE]
      sdcor <- sdcor[1L, , , drop = TRUE]
    } else if (!identical(posterior, "draws")) {
      point_summary <- if (identical(posterior, "median")) {
        stats::median
      } else {
        mean
      }
      varcov <- apply(varcov, c(2L, 3L), point_summary, na.rm = TRUE)
      sdcor <- apply(sdcor, c(2L, 3L), point_summary, na.rm = TRUE)
      sdcor[is.nan(sdcor)] <- NA_real_
    }
    result <- covariances[[i]]
    result$varcov <- varcov
    result$sdcor <- sdcor
    results[[i]] <- result[c(
      "composition", "shared_term", "difference_term", "member_term",
      "varcov", "sdcor", "shared_only_terms", "difference_only_terms"
    )]
  }

  # 6. Warn about undefined correlations and singular fits.
  if (has_undefined_correlations) {
    warning(
      "Some correlations in `sdcor` are `NA` because the corresponding ",
      "random-effect standard deviation is zero.",
      call. = FALSE
    )
  }
  if (identical(extracted$backend, "glmmTMB")) {
    warn_about_singular_fit(model, results, model_frame)
  }
  class(results) <- c("exchangeable_covariance", "list")
  return(results)
}

# Describe the terms with no shared or no difference part, one line per kind.
describe_one_sided_terms <- function(result) {
  lines <- character()
  if (length(result$shared_only_terms) > 0L) {
    lines <- c(lines, paste0(
      "No difference part: ",
      paste0("`", result$shared_only_terms, "`", collapse = ", "),
      " (the same for both members)"
    ))
  }
  if (length(result$difference_only_terms) > 0L) {
    lines <- c(lines, paste0(
      "No shared part: ",
      paste0("`", result$difference_only_terms, "`", collapse = ", "),
      " (the two members cannot be positively correlated)"
    ))
  }
  return(lines)
}

# Terms or blocks can be left out on purpose or by accident, so name them.
warn_about_one_sided_terms <- function(collected) {
  for (i in seq_along(collected)) {
    lines <- describe_one_sided_terms(collected[[i]])
    if (length(lines) > 0L) {
      warning(
        "`", names(collected)[[i]], "`: ", paste(lines, collapse = ". "),
        ". If this is not on purpose, check the random effects of the model.",
        call. = FALSE
      )
    }
  }
  return(invisible(collected))
}

# Warn about singular fits in a glmmTMB model. Every term of every pair is
# checked for two cases:
# 1. Its SD is practically zero: the SD times the typical size of the term's
#    predictor is below 1% of the outcome SD. This needs the outcome's scale,
#    so it covers Gaussian identity-link models only.
# 2. Its partner correlation is +1 or -1, because the variance of the shared
#    part or of everything else is practically zero.
# Both cases follow lme4::isSingular(), which also flags variances near zero
# and correlations near +1 or -1. The cutoffs (1% and 0.999) are somewhat
# arbitrary. They are looser than lme4's tolerance of 1e-4, because glmmTMB
# estimates log-SDs and stops at small values instead of zero. There is no
# consensus on a tolerance yet, so adapt the cutoffs once there is one.
warn_about_singular_fit <- function(
  model,
  results,
  frame = stats::model.frame(model)
) {
  family <- stats::family(model)
  outcome_sd <- NA_real_
  if (identical(family$family, "gaussian") &&
      identical(family$link, "identity")) {
    outcome_sd <- stats::sd(stats::model.response(frame))
  }

  notes <- character()
  for (i in seq_along(results)) {
    sdcor <- results[[i]]$sdcor
    member_1 <- seq_len(nrow(sdcor) / 2)
    terms <- sub("^member_1: ", "", rownames(sdcor)[member_1])
    for (k in seq_along(terms)) {
      term <- terms[[k]]
      label <- paste0("`", term, "` in `", names(results)[[i]], "`")

      # 1. Practically zero SD. Both members have the same SD. The predictor's
      # size is unknown for some terms, for example for interactions.
      predictor_size <- NA_real_
      if (identical(term, "(Intercept)")) {
        predictor_size <- 1
      } else if (term %in% names(frame) && is.numeric(frame[[term]])) {
        predictor_size <- sqrt(mean(frame[[term]]^2))
      }
      effect_size <- sdcor[k, k] * predictor_size
      # An SD of exactly zero gives `NA` correlations and its own warning.
      if (isTRUE(effect_size > 0 && effect_size < 0.01 * outcome_sd)) {
        notes <- c(notes, paste0(
          label, ": the SD is practically zero (below 1% of the outcome SD). ",
          "Its correlations are not interpretable. Consider removing this ",
          "random effect."
        ))
        next
      }

      # 2. Partner correlation of +1 or -1. A term without a shared or a
      # difference part has its own warning.
      has_both_parts <- !term %in% c(
        results[[i]]$shared_only_terms,
        results[[i]]$difference_only_terms
      )
      partner_correlation <- sdcor[k, length(terms) + k]
      if (has_both_parts && isTRUE(abs(partner_correlation) > 0.999)) {
        notes <- c(notes, paste0(
          label, ": the partner correlation is practically ",
          if (partner_correlation > 0) {
            "+1, because the two members practically do not differ in it. "
          } else {
            "-1, because the two members practically share nothing in it. "
          },
          "Consider simpler random effects."
        ))
      }
    }
  }
  if (length(notes) > 0L) {
    warning(
      "Singular fit:\n\n- ", paste(notes, collapse = "\n- "),
      call. = FALSE
    )
  }
  return(invisible(NULL))
}

#' Print recovered exchangeable member-level covariance
#'
#' @param x An object returned by [recover_exchangeable_covariance()].
#' @param representation Which representation to print: `"both"` (default),
#'   `"varcov"`, or `"sdcor"`.
#' @param digits Number of decimal places to print.
#' @param ... Additional arguments passed to [print()] when printing matrices.
#'
#' @return `x`, invisibly.
#'
#' @keywords internal
#'
#' @export
print.exchangeable_covariance <- function(
  x,
  representation = c("both", "varcov", "sdcor"),
  digits = 3L,
  ...
) {
  representation <- match.arg(representation)
  components <- if (identical(representation, "both")) {
    c("varcov", "sdcor")
  } else {
    representation
  }

  title <- if (length(x) == 1L) {
    "Recovered exchangeable member-level covariance"
  } else {
    paste0(
      "Recovered exchangeable member-level covariances (",
      length(x),
      " pairs)"
    )
  }
  cat(title, "\n", sep = "")

  for (i in seq_along(x)) {
    cat("\nPair `", names(x)[[i]], "`\n", sep = "")

    block_terms <- list(
      "Composition: " = x[[i]]$composition,
      "Shared:     " = x[[i]]$shared_term,
      "Difference: " = x[[i]]$difference_term,
      "Per member: " = x[[i]]$member_term
    )
    for (label in names(block_terms)) {
      if (any(nzchar(block_terms[[label]]))) {
        cat(label, paste(block_terms[[label]], collapse = " + "), "\n", sep = "")
      }
    }
    writeLines(describe_one_sided_terms(x[[i]]))

    for (component in components) {
      heading <- if (identical(component, "varcov")) {
        "Variance-covariance:"
      } else {
        "Standard deviations and correlations:"
      }
      cat("\n", heading, "\n", sep = "")

      value <- x[[i]][[component]]
      if (is.matrix(value)) {
        # Print each complete coefficient name once, on the left. Numbering the
        # rows and using the same numbers as column labels keeps wide symmetric
        # matrices readable.
        numbers <- seq_len(nrow(value))
        coefficient_names <- sub(
          "^member_([12]): ", "member\\1: ", rownames(value)
        )
        dimnames(value) <- list(paste(numbers, coefficient_names), numbers)
        formatted_value <- formatC(value, format = "f", digits = digits)
        print(noquote(formatted_value), ...)
      } else {
        # With posterior = "draws", brms results retain every posterior draw.
        # Avoid printing thousands of matrices.
        dimensions <- dim(value)
        cat(
          "<", dimensions[[1L]], " posterior draws x ",
          dimensions[[2L]], " coefficients x ", dimensions[[3L]],
          " coefficients>\n",
          "Extract with `x[[", i, "]]$", component,
          "` to inspect the draw array.\n",
          sep = ""
        )
      }
    }
  }
  invisible(x)
}

#' Subset recovered exchangeable member-level covariance
#'
#' Keeps the class, so that a subset such as `result[2]` prints like the full
#' result.
#'
#' @param x An object returned by [recover_exchangeable_covariance()].
#' @param i The pairs to keep, by position or name.
#'
#' @return An `exchangeable_covariance` object with the selected pairs.
#'
#' @keywords internal
#'
#' @export
`[.exchangeable_covariance` <- function(x, i) {
  selected_pairs <- unclass(x)[i]
  # An unknown name or a position past the end gives a pair named NA.
  if (anyNA(names(selected_pairs))) {
    stop(
      "The selection includes pairs that are not in the result. Its pairs ",
      "are ", paste0("`", names(x), "`", collapse = ", "), ".",
      call. = FALSE
    )
  }
  class(selected_pairs) <- class(x)
  return(selected_pairs)
}

# Backend dispatch ------------------------------------------------------------

#' Extract exchangeable random-effect blocks from a fitted model
#'
#' Brings the random-effect blocks of `glmmTMB` and `brms` models into the same
#' form for [recover_exchangeable_covariance()].
#'
#' @param model A fitted model. Supported classes are `glmmTMB` and `brmsfit`.
#'
#' @return A list with:
#'   - `backend`: `"glmmTMB"` or `"brms"`
#'   - `blocks`: one record per random-effect block, with its `group`,
#'     `coefficients`, their `values` on the fitted rows, `correlated`, `term`,
#'     and `covariance`, an array of draws by coefficients by coefficients
#'   - `group_ids`: the group of each fitted row, for each grouping factor
#'   - `residual_variance`: the draws of a single Gaussian residual variance, or
#'     `NULL`
#'   - `has_unknown_residual`: whether the model has another residual variance
#'
#' @keywords internal
extract_exchangeable_residual_blocks <- function(model) {
  if (inherits(model, "glmmTMB")) {
    return(glmmTMB_extract_exchangeable_residual_blocks(model))
  }
  if (inherits(model, "brmsfit")) {
    return(brms_extract_exchangeable_residual_blocks(model))
  }
  stop(
    "`model` must be a fitted `glmmTMB` or `brmsfit` model.",
    call. = FALSE
  )
}

# Reading and sorting random-effect blocks ------------------------------------

# Find the member contrasts: the generated columns, such as
# .member_contrast_arbitrary, and the columns named in `member_contrast`.
# Returns their values per fitted row. The columns can be in the model or, if
# the model doesn't use them, in `data`.
find_member_contrasts <- function(member_contrast, model_frame, data) {
  # 1. Find the names. A generated name can also be part of a sum, such as
  # I(.member_contrast_a_arbitrary + .member_contrast_b_arbitrary).
  pattern <- "\\.member_contrast_[[:alnum:]_.]*arbitrary"
  columns <- names(model_frame)
  in_model <- regmatches(columns, gregexpr(pattern, columns))
  in_data <- character()
  if (is.null(member_contrast)) {
    in_data <- grep(paste0("^", pattern, "$"), names(data), value = TRUE)
  }
  single_names <- unique(c(unlist(in_model), in_data, member_contrast))
  if (length(single_names) == 0L) {
    stop(
      "The model has no member contrast, such as `.member_contrast_arbitrary`. ",
      "If the data come from `prepare_dyad_data()`, supply them in `data`. ",
      "Otherwise, name your contrast in `member_contrast`.",
      call. = FALSE
    )
  }

  # 2. A sum of contrasts, such as I(contrast_a + contrast_b), is a contrast of
  # its own. The model frame may not have the single columns then.
  contrast_names <- single_names
  for (column in names(model_frame)) {
    summed <- split_indicator_sum(column)
    if (length(summed) > 1L && all(summed %in% single_names)) {
      absent <- setdiff(summed, c(names(model_frame), names(data)))
      contrast_names <- c(setdiff(contrast_names, absent), column)
    }
  }

  # 3. Get the values.
  contrasts <- list()
  for (contrast_name in contrast_names) {
    values <- resolve_fitted_row_argument(
      rlang::new_quosure(contrast_name), "member_contrast", model_frame, data
    )
    values <- as.vector(values)
    # Data for one composition keep the contrasts of the others, all zero.
    if (!contrast_name %in% member_contrast && all(values == 0)) {
      next
    }
    if (!is.numeric(values) || !all(values %in% c(-1, 0, 1)) ||
        !all(c(-1, 1) %in% values)) {
      stop(
        "The member contrast `", contrast_name, "` must be 1 for one member ",
        "and -1 for the other, and 0 for dyads of other compositions.",
        call. = FALSE
      )
    }
    contrasts[[contrast_name]] <- values
  }
  if (length(contrasts) == 0L) {
    stop(
      "The member contrasts are 0 in all fitted rows. Check that the data ",
      "include exchangeable dyads, or name your contrast in ",
      "`member_contrast`.",
      call. = FALSE
    )
  }
  return(contrasts)
}

# Describe each fitted row: its dyad, its member (`sign`, 1 or -1, and 0 for
# dyads without a contrast), and its composition with a readable name.
describe_fitted_rows <- function(dyad_ids, contrasts, model_frame) {
  rows <- tibble::tibble(
    dyad = dyad_ids, sign = 0, composition_id = "", composition_name = ""
  )

  # 1. Get the signs.
  for (contrast_name in names(contrasts)) {
    values <- contrasts[[contrast_name]]
    # 1 and -1 give -1. Rows without one of the signs give 0.
    disagrees <- values * rows$sign == -1
    if (any(disagrees)) {
      stop(
        "The member contrasts must agree on which member is 1. `",
        contrast_name, "` has the opposite sign of another one in ",
        sum(disagrees), " fitted rows. Multiply one of them by -1.",
        call. = FALSE
      )
    }
    rows$sign <- ifelse(values == 0, rows$sign, values)
  }

  # 2. Find the compositions. Dyads with the same contrasts and the same
  # generated indicators, such as .is_female_x_male, are one composition.
  dyad_columns <- list()
  for (contrast_name in names(contrasts)) {
    values <- contrasts[[contrast_name]]
    dyad_columns[[contrast_name]] <- as.character(abs(values))
  }
  for (column in names(model_frame)) {
    if (is_generated_indicator(column) &&
        !is_role_indicator(column, model_frame, dyad_ids)) {
      dyad_columns[[column]] <- as.character(model_frame[[column]])
    }
  }
  rows$composition_id <- do.call(paste, unname(dyad_columns))
  if (length(unique(rows$composition_id)) == 1L) {
    return(rows)
  }

  # 3. Name a composition by the column that describes exactly its dyads.
  marker_text <- "\\.is_|\\.member_contrast_|_?arbitrary$"
  for (composition_id in unique(rows$composition_id)) {
    in_composition <- rows$composition_id == composition_id
    for (column in names(dyad_columns)) {
      values <- dyad_columns[[column]]
      value <- values[in_composition][[1L]]
      if (value != "0" && all((values == value) == in_composition)) {
        # A factor such as .composition has the name as its value.
        if (value == "1") {
          value <- paste(
            gsub(marker_text, "", split_indicator_sum(column)), collapse = " + "
          )
        }
        rows$composition_name[in_composition] <- value
        break
      }
    }
  }

  # 4. If a sum of contrasts has only one unnamed composition left, this is the
  # one whose name no other composition has.
  for (contrast_name in names(contrasts)) {
    in_contrast <- contrasts[[contrast_name]] != 0
    is_unnamed <- in_contrast & rows$composition_name == ""
    contrast_parts <- gsub(marker_text, "", split_indicator_sum(contrast_name))
    names_used <- unlist(strsplit(
      unique(rows$composition_name[in_contrast]), " + ", fixed = TRUE
    ))
    if (length(unique(rows$composition_id[is_unnamed])) == 1L &&
        all(names_used %in% contrast_parts)) {
      rows$composition_name[is_unnamed] <- paste(
        setdiff(contrast_parts, names_used), collapse = " + "
      )
    }
  }
  return(rows)
}

# Sort the grouping factors by comparing which rows they group, not their names.
# Only dyads with a member contrast count. Returns one row per factor:
# - `level`: the dyad-level factor that it belongs to, such as coupleID or
#   coupleID:day. NA when it is left out.
# - `is_member_level`: whether it never groups two partners together, as
#   personID does. Its `level` is then the dyad-level factor that it splits by
#   member.
# A factor that groups partners together with other dyads, such as school, is a
# source of its own and left out.
sort_exchangeable_groups <- function(group_ids, rows) {
  has_sign <- rows$sign != 0
  dyads <- rows$dyad[has_sign]
  signs <- rows$sign[has_sign]
  n_dyads <- length(unique(dyads))
  n_members <- length(unique(paste(dyads, signs)))
  groups <- tibble::tibble(
    group = names(group_ids),
    level = NA_character_,
    is_member_level = FALSE,
    is_dyad_level = FALSE,
    ids_in_dyads = "",
    ids_in_members = ""
  )

  # 1. Find the factors that never group partners together, and those that group
  # within dyads. A person can belong to several dyads, so compare partners
  # within each dyad.
  for (i in seq_len(nrow(groups))) {
    ids <- group_ids[[i]][has_sign]
    in_dyad <- paste(dyads, ids)
    in_member <- paste(in_dyad, signs)
    n_groups <- length(unique(in_dyad))
    n_member_groups <- length(unique(in_member))
    # Numbers in order of appearance are the same for factors with the same
    # groups. As one text, they are easy to compare.
    groups$ids_in_dyads[[i]] <- paste(
      match(in_dyad, unique(in_dyad)), collapse = " "
    )
    groups$ids_in_members[[i]] <- paste(
      match(in_member, unique(in_member)), collapse = " "
    )
    groups$is_member_level[[i]] <- n_groups == n_member_groups
    groups$is_dyad_level[[i]] <- n_groups < n_member_groups &&
      n_groups == length(unique(ids))

    # Partners who share a group in some dyads only, such as a household or
    # couple/gender with same-sex couples, need two different results.
    if (groups$is_dyad_level[[i]] && n_member_groups == n_members &&
        n_groups > n_dyads) {
      stop(
        "`", groups$group[[i]], "` groups the two members together in some ",
        "dyads, but not in others. These dyads have different covariances. ",
        "To give each member a random effect, group by a person ID.",
        call. = FALSE
      )
    }
  }

  # 2. Dyad-level factors with the same groups share a level.
  for (i in which(groups$is_dyad_level)) {
    has_same_groups <- groups$is_dyad_level &
      groups$ids_in_dyads == groups$ids_in_dyads[[i]]
    groups$level[[i]] <- groups$group[has_same_groups][[1L]]
  }

  # 3. A member-level factor belongs to the level that it splits by member. It
  # must be the only one.
  for (i in which(groups$is_member_level)) {
    is_split <- groups$is_dyad_level &
      groups$ids_in_members == groups$ids_in_members[[i]]
    split_levels <- unique(groups$level[is_split])
    if (length(split_levels) == 1L) {
      groups$level[[i]] <- split_levels
    }
  }
  return(groups[c("group", "level", "is_member_level")])
}

# Whether each member has at most one row per group, so that the residual is one
# more random intercept per member and group.
has_one_row_per_member <- function(ids, rows) {
  has_sign <- rows$sign != 0
  return(!anyDuplicated(data.frame(ids, rows$sign)[has_sign, ]))
}

# A contrast that the user named can have the same sign for both members, such
# as sex in same-sex couples.
validate_member_signs <- function(group_ids, groups, rows, member_contrast) {
  if (is.null(member_contrast)) {
    return(invisible(rows))
  }
  hint <- paste0(
    " It must be 1 for one member and -1 for the other, and 0 for dyads that ",
    "are not exchangeable in the model."
  )

  # 1. Two rows in a group of at most two are the two members.
  for (group in unique(stats::na.omit(groups$level))) {
    ids <- group_ids[[group]]
    if (max(table(ids)) == 2L && !has_one_row_per_member(ids, rows)) {
      stop(
        "The member contrast has the same sign for both members in some ",
        "groups of `", group, "`, or the data have a member twice.", hint,
        call. = FALSE
      )
    }
  }

  # 2. Otherwise a dyad with one sign may also miss a partner.
  members <- unique(rows[rows$sign != 0, c("dyad", "sign")])
  n_signs <- table(as.character(members$dyad))
  if (any(n_signs == 1L)) {
    warning(
      "The member contrast has only one sign in ", sum(n_signs == 1L), " of ",
      length(n_signs), " dyads. This is fine if their partners are missing.",
      hint,
      call. = FALSE
    )
  }
  return(invisible(rows))
}

# Split a coefficient name such as contrast:x into its parts. A double colon, as
# in splines::ns(x, 2), stays.
split_at_single_colons <- function(name) {
  return(strsplit(name, "(?<!:):(?!:)", perl = TRUE)[[1L]])
}

# Split a sum of columns, such as I(a + b), into its column names.
split_indicator_sum <- function(part) {
  inside <- sub("^I\\((.*)\\)$", "\\1", part)
  return(trimws(strsplit(inside, " + ", fixed = TRUE)[[1L]]))
}

# Whether a name is a column from prepare_dyad_data() that selects dyads or
# roles, a level of such a factor, or a sum of such columns.
is_generated_indicator <- function(name) {
  pattern <- "^\\.(is_|composition)[[:alnum:]_.]*$"
  return(all(grepl(pattern, split_indicator_sum(name))))
}

# Whether a generated indicator selects one member of a dyad only, such as
# .is_female_x_male_female. Check all dyads, because one with a missing partner
# doesn't show it.
is_role_indicator <- function(name, model_frame, dyad_ids) {
  if (name %in% names(model_frame)) {
    values <- model_frame[[name]]
  } else {
    # A factor level, such as .composition_rolefemale_x_male_female.
    column <- sub("^(\\.composition(_role)?).*$", "\\1", name)
    values <- paste0(column, model_frame[[column]]) == name
  }
  return(nrow(unique(data.frame(dyad_ids, values))) > length(unique(dyad_ids)))
}

# Read the random-effect coefficients, one row each. The names only tell whether
# a coefficient has a member contrast or a role indicator, and how to label its
# term.
read_exchangeable_coefficients <- function(
  blocks,
  groups,
  contrast_names,
  model_frame,
  dyad_ids
) {
  single_contrasts <- character()
  for (contrast_name in contrast_names) {
    single_contrasts <- c(single_contrasts, split_indicator_sum(contrast_name))
  }

  coefficients <- list()
  for (i in seq_along(blocks)) {
    for (j in seq_along(blocks[[i]]$coefficients)) {
      coefficient <- blocks[[i]]$coefficients[[j]]
      name <- read_coefficient_name(
        coefficient, single_contrasts, model_frame, dyad_ids
      )
      if (!name$is_readable) {
        stop(
          "Cannot read the coefficient `", coefficient, "` in `",
          blocks[[i]]$term, "`. Write slopes with a member contrast or a ",
          "composition indicator as `a:b`, not `I(a * b)`. Add up contrasts or ",
          "indicators with `I(a + b)`, and use only one member contrast per ",
          "coefficient.",
          call. = FALSE
        )
      }
      coefficients[[length(coefficients) + 1L]] <- tibble::tibble(
        block = i,
        block_term = blocks[[i]]$term,
        position = j,
        group = blocks[[i]]$group,
        label = name$label,
        is_difference = name$has_contrast,
        is_role = name$is_role
      )
    }
  }
  return(dplyr::left_join(dplyr::bind_rows(coefficients), groups, by = "group"))
}

# Take the member contrast and the generated indicators out of a coefficient
# name. What is left is the label of its term, such as day for
# .member_contrast_arbitrary:day. Only the parts between colons and sums of
# columns, such as I(a + b), are read. Other calculations stay as they are.
read_coefficient_name <- function(
  coefficient,
  single_contrasts,
  model_frame,
  dyad_ids
) {
  # 1. Find the contrasts and the generated indicators, and keep the rest.
  n_contrasts <- 0L
  is_role <- FALSE
  label_parts <- character()
  for (part in split_at_single_colons(coefficient)) {
    if (all(split_indicator_sum(part) %in% single_contrasts)) {
      n_contrasts <- n_contrasts + 1L
    } else if (is_generated_indicator(part)) {
      is_role <- is_role || is_role_indicator(part, model_frame, dyad_ids)
    } else {
      label_parts <- c(label_parts, part)
    }
  }
  if (length(label_parts) == 0L) {
    label_parts <- "(Intercept)"
  }

  # 2. Two contrasts would cancel each other out, and a contrast or an indicator
  # inside another calculation, such as I(contrast * day), can't be read.
  is_readable <- n_contrasts < 2L &&
    !any(grepl("[( ]\\.(is_|composition)", label_parts))
  for (contrast_name in single_contrasts) {
    whole_name <- paste0(
      "(?<![[:alnum:]_.])\\Q", contrast_name, "\\E(?![[:alnum:]_.])"
    )
    is_readable <- is_readable &&
      !any(grepl(whole_name, label_parts, perl = TRUE))
  }
  return(list(
    label = paste(label_parts, collapse = ":"),
    has_contrast = n_contrasts > 0L,
    is_role = is_role,
    is_readable = is_readable
  ))
}

# Collecting blocks into member-level covariances -----------------------------

# Add up all blocks that describe the same random effects. Returns one record
# per dyad level, composition, and set of terms with its member covariance, and
# the blocks that only have an effect per member.
#
# A shared coefficient has the values of its term. A difference coefficient has
# them times the sign, so the sign takes it out again. A coefficient whose values
# are 0 for all dyads of a composition doesn't describe them.
collect_exchangeable_covariances <- function(
  extracted,
  coefficients,
  rows,
  model_frame
) {
  has_sign <- rows$sign != 0
  collected <- list()
  left_out <- character()

  # 1. Get the values of the terms.
  term_values <- NULL
  for (block in extracted$blocks) {
    term_values <- cbind(term_values, block$values)
  }
  is_difference <- coefficients$is_difference
  term_values[, is_difference] <- term_values[, is_difference] * rows$sign

  # 2. The residual belongs to the level where each member has one row. If there
  # are several such levels, it can't be assigned.
  residual_levels <- character()
  for (level in unique(coefficients$level)) {
    if (has_one_row_per_member(extracted$group_ids[[level]], rows)) {
      residual_levels <- c(residual_levels, level)
    }
  }

  # 3. Find the coefficients that each composition has.
  composition_ids <- unique(rows$composition_id[has_sign])
  is_used <- matrix(FALSE, nrow(coefficients), length(composition_ids))
  for (i in seq_along(composition_ids)) {
    in_composition <- has_sign & rows$composition_id == composition_ids[[i]]
    values <- term_values[in_composition, , drop = FALSE]
    is_used[, i] <- colSums(values != 0) > 0
    validate_no_unnamed_contrasts(
      coefficients[is_used[, i], ],
      values[, is_used[, i], drop = FALSE],
      rows[in_composition, ]
    )
  }

  for (level in unique(coefficients$level)) {
    residual_variance <- NULL
    if (identical(level, residual_levels)) {
      residual_variance <- extracted$residual_variance
    }

    # 4. Put the compositions with the same coefficients together, because they
    # have the same covariance.
    is_used_in_level <- is_used & coefficients$level == level
    used_sets <- apply(is_used_in_level, 2L, paste, collapse = " ")
    for (used_set in unique(used_sets)) {
      same_compositions <- which(used_sets == used_set)
      is_selected <- is_used_in_level[, same_compositions[[1L]]]
      if (!any(is_selected)) {
        next
      }
      in_compositions <- has_sign &
        rows$composition_id %in% composition_ids[same_compositions]
      composition_names <- unique(rows$composition_name[in_compositions])
      composition <- ""
      if (all(nzchar(composition_names))) {
        composition <- paste(composition_names, collapse = " + ")
      }

      # 5. Find the terms and which blocks share them. Leave out the blocks that
      # are on the member scale already: roles, and members without a dyad block.
      values <- term_values[in_compositions, is_selected, drop = FALSE]
      selected <- find_terms(
        coefficients[is_selected, ], values, model_frame[in_compositions, ]
      )
      selected <- selected |>
        dplyr::mutate(
          has_role = any(.data$is_role),
          has_only_roles = all(.data$is_role),
          has_only_members = all(.data$is_member_level),
          .by = "result_id"
        )
      is_left_out <- selected$has_only_members & !selected$has_only_roles
      if (any(is_left_out)) {
        left_out <- c(left_out, paste0(
          "`", unique(selected$block_term[is_left_out]), "`",
          if (nzchar(composition)) paste0(" for ", composition)
        ))
      }
      is_kept <- !selected$has_only_members & !selected$has_only_roles
      selected <- selected[is_kept, ]
      validate_no_mixed_roles(selected)
      validate_same_coding(selected, values[, is_kept, drop = FALSE])

      # 6. Add up the blocks of each result.
      for (result_id in unique(selected$result_id)) {
        result <- add_up_exchangeable_blocks(
          extracted$blocks,
          selected[selected$result_id == result_id, ],
          residual_variance
        )
        result$composition <- composition
        result$is_residual_level <- level %in% residual_levels
        collected[[length(collected) + 1L]] <- result
      }
    }
  }

  # 7. Order the results by their blocks.
  first_block <- numeric()
  last_block <- numeric()
  for (result in collected) {
    first_block <- c(first_block, result$first_block)
    last_block <- c(last_block, result$last_block)
  }
  return(list(
    results = collected[order(first_block, last_block)],
    left_out = left_out
  ))
}

# Find out which coefficients of a composition describe the same random effects.
# `values` and `model_frame` have the rows of this composition. Adds two columns:
# - `term`: the name of the term, the same for all its coefficients
# - `result_id`: the same number for all blocks that have a term in common.
#   Blocks without a common term, such as (1 | couple) and
#   ar1(0 + day | couple), are independent and get separate results.
find_terms <- function(coefficients, values, model_frame) {
  # 1. Name the terms. A coefficient that is 1 in all rows is the intercept.
  # Otherwise, drop the parts that are 1 in all rows, because they only select
  # this composition: my_type:x and x are the same term.
  coefficients$term <- "(Intercept)"
  sorted_names <- rep("(Intercept)", nrow(coefficients))
  for (k in seq_len(nrow(coefficients))) {
    if (all(values[, k] == 1)) {
      next
    }
    term_parts <- character()
    for (part in split_at_single_colons(coefficients$label[[k]])) {
      if (!all(find_column_values(part, model_frame) %in% 1)) {
        term_parts <- c(term_parts, part)
      }
    }
    coefficients$term[[k]] <- paste(term_parts, collapse = ":")
    sorted_names[[k]] <- paste(sort(term_parts), collapse = ":")
  }
  # x:day and day:x are the same term. Use the first spelling for both.
  coefficients$term <- coefficients$term[match(sorted_names, sorted_names)]

  # 2. Link the blocks with a common term.
  coefficients$result_id <- coefficients$block
  for (term in unique(coefficients$term)) {
    linked <- coefficients$result_id[coefficients$term == term]
    coefficients$result_id[coefficients$result_id %in% linked] <- linked[[1L]]
  }
  return(coefficients)
}

# Find the values of a part of a coefficient name: a column, a sum of columns, or
# a level of a factor, text or logical column, such as my_typea. Returns NA for
# anything else.
find_column_values <- function(name, model_frame) {
  columns <- split_indicator_sum(name)
  if (all(columns %in% names(model_frame))) {
    return(rowSums(model_frame[columns]))
  }
  for (column in names(model_frame)[startsWith(name, names(model_frame))]) {
    level <- substring(name, nchar(column) + 1L)
    if (!is.numeric(model_frame[[column]]) && level %in% model_frame[[column]]) {
      return(as.numeric(model_frame[[column]] == level))
    }
  }
  return(NA_real_)
}

# Whether a predictor has the same two values for the two members of every dyad.
# It then can't be an ordinary predictor, unless there is only one dyad.
is_like_contrast <- function(values, rows) {
  members <- unique(data.frame(rows[c("dyad", "sign")], values))
  if (anyDuplicated(members[c("dyad", "sign")])) {
    # The predictor varies over time.
    return(FALSE)
  }
  dyads <- dplyr::inner_join(
    members[members$sign == 1, ],
    members[members$sign == -1, ],
    by = "dyad"
  )
  value_pairs <- unique(data.frame(
    low = pmin(dyads$values.x, dyads$values.y),
    high = pmax(dyads$values.x, dyads$values.y)
  ))
  return(nrow(dyads) > 1L && nrow(value_pairs) == 1L &&
    value_pairs$low < value_pairs$high)
}

# Stop for contrasts that the names don't show, because reading them as
# ordinary slopes would give a misleading covariance.
validate_no_unnamed_contrasts <- function(coefficients, values, rows) {
  for (k in which(!coefficients$is_role)) {
    # 1. Find a second contrast or a role indicator.
    if (is_like_contrast(values[, k], rows)) {
      stop(
        "`", coefficients$label[[k]], "` in `", coefficients$block_term[[k]],
        "` tells the two members apart in the same way in every dyad, like a ",
        "member contrast or a role indicator. If it is your contrast, name it ",
        "in `member_contrast`. Role indicators describe distinguishable dyads, ",
        "whose covariance `VarCorr()` shows directly.",
        call. = FALSE
      )
    }

    # 2. Find a product with the contrast, such as a column computed in the data.
    signed_values <- values[, k] * rows$sign
    for (other in seq_len(k - 1L)) {
      if (isTRUE(all.equal(signed_values, values[, other])) &&
          !isTRUE(all.equal(values[, k], values[, other]))) {
        stop(
          "`", coefficients$label[[k]], "` and `", coefficients$label[[other]],
          "` are the same predictor, one of them multiplied by the member ",
          "contrast. Write the product as `contrast:predictor` in the ",
          "formula, and name your own contrast in `member_contrast`.",
          call. = FALSE
        )
      }
    }
  }
  return(invisible(coefficients))
}

# Stop when one block has separate effects for the two roles and another one with
# the same terms treats the members as exchangeable.
validate_no_mixed_roles <- function(coefficients) {
  mixed <- coefficients[coefficients$has_role, ]
  if (nrow(mixed) > 0L) {
    stop(
      "`", mixed$block_term[mixed$is_role][[1L]], "` has separate effects for ",
      "the two roles, but `", mixed$block_term[!mixed$is_role][[1L]],
      "` treats the members as exchangeable. Their sum is not an exchangeable ",
      "covariance. Use the same kind of block for all of these terms.",
      call. = FALSE
    )
  }
  return(invisible(coefficients))
}

# Stop when blocks code the same effects in different ways. Check all results of a
# level together, because each one can be fine on its own.
validate_same_coding <- function(coefficients, values) {
  # 1. A term must have the same values in every block.
  first_in_term <- match(coefficients$term, coefficients$term)
  has_same_values <- isTRUE(all.equal(
    values, values[, first_in_term, drop = FALSE], check.attributes = FALSE
  ))

  # 2. The shared coefficients and the others must not have more dimensions in
  # common than terms, as with `1 + phase` and `0 + phase`.
  is_shared <- !coefficients$is_difference & !coefficients$is_member_level
  n_common <- length(intersect(
    coefficients$term[is_shared],
    coefficients$term[!is_shared]
  ))
  n_overlapping <- qr(values[, is_shared, drop = FALSE])$rank +
    qr(values[, !is_shared, drop = FALSE])$rank -
    qr(values)$rank

  if (!has_same_values || n_overlapping > n_common) {
    stop(
      "The random-effect blocks code the same terms differently: ",
      paste0("`", unique(coefficients$term), "`", collapse = ", "),
      ". Write the terms the same way in every block. For a factor, use a ",
      "numeric 0/1 column, or `0 + factor` in every block. If a shared or ",
      "difference block is missing, add it. If these are indicators of your ",
      "own compositions, name one contrast per composition in ",
      "`member_contrast`.",
      call. = FALSE
    )
  }
  return(invisible(coefficients))
}

# Add up the blocks of one result. If u1 = shared + difference and
# u2 = shared - difference, a block with covariance V adds V within both
# members. Between the members, it adds V if it is shared, -V if it is a
# difference, and nothing if it is at the member level, such as (1 | personID).
# Terms that no block has stay zero.
add_up_exchangeable_blocks <- function(
  blocks,
  coefficients,
  residual_variance
) {
  # 1. Find the sign of each coefficient between the members: 1 for shared, -1
  # for difference, and 0 for member-level coefficients.
  is_member_level <- coefficients$is_member_level
  is_shared <- !is_member_level & !coefficients$is_difference
  is_difference <- !is_member_level & coefficients$is_difference
  coefficients$between_sign <- is_shared - is_difference

  # 2. Add each block to the rows and columns of its terms.
  terms <- unique(coefficients$term)
  first_covariance <- blocks[[coefficients$block[[1L]]]]$covariance
  n_draws <- dim(first_covariance)[[1L]]
  within_members <- array(0, c(n_draws, length(terms), length(terms)))
  between_members <- within_members

  for (i in unique(coefficients$block)) {
    block <- blocks[[i]]
    in_block <- coefficients[coefficients$block == i, ]
    if (block$correlated && length(unique(in_block$is_difference)) > 1L) {
      stop(
        "`", block$term, "` estimates a covariance between shared and ",
        "difference effects, so the two members are not exchangeable. Put ",
        "them in separate blocks.",
        call. = FALSE
      )
    }
    for (a in seq_len(nrow(in_block))) {
      row <- match(in_block$term[[a]], terms)
      for (b in seq_len(nrow(in_block))) {
        column <- match(in_block$term[[b]], terms)
        covariance <- block$covariance[
          , in_block$position[[a]], in_block$position[[b]]
        ]
        within_members[, row, column] <-
          within_members[, row, column] + covariance
        between_members[, row, column] <-
          between_members[, row, column] +
          in_block$between_sign[[a]] * covariance
      }
    }
  }

  # 3. Find the terms with no difference or no shared part. A member-level block
  # makes the members differ, but they share nothing in it.
  shared_only_terms <- setdiff(terms, coefficients$term[!is_shared])
  difference_only_terms <- setdiff(terms, coefficients$term[is_shared])

  # 4. With one row per member in each group, the residual is one more
  # member-level intercept.
  intercept <- match("(Intercept)", terms)
  includes_residual <- !is.null(residual_variance) && !is.na(intercept)
  if (includes_residual) {
    within_members[, intercept, intercept] <-
      within_members[, intercept, intercept] + residual_variance
    shared_only_terms <- setdiff(shared_only_terms, "(Intercept)")
  }

  # 5. Put the two members together.
  member_terms <- c(paste0("member_1: ", terms), paste0("member_2: ", terms))
  member_1 <- seq_along(terms)
  member_2 <- length(terms) + member_1
  varcov <- array(
    0,
    dim = c(n_draws, length(member_terms), length(member_terms)),
    dimnames = list(NULL, member_terms, member_terms)
  )
  varcov[, member_1, member_1] <- within_members
  varcov[, member_2, member_2] <- within_members
  varcov[, member_1, member_2] <- between_members
  varcov[, member_2, member_1] <- between_members

  return(list(
    shared_term = unique(coefficients$block_term[is_shared]),
    difference_term = unique(coefficients$block_term[is_difference]),
    member_term = unique(coefficients$block_term[is_member_level]),
    varcov = varcov,
    shared_only_terms = shared_only_terms,
    difference_only_terms = difference_only_terms,
    terms = terms,
    includes_residual = includes_residual,
    first_block = min(coefficients$block),
    last_block = max(coefficients$block)
  ))
}

# Name the blocks that no result includes, and count the dyads without a
# contrast.
message_about_left_out_blocks <- function(other_blocks, left_out, rows) {
  for (block in other_blocks) {
    left_out <- c(left_out, paste0("`", block$term, "`"))
  }
  if (length(left_out) > 0L) {
    message(
      "Left out: ", paste(left_out, collapse = ", "),
      ". The result is the covariance beyond these blocks."
    )
  }
  n_dyads <- length(unique(rows$dyad[rows$sign == 0]))
  if (n_dyads > 0L) {
    message(
      "The result does not cover ", n_dyads, " dyads, because the model has ",
      "no member contrast for them. If they are exchangeable, supply the ",
      "fitting data in `data`, and name your own contrasts in ",
      "`member_contrast`."
    )
  }
  return(invisible(left_out))
}

# Name a residual variance that no result includes, and what is missing from a
# result at the residual level, where each member has one row per group.
report_exchangeable_residual <- function(extracted, collected) {
  is_included <- FALSE
  for (result in collected) {
    is_included <- is_included || result$includes_residual
  }
  if (!is.null(extracted$residual_variance) && !is_included) {
    message(
      "No result includes the model's residual variance (",
      signif(mean(extracted$residual_variance), 3), ")."
    )
  }

  # Terms with a time structure, such as ar1() or ou(), have their own result
  # or none. glmmTMB terms start with their structure's name.
  time_structures <- "^(ar1|hetar1|ou|exp|gau|mat|toep|homtoep)\\("
  time_structured_terms <- character()
  for (block in extracted$blocks) {
    if (grepl(time_structures, block$term)) {
      time_structured_terms <- c(time_structured_terms, block$term)
    }
  }

  for (i in seq_along(collected)) {
    if (!collected[[i]]$is_residual_level) {
      next
    }
    details <- character()
    if (extracted$has_unknown_residual) {
      details <- c(details, paste0(
        "The result does not include the model's residual variance, because it ",
        "varies between rows, has its own formula, is correlated, or is not ",
        "Gaussian. The member variances are too small."
      ))
    }
    if (length(time_structured_terms) > 0L) {
      details <- c(details, paste0(
        "The result does not include ",
        paste0("`", time_structured_terms, "`", collapse = ", "),
        ", which is also part of the same-occasion residual where it ",
        "applies. See ",
        "'Adding pooled residual AR(1)' in ",
        "`vignette(\"apim\", package = \"dyadMLM\")`."
      ))
    }
    slope_terms <- setdiff(collected[[i]]$terms, "(Intercept)")
    if (length(slope_terms) > 0L) {
      details <- c(details, paste0(
        "It has the slopes ", paste0("`", slope_terms, "`", collapse = ", "),
        ". At this level they make the residual covariance depend on the ",
        "predictor. For stable random slopes, group by dyad."
      ))
    }
    if (length(details) > 0L) {
      warning(
        "`", names(collected)[[i]], "` is at the residual level, with at most ",
        "two rows per group:\n\n- ", paste(details, collapse = "\n- "),
        call. = FALSE
      )
    }
  }
  return(invisible(collected))
}

# Replace the diagonal of each covariance matrix with standard deviations and
# standardize all off-diagonal covariances to correlations.
covariance_array_to_sdcor <- function(varcov) {
  dimensions <- dim(varcov)
  if (
    !is.numeric(varcov) ||
      length(dimensions) != 3L ||
      dimensions[[2L]] != dimensions[[3L]] ||
      any(!is.finite(varcov))
  ) {
    stop(
      "Internal error: `varcov` must be a finite draw by coefficient by ",
      "coefficient array.",
      call. = FALSE
    )
  }

  # Start with NA because correlations involving an exactly zero standard
  # deviation are undefined. The diagonal is always replaced by the SD itself.
  sdcor <- array(NA_real_, dim = dimensions, dimnames = dimnames(varcov))

  for (estimate in seq_len(dimensions[[1L]])) {
    covariance <- varcov[estimate, , , drop = TRUE]
    variances <- diag(covariance)

    # These diagonals are sums of fitted component variances, so cancellation
    # cannot create a legitimate negative value, even at a model boundary.
    if (any(variances < 0)) {
      stop(
        "Internal error: the back-transformed covariance matrix contains a ",
        "negative variance.",
        call. = FALSE
      )
    }
    standard_deviations <- sqrt(variances)
    nonzero_sd_indices <- which(standard_deviations > 0)

    # Correlations are defined only where both standard deviations are non-zero.
    if (length(nonzero_sd_indices) > 0L) {
      denominators <- outer(
        standard_deviations[nonzero_sd_indices],
        standard_deviations[nonzero_sd_indices]
      )
      sdcor[estimate, nonzero_sd_indices, nonzero_sd_indices] <-
        covariance[
          nonzero_sd_indices,
          nonzero_sd_indices,
          drop = FALSE
        ] / denominators
    }
    diag(sdcor[estimate, , ]) <- standard_deviations
  }
  return(sdcor)
}

# Backend adapters ------------------------------------------------------------

# Extract normalized random-effect blocks and point-estimate covariances from
# a fitted glmmTMB model.
glmmTMB_extract_exchangeable_residual_blocks <- function(model) {
  if (!requireNamespace("glmmTMB", quietly = TRUE)) {
    stop(
      "Package `glmmTMB` must be installed to extract covariance ",
      "parameters from a `glmmTMB` model.",
      call. = FALSE
    )
  }

  # 1. Warn about random effects outside the conditional model.
  ignored_components <- character()
  if (length(model$modelInfo$reStruc$ziReStruc) > 0L) {
    ignored_components <- c(ignored_components, "zero-inflation")
  }
  if (length(model$modelInfo$reStruc$dispReStruc) > 0L) {
    ignored_components <- c(ignored_components, "dispersion")
  }
  if (length(ignored_components) > 0L) {
    warning(
      "Random effects in non-conditional `glmmTMB` components were ignored (",
      paste(ignored_components, collapse = ", "),
      "). `recover_exchangeable_covariance()` only processes conditional-model ",
      "random effects.",
      call. = FALSE
    )
  }

  # 2. Get the group of each fitted row. `flist` also has interaction groups
  # such as `coupleID:diaryday`, which are no columns of the model frame.
  re_terms <- model$modelInfo$reTrms$cond
  group_ids <- list()
  for (group in names(re_terms$flist)) {
    values <- re_terms$flist[[group]]
    group_ids[[group]] <- match(values, unique(values))
  }

  # 3. Read each block. `cnms`, `condReStruc` and `VarCorr()` list the blocks in
  # the same order.
  re_structure <- model$modelInfo$reStruc$condReStruc
  fitted_covariances <- glmmTMB::VarCorr(model)$cond
  groups <- names(re_terms$cnms)
  term_labels <- names(re_structure)
  n_blocks <- length(re_structure)

  if (
    length(re_terms$cnms) != n_blocks ||
      length(groups) != n_blocks ||
      length(term_labels) != n_blocks ||
      length(fitted_covariances) != n_blocks
  ) {
    stop(
      "Internal error: stored `glmmTMB` random-effect blocks could not be ",
      "aligned. This is unexpected for a supported model. Please report an ",
      "issue with a reproducible model and the installed versions of ",
      "`dyadMLM` and `glmmTMB`.",
      call. = FALSE
    )
  }

  blocks <- vector("list", n_blocks)
  random_effect_design <- glmmTMB::getME(model, "Z")
  first_column <- 0L
  for (i in seq_len(n_blocks)) {
    coefficients <- unname(re_terms$cnms[[i]])
    covariance_matrix <- fitted_covariances[[i]]
    covariance_structure <- names(re_structure[[i]]$blockCode)

    if (
      length(covariance_structure) != 1L ||
        anyDuplicated(coefficients) ||
        !setequal(rownames(covariance_matrix), coefficients) ||
        !setequal(colnames(covariance_matrix), coefficients)
    ) {
      stop(
        "Internal error: a `glmmTMB` covariance block could not be aligned ",
        "with its coefficients. This is unexpected for a supported model. ",
        "Please report an issue with a reproducible model and the installed ",
        "versions of `dyadMLM` and `glmmTMB`.",
        call. = FALSE
      )
    }

    # A point estimate counts as one draw.
    covariance_array <- array(
      covariance_matrix[coefficients, coefficients],
      dim = c(1L, length(coefficients), length(coefficients)),
      dimnames = list(NULL, coefficients, coefficients)
    )

    # The design has one column per group level and coefficient. Adding up a
    # coefficient's columns gives its values on the fitted rows.
    n_columns <- length(coefficients) * re_structure[[i]]$blockReps
    values <- matrix(0, nrow(random_effect_design), length(coefficients))
    for (k in seq_along(coefficients)) {
      columns <- first_column + seq(k, n_columns, by = length(coefficients))
      values[, k] <- as.vector(
        random_effect_design[, columns, drop = FALSE] %*% rep(1, length(columns))
      )
    }
    first_column <- first_column + n_columns

    blocks[[i]] <- list(
      group = groups[[i]],
      coefficients = coefficients,
      values = values,
      correlated = !covariance_structure %in% c("diag", "homdiag"),
      term = paste0(covariance_structure, "(", term_labels[[i]], ")"),
      covariance = covariance_array
    )
  }

  # 4. A Gaussian model has a residual variance outside all random-effect blocks.
  # `dispformula = ~ 0` fixes it near zero. Other formulas than `~ 1` make it
  # vary between rows. The variance of a t model isn't read either.
  family <- stats::family(model)
  dispersion_formula <- deparse1(model$modelInfo$allForm$dispformula)
  has_residual <- family$family %in% c("gaussian", "t") &&
    family$link == "identity" && dispersion_formula != "~0"
  has_known_residual <- has_residual && family$family == "gaussian" &&
    dispersion_formula == "~1"
  return(list(
    backend = "glmmTMB",
    blocks = blocks,
    group_ids = group_ids,
    residual_variance = if (has_known_residual) stats::sigma(model)^2,
    has_unknown_residual = has_residual && !has_known_residual
  ))
}

# Read a block's coefficients: their stored names, readable names, and values on
# the fitted rows.
brms_read_exchangeable_coefficients <- function(block, model_frame) {
  # `cn` records the coefficient order used by the stored covariance draws.
  block <- block[order(block$cn), , drop = FALSE]
  stored_names <- unname(block$coef)

  # model.matrix() gives the values, and names that users recognize from their
  # formula. Special brms terms, such as mo(), can't be read this way.
  values <- stats::model.matrix(block$form[[1L]], data = model_frame)
  if (ncol(values) != length(stored_names)) {
    stop(
      "Cannot read the random-effect term `", deparse1(block$form[[1L]]),
      "`. Special `brms` terms, such as `mo()`, are not supported.",
      call. = FALSE
    )
  }
  return(list(
    stored_names = stored_names,
    readable_names = colnames(values),
    values = values
  ))
}

# Extract normalized random-effect blocks and posterior covariance draws from a
# fitted single-response brms model.
brms_extract_exchangeable_residual_blocks <- function(model) {
  if (!requireNamespace("brms", quietly = TRUE)) {
    stop(
      "Package `brms` must be installed to extract covariance parameters from ",
      "a `brmsfit` model.",
      call. = FALSE
    )
  }

  # 1. Stop for unsupported models, and leave out unsupported random effects.
  if (inherits(model$formula, "mvbrmsformula")) {
    stop(
      "Multivariate `brms` models are not supported. `model` must contain one ",
      "response.",
      call. = FALSE
    )
  }

  re_terms <- model$ranef
  # Only ordinary response-mean random effects have the covariance
  # interpretation needed here.
  unsupported_parameter_rows <- nzchar(re_terms$dpar) | nzchar(re_terms$nlpar)
  if (any(unsupported_parameter_rows)) {
    warning(
      "Random effects for distributional or nonlinear parameters were ",
      "ignored. `recover_exchangeable_covariance()` only processes ordinary ",
      "response-mean random effects.",
      call. = FALSE
    )
  }
  re_terms <- re_terms[!unsupported_parameter_rows, , drop = FALSE]
  if (nrow(re_terms) == 0L) {
    return(list(backend = "brms", blocks = list(), group_ids = list()))
  }
  model_frame <- stats::model.frame(model)
  if (
    "by" %in% names(re_terms) &&
      any(!is.na(re_terms$by) & nzchar(re_terms$by))
  ) {
    stop(
      "Random-effect terms using `gr(..., by = ...)` are not supported. Refit ",
      "the exchangeable blocks without `by` before using ",
      "`recover_exchangeable_covariance()`.",
      call. = FALSE
    )
  }

  # `id` identifies one fitted covariance block, and `group` its grouping factor.
  # Several independent blocks can share a group.
  re_blocks <- unname(split(re_terms, re_terms$id))
  for (block in re_blocks) {
    if (length(unique(block$gn)) != 1L) {
      stop(
        "Linked `brms` random-effect blocks containing more than one ",
        "formula term are not supported. Fit the shared and difference terms ",
        "as separate random-effect blocks, using different `| ID |` labels or ",
        "no shared ID.",
        call. = FALSE
      )
    }
  }

  # 2. Get the group of each fitted row. The model frame of brms also has
  # interaction groups such as `coupleID:diaryday`.
  group_ids <- list()
  for (block in re_blocks) {
    group <- block$group[[1L]]
    values <- model_frame[[group]]
    if (!is.null(values) && !anyNA(values)) {
      group_ids[[group]] <- match(values, unique(values))
    }
  }

  # 3. Read each block. The stored names find its draws in `VarCorr()`, the
  # readable ones label its terms.
  fitted_covariances <- brms::VarCorr(model, summary = FALSE)
  blocks <- vector("list", length(re_blocks))
  for (i in seq_along(re_blocks)) {
    block <- re_blocks[[i]]
    block_coefficients <- brms_read_exchangeable_coefficients(
      block, model_frame
    )
    coefficients <- block_coefficients$readable_names

    group <- block$group[[1L]]
    group_covariance_draws <- fitted_covariances[[group]]
    if (is.null(group_covariance_draws) ||
        is.null(group_covariance_draws$sd)) {
      stop(
        "Internal error: `brms` covariance draws were not found for a ",
        "random-effect block. This is unexpected for a supported model. Please ",
        "report an issue with a reproducible model and the installed versions ",
        "of `dyadMLM` and `brms`.",
        call. = FALSE
      )
    }

    covariance_names <- colnames(group_covariance_draws$sd)
    if (anyDuplicated(covariance_names)) {
      stop(
        "Internal error: duplicated `brms` covariance names cannot be aligned ",
        "to separate blocks. This is unexpected for a supported model. Please ",
        "report an issue with a reproducible model and the installed versions ",
        "of `dyadMLM` and `brms`.",
        call. = FALSE
      )
    }
    coefficient_index <- match(
      block_coefficients$stored_names, covariance_names
    )
    if (anyNA(coefficient_index)) {
      stop(
        "Internal error: `brms` covariance draws could not be aligned with ",
        "their coefficients. This is unexpected for a supported model. Please ",
        "report an issue with a reproducible model and the installed versions ",
        "of `dyadMLM` and `brms`.",
        call. = FALSE
      )
    }

    sd_draws <- group_covariance_draws$sd[, coefficient_index, drop = FALSE]
    if (is.null(group_covariance_draws$cov)) {
      # When VarCorr() supplies only SD draws, reconstruct this block's
      # diagonal covariance draws.
      covariance_array <- array(
        0,
        dim = c(nrow(sd_draws), length(coefficients), length(coefficients))
      )
      for (j in seq_along(coefficients)) {
        covariance_array[, j, j] <- sd_draws[, j]^2
      }
    } else {
      covariance_array <- group_covariance_draws$cov[
        , coefficient_index, coefficient_index,
        drop = FALSE
      ]
    }
    dimnames(covariance_array) <- list(NULL, coefficients, coefficients)

    formula_rhs <- trimws(sub("^~", "", deparse1(block$form[[1L]])))
    bar <- if (isTRUE(block$cor[[1L]])) "|" else "||"
    blocks[[i]] <- list(
      group = group,
      coefficients = coefficients,
      values = block_coefficients$values,
      correlated = isTRUE(block$cor[[1L]]),
      term = paste0("(", formula_rhs, " ", bar, " ", group, ")"),
      covariance = covariance_array
    )
  }

  # 4. A Gaussian model has a residual SD outside all random-effect blocks. It is
  # unknown here when `sigma` has predictors, or when the model has a residual
  # correlation. For example, `sigma` is the SD of the daily change with ar().
  residual_sd <- fitted_covariances$residual__$sd
  family <- stats::family(model)
  has_residual <- family$family %in% c("gaussian", "student") &&
    family$link == "identity"
  has_known_residual <- has_residual && family$family == "gaussian" &&
    !is.null(residual_sd) && ncol(residual_sd) == 1L &&
    is.null(brms::brmsterms(model$formula)$dpars$mu$ac)
  return(list(
    backend = "brms",
    blocks = blocks,
    group_ids = group_ids,
    residual_variance = if (has_known_residual) residual_sd[, 1L]^2,
    has_unknown_residual = has_residual && !has_known_residual
  ))
}

#' Suggest a starting model for prepared dyadic data
#'
#' Long `glmmTMB` formulas for dyadic data are easy to get wrong by hand.
#' `suggest_dyad_model()` writes the code of a complete starting model (APIM) for
#' your prepared data. Copy the code, revise it and run it.
#'
#' @param data Data prepared with [prepare_dyad_data()], with `"apim"` in
#'   `model_types`. With repeated occasions, both partners need the same value of
#'   `time` for the same occasion, for example the time of the prompt.
#' @param outcome The outcome, with or without quotes. It must be a numeric
#'   column of your original data.
#' @param autocorrelation For intensive longitudinal data, how the model handles
#'   residuals of nearby occasions that are more alike than residuals of distant
#'   ones:
#'   * `"none"`: not at all.
#'   * `"ar1"`: `ar1()` terms, for equally spaced occasions.
#'   * `"ou"`: `ou()` terms, for unequally spaced occasions. They only allow
#'     positive correlations over time. `time` must measure elapsed time, for
#'     example in hours. Hundreds of different times need a lot
#'     of memory, so round them first, for example to the hour.
#'   * `"lagged_outcome"`: the outcomes of both partners at the previous occasion
#'     as predictors. Prepare the data with the outcome in `predictors` and in
#'     `lag1_predictors`. The lags are not centered, because centered lags of the
#'     outcome give biased effects, mostly with few occasions. Stable differences
#'     between people can also bias the effects of raw lags. Occasions without a
#'     previous one are dropped.
#'
#' @details
#' The code is a starting point, not a final model. It has actor and partner
#' effects of all prepared predictors except the outcome. Predictors must be
#' numeric, so recode groups as 0 and 1 first. The random effects describe
#' differences between dyads and, in intensive longitudinal data, between
#' occasions. Comments in the code show optional terms, such as a time trend, one
#' mean per occasion and random slopes.
#'
#' If both partners share the value of a predictor, such as weekend or relationship
#' length, there is no separate partner effect. If a predictor never changes within
#' a person, such as age in a diary study, there is no within-person effect.
#'
#' Which models you get depends on the dyad compositions in the data:
#' * One distinguishable composition: a distinguishable and an exchangeable
#'   model, and the code to compare them with [compare_nested_models()].
#' * One exchangeable composition: an exchangeable model.
#' * Several compositions: one model with separate effects and covariances for
#'   each composition. `vignette("multiple-compositions")` shows how compositions
#'   can share some of them.
#'
#' The models are for outcomes with Gaussian residuals.
#'
#' @return The code as one string of class `dyadMLM_model_suggestion`. Printing it
#'   shows the code.
#'
#' @examples
#' diary_data <- prepare_dyad_data(
#'   dyads_ild,
#'   dyad = coupleID,
#'   member = personID,
#'   role = gender,
#'   time = diaryday,
#'   predictors = provided_support,
#'   keep_compositions = "female-male",
#'   seed = 123
#' )
#'
#' suggest_dyad_model(diary_data, outcome = closeness)
#'
#' # With autocorrelation
#' suggest_dyad_model(diary_data, outcome = closeness, autocorrelation = "ar1")
#' @export
suggest_dyad_model <- function(
    data,
    outcome,
    autocorrelation = c("none", "ar1", "ou", "lagged_outcome")
  ) {
  # 1. Check the arguments.
  data_name <- deparse1(substitute(data), backtick = TRUE)
  code_before_models <- character()
  if (!is.symbol(substitute(data)) || data_name == ".") {
    # In a pipe, the data have no name that the code could use.
    data_name <- "prepared_data"
    code_before_models <- c(
      "# Save your prepared data, after any filtering, as `prepared_data` first.",
      ""
    )
  }
  autocorrelation <- rlang::arg_match(autocorrelation)
  meta <- attr(data, "dyadMLM")
  if (!"apim" %in% meta$model_types) {
    stop(
      "`data` must be the result of `prepare_dyad_data()`, with \"apim\" in ",
      "`model_types`. Some functions, such as `merge()` or `dplyr::ungroup()`, ",
      "remove the information that `prepare_dyad_data()` adds. Use them before ",
      "preparing the data.",
      call. = FALSE
    )
  }
  generated <- dyad_generated_columns(meta)
  needed_columns <- generated$column[generated$model_family %in% c("composition", "apim")]
  missing_columns <- setdiff(needed_columns, names(data))
  if (length(missing_columns) > 0L) {
    stop(
      "`data` no longer has the prepared column(s) ",
      paste0("`", missing_columns, "`", collapse = ", "),
      ". Prepare the data again and keep these columns.",
      call. = FALSE
    )
  }
  rlang::check_required(outcome)
  outcome <- select_dyad_columns(data, rlang::enquo(outcome), "outcome")
  if (length(outcome) != 1L) {
    stop("`outcome` must be one column.", call. = FALSE)
  }
  if (!is.numeric(data[[outcome]])) {
    stop(
      "The outcome `", outcome, "` must be numeric. The models are for outcomes ",
      "with Gaussian residuals.",
      call. = FALSE
    )
  }
  dyad <- meta$dyad
  time <- meta$time
  if (autocorrelation != "none" && is.null(time)) {
    stop(
      "`autocorrelation = \"", autocorrelation, "\"` needs repeated occasions. ",
      "Supply `time` in `prepare_dyad_data()`.",
      call. = FALSE
    )
  }
  if (
    autocorrelation %in% c("ar1", "ou") &&
      (is.factor(data[[time]]) || is.character(data[[time]]))
  ) {
    stop(
      "`autocorrelation = \"", autocorrelation, "\"` needs a numeric time or a date. ",
      "Convert `", time, "` and prepare the data again.",
      call. = FALSE
    )
  }

  # 2. Choose the predictors. A predictor can be raw, grand-mean centered (gmc), or
  # split into cwp and cbp. The raw one is only used if there are no centered ones,
  # because they carry the same information.
  raw_predictors <- dplyr::filter(meta$apim_predictors, .data$component == "raw")
  predictors <- meta$apim_predictors |>
    dplyr::filter(.data$predictor != outcome) |>
    dplyr::filter(
      .data$component != "raw" | all(.data$component == "raw"),
      .by = "predictor"
    )
  if (autocorrelation == "lagged_outcome") {
    # Centered lags would bias the effect of the previous outcome.
    outcome_lags <- raw_predictors |>
      dplyr::filter(.data$predictor == outcome, .data$lag == 1L)
    if (nrow(outcome_lags) == 0L) {
      stop(
        "`autocorrelation = \"lagged_outcome\"` needs lagged columns of `",
        outcome, "`. Add `", outcome, "` to both `predictors` and ",
        "`lag1_predictors` in `prepare_dyad_data()`.",
        call. = FALSE
      )
    }
    predictors <- dplyr::bind_rows(outcome_lags, predictors)
  }
  always_zero <- logical(nrow(predictors))
  for (i in seq_len(nrow(predictors))) {
    raw <- raw_predictors |>
      dplyr::filter(
        .data$predictor == predictors$predictor[[i]],
        .data$lag == predictors$lag[[i]]
      )
    raw_actor <- data[[raw$actor_column]]
    raw_partner <- data[[raw$partner_column]]
    if (!is.numeric(raw_actor)) {
      stop(
        "The predictor `", raw$predictor, "` must be numeric. Recode it as one or ",
        "more columns with 0 and 1, and prepare the data again.",
        call. = FALSE
      )
    }
    # Some centered columns are always 0, such as within-person changes in age.
    # Centering can leave tiny rounding errors.
    if (predictors$component[[i]] %in% c("cwp", "cbp") && !all(is.na(raw_actor))) {
      centered <- data[[predictors$actor_column[[i]]]]
      largest_raw_value <- max(abs(raw_actor), na.rm = TRUE)
      always_zero[[i]] <- all(abs(centered) <= 1e-12 * largest_raw_value, na.rm = TRUE)
    }
    # A predictor that both partners share, such as weekend, has no separate
    # partner effect. The raw values decide, because the centered ones differ if
    # one partner missed an occasion.
    is_same_value <- raw_actor == raw_partner
    if (any(is_same_value, na.rm = TRUE) && all(is_same_value, na.rm = TRUE)) {
      predictors$partner_column[[i]] <- NA
    }
  }
  predictors <- predictors[!always_zero, ]

  # 3. Find the rows that glmmTMB will use. Each composition needs both partners.
  model_columns <- c(outcome, predictors$actor_column, predictors$partner_column)
  model_columns <- model_columns[!is.na(model_columns)]
  complete_data <- data[stats::complete.cases(data[model_columns]), ]
  # The second row of a dyad at an occasion means that both partners are complete.
  complete_pairs <- complete_data[duplicated(complete_data[c(dyad, time)]), ]
  compositions <- dyad_compositions_with_current_counts(data)
  if (!all(compositions$composition %in% complete_pairs[[dyad_composition_col]])) {
    stop(
      "Each composition needs at least one dyad in which both partners have values ",
      "of the outcome and all predictors. With repeated occasions, both partners ",
      "also need the same value of `time` for the same occasion.",
      call. = FALSE
    )
  }
  if (!is.null(time)) {
    # With one occasion per person, differences between dyads and between occasions
    # can't be told apart.
    is_repeated <- duplicated(complete_data[c(dyad, meta$member)])
    roles <- complete_data[[dyad_composition_role_col]]
    if (!all(roles %in% roles[is_repeated])) {
      stop(
        "Each role needs at least one person with values of the outcome and all ",
        "predictors at two occasions. With one occasion, prepare the data without ",
        "`time`.",
        call. = FALSE
      )
    }
  }

  # From here on, these names are only used in the code.
  outcome_column <- outcome
  outcome <- format_code_name(outcome)
  dyad <- format_code_name(dyad)
  if (!is.null(time)) {
    time <- format_code_name(time)
  }

  # 4. Write the time as the autocorrelation terms need it.
  if (autocorrelation %in% c("ar1", "ou")) {
    # With fewer occasions, stable differences, autocorrelation and residuals
    # can't be told apart.
    n_occasions <- tapply(
      complete_data[[meta$time]],
      as.character(complete_data[[dyad_composition_col]]),
      dplyr::n_distinct
    )
    if (min(n_occasions) < 4L) {
      stop(
        "`autocorrelation = \"", autocorrelation, "\"` needs at least four ",
        "occasions with values of the outcome and all predictors in each ",
        "composition. One has ", min(n_occasions), ". Use ",
        "`autocorrelation = \"none\"`.",
        call. = FALSE
      )
    }
  }
  if (autocorrelation == "ar1") {
    occasion <- paste0("factor(", time, ")")
    # ar1() goes by position, so unequal gaps would give wrong results.
    gaps <- diff(sort(unique(complete_data[[meta$time]])))
    if (max(gaps) - min(gaps) > 1e-6 * max(gaps)) {
      stop(
        "`autocorrelation = \"ar1\"` needs equally spaced occasions. The gaps ",
        "between the values of `", meta$time, "` range from ", format(min(gaps)),
        " to ", format(max(gaps)), ". Use `autocorrelation = \"ou\"`.",
        call. = FALSE
      )
    }
  }
  if (autocorrelation == "ou") {
    # ou() starts at a rate of 1 per unit of time. If the usual gap is much larger,
    # such as 24 hours, the model doesn't converge.
    person_gaps <- complete_data |>
      dplyr::ungroup() |>
      dplyr::reframe(
        gap = diff(sort(as.numeric(.data[[meta$time]]))),
        .by = dplyr::all_of(c(meta$dyad, meta$member))
      )
    average_gap <- signif(mean(person_gaps$gap), 2L)
    occasion <- ".dy_elapsed_time"
    code_before_models <- c(
      code_before_models,
      write_comment(
        "ou() needs the time in this form.", paste0("`", meta$time, "`"), "must measure elapsed time, for",
        "example in hours, not count occasions. Dividing it by the average gap",
        "between occasions helps the model converge. Hundreds of different times",
        "need a lot of memory. If you have that many, round them before you prepare",
        "the data, for example to the hour, but keep the occasions of a dyad apart."
      ),
      paste0(
        data_name, "$.dy_elapsed_time <- glmmTMB::numFactor(as.numeric(",
        data_name, "$", time, ") / ", average_gap, ")"
      ),
      ""
    )
  }

  # 5. Collect the columns for the random effects of each composition.
  has_one_composition <- nrow(compositions) == 1L
  indicator_columns <- generated$column[generated$column_role == "composition_indicator"]
  contrast_columns <- generated$column[generated$column_role == "member_contrast"]

  all_indicators <- character()
  random_blocks <- list()
  shared_and_difference <- character()
  for (i in seq_len(nrow(compositions))) {
    # The columns of a composition are 0 in all other compositions.
    rows <- data[data[[dyad_composition_col]] == compositions$composition[[i]], ]
    indicators <- indicator_columns[colSums(rows[indicator_columns] != 0) > 0]
    contrast <- contrast_columns[colSums(rows[contrast_columns] != 0) > 0]
    if (length(contrast) == 0L) {
      stop(
        "The model needs a member contrast. Prepare the data with ",
        "`include_arbitrary_member_contrast = TRUE`.",
        call. = FALSE
      )
    }

    # The shared column is 1 for both partners.
    if (has_one_composition) {
      shared <- "1"
    } else if (length(indicators) == 2L) {
      shared <- paste0("I(", indicators[[1L]], " + ", indicators[[2L]], ")")
    } else {
      shared <- indicators
    }
    shared_and_difference <- c(shared_and_difference, shared, contrast)

    # Distinguishable dyads have one block with both roles. Exchangeable dyads
    # have a shared and a difference block.
    all_indicators <- c(all_indicators, indicators)
    if (compositions$dyad_type[[i]] == "distinguishable") {
      blocks <- list(indicators)
    } else {
      blocks <- list(shared, contrast)
    }
    composition <- as.character(compositions$composition[[i]])
    composition <- gsub(dyad_composition_sep, "-", composition, fixed = TRUE)
    names(blocks) <- rep(composition, length(blocks))
    random_blocks <- c(random_blocks, blocks)
  }

  # 6. Decide which models to show.
  separate_effects <- list(intercepts = all_indicators, random_blocks = random_blocks)
  pooled_effects <- list(
    intercepts = "1",
    random_blocks = as.list(shared_and_difference)
  )
  if (!has_one_composition) {
    models <- list(full = separate_effects)
  } else if (compositions$dyad_type == "distinguishable") {
    models <- list(distinguishable = separate_effects, exchangeable = pooled_effects)
  } else {
    models <- list(exchangeable = pooled_effects)
  }
  model_titles <- c(
    distinguishable = "# Distinguishable model: effects and variances can differ by role",
    exchangeable = "# Exchangeable model: both partners have the same effects and variances",
    full = "# Full model: effects and variances can differ by composition and role"
  )

  # 7. Write the models. A comment always stands before a term, so the terms can
  # be joined with a plus.
  model_code <- character()
  for (model_name in names(models)) {
    model <- models[[model_name]]
    terms <- write_intercepts(model$intercepts)

    # What depends on the model in the comments
    if (model_name == "distinguishable") {
      one_term_per <- ", one term per role like the effects above"
      same_slopes <- "each for both roles"
    } else if (model_name == "exchangeable") {
      one_term_per <- ""
      same_slopes <- "and the same ones in both blocks"
    } else {
      one_term_per <- ", one term per role or composition like the effects above"
      same_slopes <- paste(
        "each for both roles of distinguishable dyads, and the same ones in both",
        "blocks of exchangeable dyads"
      )
    }
    if (model_name != "exchangeable") {
      terms[[2L]] <- paste0("# Intercepts\n    ", terms[[2L]])
    }

    # Fixed effects. Means per occasion must come before the predictors. Otherwise
    # R leaves out one occasion for one of the roles.
    next_comment <- character()
    has_occasion_means <- !is.null(time) && autocorrelation != "ou"
    if (has_occasion_means) {
      replaces <- "Keep the 0 and use the lines below in place of the intercepts."
      if (model_name == "exchangeable") {
        replaces <- "Add the line below."
      }
      next_comment <- c(
        write_comment(
          "Optional: a separate mean for each occasion.", replaces, "Leave out the time trend and",
          "predictors that are the same for everyone at an occasion."
        ),
        paste("#", multiply_columns(model$intercepts, paste0("factor(", time, ")")), "+"),
        ""
      )
    }
    for (i in seq_len(nrow(predictors))) {
      predictor <- predictors[i, ]
      columns <- c(predictor$actor_column, predictor$partner_column)
      effects <- multiply_columns(model$intercepts, columns[!is.na(columns)])
      level <- switch(
        predictor$component,
        cwp = "within-person ",
        cbp = "between-person ",
        ""
      )
      kind <- "actor and partner effects"
      no_partner_effect <- character()
      if (is.na(predictor$partner_column)) {
        kind <- "effect"
        no_partner_effect <- paste(
          "(both partners have the same raw value whenever both are observed, so there is",
          "no separate partner effect)"
        )
      }
      if (predictor$lag == 1L) {
        kind <- paste(kind, "of the previous occasion")
      }
      if (predictor$predictor == outcome_column) {
        comment <- write_comment(
          paste0(outcome_column, ":"), "values of the actor and the partner at",
          paste0("`", meta$time, "`"), "- 1, not centered. Stable differences between",
          "people can bias these effects, mostly with few occasions. Rows without these",
          "values are dropped, so compare models only if they use the same rows."
        )
      } else {
        comment <- write_comment(
          paste0(predictor$predictor, ": ", level, kind),
          no_partner_effect
        )
      }
      terms <- c(terms, add_comment(effects, c(next_comment, comment)))
      next_comment <- character()
    }
    next_comment <- c(
      next_comment,
      write_comment(paste0("Add covariates here (numeric or 0/1)", one_term_per, "."))
    )

    # Random effects
    block_comment <- character()
    if (model_name == "exchangeable" || "exchangeable" %in% compositions$dyad_type) {
      block_comment <- write_comment(
        "Exchangeable partners have two blocks: one for what they share, and one with",
        "the member contrast (-1 and 1) for how they differ."
      )
    }
    if (is.null(time)) {
      comment <- c(
        next_comment,
        "",
        "# Residual variances and covariance of the two partners",
        block_comment
      )
      terms <- c(terms, add_comment(write_us_terms(model$random_blocks, dyad), comment))
    } else {
      changing_predictors <- predictors[predictors$component != "cbp", ]
      slopes <- c(
        changing_predictors$actor_column,
        changing_predictors$partner_column,
        time
      )
      time_effect <- "the trend"
      if (has_occasion_means) {
        time_effect <- "the trend or the means per occasion"
      }
      comment <- c(
        next_comment,
        "",
        "# If time is numeric, consider a linear trend:",
        paste("#", multiply_columns(model$intercepts, time), "+"),
        "",
        "# Stable differences between dyads and between partners",
        block_comment,
        write_comment(
          "The commented lines are optional random slopes. Choose predictors that",
          "change within people and whose effects you expect to differ between people.",
          "Add only a few,", paste0(same_slopes, "."), "A slope of", time, "also needs",
          time_effect, "above."
        )
      )
      stable_differences <- write_us_terms(
        model$random_blocks,
        dyad,
        slopes[!is.na(slopes)]
      )
      if (model_name == "full") {
        # Label the first block of each composition.
        is_first_block <- !duplicated(names(model$random_blocks))
        stable_differences[is_first_block] <- paste0(
          "\n    # ", names(model$random_blocks)[is_first_block], " dyads\n    ",
          stable_differences[is_first_block]
        )
      }
      terms <- c(terms, add_comment(stable_differences, comment))

      comment <- write_comment(
        "Residual variances and covariance of the two partners that are specific to",
        "one occasion"
      )
      residuals <- write_us_terms(model$random_blocks, paste0(dyad, ":", time))
      terms <- c(terms, add_comment(residuals, comment))
    }
    if (autocorrelation %in% c("ar1", "ou")) {
      processes <- character()
      for (column in shared_and_difference) {
        processes <- c(processes, paste0(
          autocorrelation, "(0 + ", multiply_columns(column, occasion), " | ", dyad, ")"
        ))
      }
      comment <- write_comment(
        "Autocorrelation: what carries over from one occasion to the next, as a shared",
        "and a difference process (explained below)"
      )
      terms <- c(terms, add_comment(processes, comment))
    }

    model_code <- c(
      model_code,
      model_titles[[model_name]],
      paste0("model_", model_name, " <- glmmTMB::glmmTMB("),
      paste0("  ", outcome, " ~ ", paste(terms, collapse = " +\n    "), ","),
      "  dispformula = ~ 0, # Residual variance is in the random part",
      "  family = gaussian(),",
      paste0("  data = ", data_name, ","),
      "  # Fixes the leftover residual SD at 0.1% of the outcome's SD",
      "  control = glmmTMB::glmmTMBControl(",
      paste0(
        "    zerodisp_val = log(0.001 * sd(", data_name, "$", outcome,
        ", na.rm = TRUE))"
      ),
      "  )",
      ")",
      ""
    )
  }

  # 8. Write what to do with the fitted models.
  code_after_models <- character()
  has_processes <- autocorrelation %in% c("ar1", "ou")
  if (autocorrelation == "none" && !is.null(time)) {
    code_after_models <- c(
      write_comment(
        "Residuals of nearby occasions are often correlated. See the argument",
        "`autocorrelation` of dyadMLM::suggest_dyad_model()."
      ),
      ""
    )
  }
  if (has_processes) {
    from_models <- "the model"
    if (length(models) == 2L) {
      from_models <- "both models"
    }
    each_composition <- character()
    if (!has_one_composition) {
      each_composition <- "Each composition has its own two processes."
    }
    weak_correlation <- "a correlation near 0"
    only_positive <- character()
    if (autocorrelation == "ou") {
      weak_correlation <- "correlations near 0 even across short gaps"
      only_positive <- paste(
        "ou() only allows positive correlations over time. The partners can still be",
        "negatively correlated."
      )
    }
    code_after_models <- c(
      write_comment(
        "Autocorrelation: the shared process moves both partners together, the",
        "difference process moves them in opposite directions.", each_composition,
        only_positive
      ),
      "#",
      write_comment(
        "If a model doesn't converge, one of the processes may hardly carry over. Look",
        "in glmmTMB::VarCorr() for a process with an SD near 0 compared with the SD of",
        "the outcome, or with", paste0(weak_correlation, "."), "If you find one, try",
        "removing only this process from", paste0(from_models, "."), "The last term of the",
        "formula must then end with a comma, not a plus."
      ),
      ""
    )
    if ("distinguishable" %in% compositions$dyad_type) {
      not_nested <- character()
      if (has_one_composition) {
        not_nested <- paste(
          "The exchangeable model is then no longer nested in that model, so compare",
          "the two by AIC, not with compare_nested_models()."
        )
      }
      code_after_models <- c(
        code_after_models,
        write_comment(
          "The two processes are the same for both roles of a dyad. To let their size and",
          "correlation differ by role, use one process per role plus a shared or a",
          "difference one.", not_nested, "See the APIM vignette:"
        ),
        paste0(
          "# https://pascal-kueng.github.io/dyadMLM/articles/apim.html",
          "#distinguishable-residual-ar1"
        ),
        ""
      )
    }
  }
  if (has_one_composition || "exchangeable" %in% compositions$dyad_type) {
    last_model <- names(models)[[length(models)]]
    partners <- "the two partners"
    if (!has_one_composition) {
      partners <- "the two partners in exchangeable dyads"
    }
    large_matrix <- character()
    if (has_processes) {
      a_matrix <- "a large matrix"
      if (!has_one_composition) {
        a_matrix <- "a large matrix for each composition,"
      }
      if (!has_one_composition && "distinguishable" %in% compositions$dyad_type) {
        partners <- paste(
          partners, "and, for the autocorrelation only, in distinguishable dyads"
        )
      }
      large_matrix <- paste0(
        "The result for the ", autocorrelation, "() terms is ", a_matrix, " with one ",
        "row per partner and occasion. The result for ", dyad, ":", time, " doesn't ",
        "include them, so it is only one part of the residuals of an occasion."
      )
    }
    code_after_models <- c(
      code_after_models,
      write_comment(
        "Variances and correlations of", paste0(partners, ","), "calculated from the",
        "shared and difference blocks.", large_matrix
      ),
      paste0(
        "dyadMLM::recover_exchangeable_covariance(model_", last_model,
        ", dyad = ", dyad, ")"
      ),
      ""
    )
  }
  if (length(models) == 2L) {
    same_terms <- "covariates."
    if (!is.null(time)) {
      same_terms <-
        "covariates, effects of time and random slopes, each slope for both roles."
    }
    not_tested <- character()
    if (has_processes) {
      not_tested <- paste(
        "Both also use the same two autocorrelation processes for both roles, so the",
        "test can't show whether the roles differ in them. If they do, the result can",
        "be misleading."
      )
    }
    code_after_models <- c(
      code_after_models,
      write_comment(
        "Do the two roles differ? Both models need the same", same_terms, not_tested
      ),
      "dyadMLM::compare_nested_models(model_exchangeable, model_distinguishable)",
      ""
    )
  }
  if (!has_one_composition) {
    code_after_models <- c(
      code_after_models,
      "# Compositions can share effects or covariances. How to pool and compare them:",
      "# https://pascal-kueng.github.io/dyadMLM/articles/multiple-compositions.html",
      ""
    )
  }

  code <- c(
    "# Suggested starting point. Check and revise it before you interpret results.",
    "",
    code_before_models,
    model_code,
    code_after_models
  )
  suggestion <- paste(code, collapse = "\n")
  suggestion <- gsub("\n +\n", "\n\n", suggestion) # No spaces in empty lines
  class(suggestion) <- "dyadMLM_model_suggestion"
  return(suggestion)
}

#' @export
print.dyadMLM_model_suggestion <- function(x, ...) {
  cat(x)
  invisible(x)
}

# Names such as `my-outcome` need backticks in code. Otherwise R reads a minus.
format_code_name <- function(name) {
  return(deparse1(as.name(name), backtick = TRUE))
}

# Multiplies every column with every variable. The column "1" stands for all rows.
multiply_columns <- function(columns, variables) {
  if (identical(columns, "1")) {
    return(variables)
  }
  terms <- character()
  for (variable in variables) {
    terms <- c(terms, paste0(columns, ":", variable))
  }
  return(terms)
}

# Columns replace the common intercept "1", so they need a 0.
write_intercepts <- function(columns) {
  if (identical(columns, "1")) {
    return("1")
  }
  return(c("0", columns))
}

# Writes one us() term per block. Random slopes are commented out.
write_us_terms <- function(random_blocks, grouping, slopes = character()) {
  us_terms <- character()
  for (columns in random_blocks) {
    effects <- paste(write_intercepts(columns), collapse = " + ")
    if (length(slopes) == 0L) {
      us_term <- paste0("us(", effects, " | ", grouping, ")")
    } else {
      lines <- c(
        paste0("us(", effects),
        paste("# +", multiply_columns(columns, slopes)),
        paste0("| ", grouping, ")")
      )
      us_term <- paste(lines, collapse = "\n       ")
    }
    us_terms <- c(us_terms, us_term)
  }
  return(us_terms)
}

# Puts an empty line and a comment before the first term.
add_comment <- function(terms, comment) {
  comment <- paste0("\n    ", comment, collapse = "")
  terms[[1L]] <- paste0(comment, "\n    ", terms[[1L]])
  return(terms)
}

# Joins the texts and wraps them to comment lines. Inside a formula, the lines have
# up to 80 characters.
write_comment <- function(...) {
  return(strwrap(paste(c(...), collapse = " "), width = 75L, prefix = "# "))
}

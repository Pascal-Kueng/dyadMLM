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
  autocorrelation <- rlang::arg_match(autocorrelation)
  has_processes <- autocorrelation %in% c("ar1", "ou")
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
  if (!is.numeric(data[[outcome]]) || outcome %in% generated$column) {
    stop(
      "The outcome `", outcome, "` must be a numeric column of your original data. ",
      "The models are for outcomes with Gaussian residuals.",
      call. = FALSE
    )
  }
  has_time <- !is.null(meta$time)
  if (autocorrelation != "none" && !has_time) {
    stop(
      "`autocorrelation = \"", autocorrelation, "\"` needs repeated occasions. ",
      "Supply `time` in `prepare_dyad_data()`.",
      call. = FALSE
    )
  }
  if (
    has_processes &&
      (is.factor(data[[meta$time]]) || is.character(data[[meta$time]]))
  ) {
    stop(
      "`autocorrelation = \"", autocorrelation, "\"` needs a numeric time or a date. ",
      "Convert `", meta$time, "` and prepare the data again.",
      call. = FALSE
    )
  }
  if (autocorrelation == "ou" && getOption("OutDec") != ".") {
    # glmmTMB reads a time such as 1,5 as two numbers.
    stop(
      "`autocorrelation = \"ou\"` doesn't work with decimal commas. Run ",
      "`options(OutDec = \".\")` first.",
      call. = FALSE
    )
  }

  # 2. Choose the predictors. A predictor can be raw, grand-mean centered (gmc), or
  # split into cwp and cbp. The raw one is only used if there are no centered ones,
  # because they carry the same information.
  raw_predictors <- dplyr::filter(meta$apim_predictors, .data$component == "raw")
  predictors <- meta$apim_predictors |>
    dplyr::filter(
      .data$predictor != outcome,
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
  # The raw values decide which effects a predictor can have.
  predictors <- dplyr::left_join(
    predictors,
    raw_predictors,
    by = c("predictor", "lag"),
    suffix = c("", "_raw")
  )
  always_zero <- logical(nrow(predictors))
  for (i in seq_len(nrow(predictors))) {
    predictor <- predictors[i, ]
    raw_actor <- data[[predictor$actor_column_raw]]
    raw_partner <- data[[predictor$partner_column_raw]]
    if (!is.numeric(raw_actor)) {
      stop(
        "The predictor `", predictor$predictor, "` must be numeric. Recode it as ",
        "one or more columns with 0 and 1, and prepare the data again.",
        call. = FALSE
      )
    }
    # Centering can leave tiny rounding errors.
    tolerance <- 1e-12 * max(abs(raw_actor), 0, na.rm = TRUE)
    is_zero <- function(x) {
      any(!is.na(x)) && all(abs(x) <= tolerance, na.rm = TRUE)
    }

    # Some centered columns are always 0, such as within-person changes in age.
    actor <- data[[predictor$actor_column]]
    partner <- data[[predictor$partner_column]]
    if (predictor$component %in% c("cwp", "cbp")) {
      always_zero[[i]] <- is_zero(actor)
    }

    # A predictor that both partners share, such as weekend, has no separate
    # partner effect. Compare the raw values, because the centered ones can differ
    # if one partner missed an occasion. Stable predictors, such as age, are
    # compared by person, because partners may have answered on different days.
    # Their within-person row comes first and is always 0.
    is_stable <- predictor$component == "cbp" &&
      any(always_zero[predictors$predictor == predictor$predictor])
    difference <- if (is_stable) actor - partner else raw_actor - raw_partner
    if (is_zero(difference)) {
      predictors$partner_column[[i]] <- NA
    }
  }
  predictors <- predictors[!always_zero, ]

  # 3. Check the rows that glmmTMB will use. Each composition needs both partners.
  model_columns <- c(outcome, predictors$actor_column, predictors$partner_column)
  model_columns <- model_columns[!is.na(model_columns)]
  complete_data <- dplyr::ungroup(data[stats::complete.cases(data[model_columns]), ])
  # The second row of a dyad at an occasion means that both partners are complete.
  complete_pairs <- complete_data[duplicated(complete_data[c(meta$dyad, meta$time)]), ]
  compositions <- dyad_compositions_with_current_counts(data)
  if (
    nrow(complete_pairs) == 0L ||
      !all(compositions$composition %in% complete_pairs[[dyad_composition_col]])
  ) {
    stop(
      "Each composition needs at least one dyad in which both partners have values ",
      "of the outcome and all predictors. With repeated occasions, both partners ",
      "also need the same value of `time` for the same occasion.",
      call. = FALSE
    )
  }
  if (has_time) {
    # With one occasion per person, differences between dyads and between occasions
    # can't be told apart.
    is_repeated <- duplicated(complete_data[c(meta$dyad, meta$member)])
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
  if (has_processes) {
    # With fewer occasions, stable differences, autocorrelation and residuals
    # can't be told apart.
    occasions <- complete_data |>
      dplyr::summarise(
        n = dplyr::n_distinct(.data[[meta$time]]),
        .by = dplyr::all_of(dyad_composition_col)
      )
    if (min(occasions$n) < 4L) {
      stop(
        "`autocorrelation = \"", autocorrelation, "\"` needs at least four ",
        "occasions with values of the outcome and all predictors in each ",
        "composition. One has ", min(occasions$n), ". Use ",
        "`autocorrelation = \"none\"`.",
        call. = FALSE
      )
    }
  }
  if (autocorrelation == "ar1") {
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

  # 4. Start the code with the names of the data and columns.
  code <- c(
    "# Suggested starting point. Check and revise it before you interpret results.",
    ""
  )
  data_name <- deparse1(substitute(data), backtick = TRUE)
  if (!is.symbol(substitute(data)) || data_name == ".") {
    # In a pipe, the data have no name that the code could use.
    data_name <- "prepared_data"
    code <- c(
      code,
      "# Save your prepared data, after any filtering, as `prepared_data` first.",
      ""
    )
  }
  outcome_code <- format_code_name(outcome)
  dyad_code <- format_code_name(meta$dyad)
  if (has_time) {
    time_code <- format_code_name(meta$time)
    occasion <- paste0("factor(", time_code, ")")
  }
  if (autocorrelation == "ou") {
    occasion <- ".dy_elapsed_time"
    # ou() starts at a rate of 1 per unit of time. If the usual gap is much larger,
    # such as 24 hours, the model doesn't converge.
    person_gaps <- complete_data |>
      dplyr::reframe(
        gap = diff(sort(as.numeric(.data[[meta$time]]))),
        .by = dplyr::all_of(c(meta$dyad, meta$member))
      )
    average_gap <- signif(mean(person_gaps$gap), 2L)
    code <- c(
      code,
      write_comment(
        "ou() needs the time in this form.", paste0("`", meta$time, "`"),
        "must measure elapsed time, for example in hours, not count occasions.",
        "Dividing it by the average gap between occasions helps the model converge.",
        "Hundreds of different times need a lot of memory. If you have that many,",
        "round them before you prepare the data, for example to the hour, but keep",
        "the occasions of a dyad apart. ou() only allows positive correlations over",
        "time. The partners can still be negatively correlated."
      ),
      paste0(
        data_name, "$", occasion, " <- glmmTMB::numFactor(as.numeric(",
        data_name, "$", time_code, ") / ", average_gap, ")"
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
  shared_and_deviation <- character()
  for (i in seq_len(nrow(compositions))) {
    # The columns of a composition are 0 in all other compositions.
    composition <- as.character(compositions$composition[[i]])
    rows <- data[data[[dyad_composition_col]] == composition, ]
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

    # Distinguishable dyads have one block with both roles. Exchangeable dyads
    # have a shared and a deviation block.
    if (compositions$dyad_type[[i]] == "distinguishable") {
      random_blocks[[composition]] <- list(indicators)
    } else {
      random_blocks[[composition]] <- list(shared, contrast)
    }
    all_indicators <- c(all_indicators, indicators)
    shared_and_deviation <- c(shared_and_deviation, shared, contrast)
  }

  # 6. Decide which models to show.
  models <- list()
  if (!has_one_composition) {
    models$full <- list(
      title = c(
        "# Full model: effects and variances can differ by composition, and by role in",
        "# distinguishable dyads"
      ),
      intercepts = all_indicators,
      random_blocks = random_blocks
    )
  } else {
    if (compositions$dyad_type == "distinguishable") {
      models$distinguishable <- list(
        title = "# Distinguishable model: effects and variances can differ by role",
        intercepts = all_indicators,
        random_blocks = random_blocks
      )
    }
    models$exchangeable <- list(
      title = "# Exchangeable model: both partners have the same effects and variances",
      intercepts = "1",
      random_blocks = list(as.list(shared_and_deviation))
    )
  }
  has_exchangeable_blocks <-
    has_one_composition || "exchangeable" %in% compositions$dyad_type

  # 7. Write the models. All terms end with a plus. The last one gets a comma below.
  for (model_name in names(models)) {
    model <- models[[model_name]]

    # Intercepts. Means per occasion must come before the predictors. Otherwise R
    # leaves out one occasion for one of the roles. The times for ou() are usually
    # too different for them.
    if (model_name == "exchangeable") {
      first_term <- "1"
      terms <- character()
      how_to_add_means <- "Add the line below."
    } else {
      first_term <- "0"
      terms <- c("# Intercepts", paste(model$intercepts, "+"))
      how_to_add_means <- "Keep the 0 and use the lines below in place of the intercepts."
    }
    if (has_time && autocorrelation != "ou") {
      terms <- c(
        terms,
        "",
        write_comment(
          "Optional: a separate mean for each occasion.", how_to_add_means,
          "Leave out the time trend and predictors that are the same for everyone at",
          "an occasion."
        ),
        paste("#", multiply_columns(model$intercepts, occasion), "+")
      )
    }

    # Predictors, covariates and time
    for (i in seq_len(nrow(predictors))) {
      predictor <- predictors[i, ]
      previous <- ""
      if (predictor$lag == 1L) {
        previous <- " at the previous occasion"
      }
      level <- switch(
        predictor$component,
        cwp = "within-person",
        cbp = "between-person"
      )
      effects <- "actor and partner effects"
      if (is.na(predictor$partner_column)) {
        effects <- paste(
          "effect (both partners have the same raw value whenever both are observed,",
          "so there is no separate partner effect)"
        )
      }
      comment <- c(paste0(predictor$predictor, previous, ":"), level, effects)
      if (predictor$predictor == outcome) {
        comment <- c(
          comment, "of the values at", paste0("`", meta$time, "`"),
          "- 1, not centered. Stable differences between people can bias these",
          "effects, mostly with few occasions. Rows without these values are dropped,",
          "so compare models only if they use the same rows."
        )
      }
      columns <- c(predictor$actor_column, predictor$partner_column)
      terms <- c(
        terms,
        "",
        write_comment(comment),
        paste(multiply_columns(model$intercepts, columns), "+")
      )
    }
    terms <- c(
      terms,
      "",
      "# Add covariates here (numeric or 0/1):",
      paste("#", multiply_columns(model$intercepts, "covariate"), "+")
    )
    if (has_time) {
      terms <- c(
        terms,
        "",
        "# If time is numeric, consider a linear trend:",
        paste("#", multiply_columns(model$intercepts, time_code), "+")
      )
    }

    # Random effects
    if (has_exchangeable_blocks && model_name != "distinguishable") {
      terms <- c(
        terms,
        "",
        write_comment(
          "Below, exchangeable partners have two blocks: a shared block for what they",
          "have in common, and a deviation block with the member contrast (-1 and 1) for",
          "how each partner deviates from it."
        )
      )
    }
    residual_comment <- "Residual variances and covariance of the two partners"
    residual_group <- dyad_code
    if (has_time) {
      residual_comment <- paste(residual_comment, "that are specific to one occasion")
      residual_group <- paste0(dyad_code, ":", time_code)

      changing_predictors <- predictors[predictors$component != "cbp", ]
      slopes <- c(
        changing_predictors$actor_column,
        changing_predictors$partner_column,
        time_code
      )
      terms <- c(
        terms,
        "",
        "# Stable differences between dyads and between partners",
        write_comment(
          "The commented lines are optional random slopes. Choose predictors that",
          "change within people and whose effects you expect to differ between people.",
          "Add only a few, and always both lines",
          if (model_name == "full") "of a composition",
          "that end with the same column. A slope of", time_code, "also needs an effect",
          "of time above."
        )
      )
      for (i in seq_along(model$random_blocks)) {
        if (model_name == "full") {
          composition <- names(model$random_blocks)[[i]]
          composition <- gsub(dyad_composition_sep, "-", composition, fixed = TRUE)
          terms <- c(terms, "", paste("#", composition, "dyads"))
        }
        terms <- c(terms, write_us_terms(model$random_blocks[[i]], dyad_code, slopes))
      }
    }
    terms <- c(terms, "", write_comment(residual_comment))
    for (blocks in model$random_blocks) {
      terms <- c(terms, write_us_terms(blocks, residual_group))
    }
    if (has_processes) {
      terms <- c(
        terms,
        "",
        write_comment(
          "Autocorrelation: what carries over from one occasion to the next, as a shared",
          "and a deviation process (explained below)"
        ),
        paste0(
          autocorrelation, "(0 + ",
          multiply_columns(shared_and_deviation, occasion), " | ", dyad_code, ") +"
        )
      )
    }

    n_terms <- length(terms)
    terms[[n_terms]] <- sub(" \\+$", ",", terms[[n_terms]])
    is_text <- nzchar(terms)
    terms[is_text] <- paste0("    ", terms[is_text])
    code <- c(
      code,
      model$title,
      paste0("model_", model_name, " <- glmmTMB::glmmTMB("),
      paste0("  ", outcome_code, " ~ ", first_term, " +"),
      terms,
      "  dispformula = ~ 0, # Residual variance is in the random part",
      "  family = gaussian(),",
      paste0("  data = ", data_name, ","),
      "  # Fixes the leftover residual SD at 0.1% of the outcome's SD",
      "  control = glmmTMB::glmmTMBControl(",
      paste0(
        "    zerodisp_val = log(0.001 * sd(", data_name, "$", outcome_code,
        ", na.rm = TRUE))"
      ),
      "  )",
      ")",
      ""
    )
  }

  # 8. Write what to do with the fitted models.
  if (autocorrelation == "none" && has_time) {
    code <- c(
      code,
      write_comment(
        "Residuals of nearby occasions are often correlated. See the argument",
        "`autocorrelation` of dyadMLM::suggest_dyad_model()."
      ),
      ""
    )
  }
  if (has_processes) {
    code <- c(
      code,
      write_comment(
        "Autocorrelation: a shared process moves both partners together, a deviation",
        "process moves them in opposite directions."
      ),
      "#",
      write_comment(
        "If a model doesn't converge, one of the processes may hardly carry over. Look",
        "in glmmTMB::VarCorr() for a process with an SD near 0 compared with the SD of",
        "the outcome, or with a correlation near 0 even between occasions close in",
        "time. If you find one, try removing only this process from each model. The last",
        "term of the formula must then end with a comma, not a plus."
      ),
      ""
    )
    if ("distinguishable" %in% compositions$dyad_type) {
      code <- c(
        code,
        write_comment(
          "The two processes are the same for both roles of a dyad. To let their size",
          "and correlation differ by role, use one process per role plus a shared or a",
          "deviation one. See the APIM vignette:"
        ),
        paste0(
          "# https://pascal-kueng.github.io/dyadMLM/articles/apim.html",
          "#distinguishable-residual-ar1"
        ),
        ""
      )
    }
  }
  if (has_exchangeable_blocks || has_processes) {
    last_model <- names(models)[[length(models)]]
    code <- c(
      code,
      write_comment(
        "Variances and correlations of the two partners, calculated from each pair of",
        "a shared and a deviation term.",
        if (has_processes) {
          paste0(
            "Each pair of ", autocorrelation, "() terms gives a large matrix with one ",
            "row per partner and occasion. The terms for ", residual_group,
            " don't include them, so they describe only a part of the residuals of ",
            "an occasion."
          )
        }
      ),
      paste0(
        "dyadMLM::recover_exchangeable_covariance(model_", last_model,
        ", dyad = ", dyad_code, ")"
      ),
      ""
    )
  }
  if (length(models) == 2L) {
    code <- c(
      code,
      write_comment(
        "Do the two roles differ? If you add or remove a term, do it in both models",
        "and for both roles.",
        if (has_processes) {
          paste(
            "The models also use the same two autocorrelation processes for both roles,",
            "so the test can't show whether the roles differ in them. If they do, the",
            "result can be misleading. With one process per role in the distinguishable",
            "model, the models are no longer nested. Then compare them by AIC, not with",
            "compare_nested_models()."
          )
        }
      ),
      "dyadMLM::compare_nested_models(model_exchangeable, model_distinguishable)",
      ""
    )
  }
  if (!has_one_composition) {
    code <- c(
      code,
      write_comment(
        "Each composition has its own terms. Compositions can also share effects or",
        "covariances. How to pool and compare them:"
      ),
      "# https://pascal-kueng.github.io/dyadMLM/articles/multiple-compositions.html",
      ""
    )
  }

  suggestion <- paste(code, collapse = "\n")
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

# Multiplies every column with every variable. The column "1" stands for all rows,
# so it is left out. A missing variable is a partner effect that the model leaves out.
multiply_columns <- function(columns, variables) {
  products <- character()
  for (variable in variables[!is.na(variables)]) {
    products <- c(products, paste0(columns, ":", variable))
  }
  return(sub("^1:", "", products))
}

# Writes one us() term per block. Random slopes are commented out.
write_us_terms <- function(blocks, group, slopes = character()) {
  lines <- character()
  for (columns in blocks) {
    intercepts <- paste(c("0", columns), collapse = " + ")
    if (identical(columns, "1")) {
      intercepts <- "1"
    }
    if (length(slopes) == 0L) {
      lines <- c(lines, paste0("us(", intercepts, " | ", group, ") +"))
    } else {
      lines <- c(
        lines,
        paste0("us(", intercepts),
        paste("   # +", multiply_columns(columns, slopes)),
        paste0("   | ", group, ") +")
      )
    }
  }
  return(lines)
}

# Joins the texts and wraps them to comment lines. Inside a formula, the lines have
# up to 80 characters. A text with an `if` is left out when the condition is false.
write_comment <- function(...) {
  return(strwrap(paste(c(...), collapse = " "), width = 75L, prefix = "# "))
}

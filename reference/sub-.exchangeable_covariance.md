# Subset recovered exchangeable member-level covariance

Keeps the class, so that a subset such as `result[2]` prints like the
full result.

## Usage

``` r
# S3 method for class 'exchangeable_covariance'
x[i]
```

## Arguments

- x:

  An object returned by
  [`recover_exchangeable_covariance()`](https://pascal-kueng.github.io/dyadMLM/reference/recover_exchangeable_covariance.md).

- i:

  The covariances to keep, by position or name.

## Value

An `exchangeable_covariance` object with the selected covariances.

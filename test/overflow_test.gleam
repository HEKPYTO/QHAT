import gleam/int
import gleam/list
import gleeunit
import qhat/calibration
import qhat/quantile
import qhat/weights

pub fn main() {
  gleeunit.main()
}

pub fn huge_n_eff_test() {
  assert weights.n_eff([1.0e308, 1.0e308]) == 2.0
}

pub fn huge_mass_test() {
  assert weights.mass([1.0e308, 1.0e308]) == 2.0 /. 3.0
}

pub fn huge_weighted_quantile_test() {
  let huge = [
    #(0.1, 1.0e308),
    #(0.2, 5.0e307),
    #(0.3, 5.0e307),
    #(0.4, 5.0e307),
  ]
  let small = [#(0.1, 2.0), #(0.2, 1.0), #(0.3, 1.0), #(0.4, 1.0)]
  assert quantile.weighted_quantile(huge, 0.5) == quantile.Finite(0.3)
  assert quantile.weighted_quantile(huge, 0.5)
    == quantile.weighted_quantile(small, 0.5)
  assert quantile.weighted_quantile(huge, 0.25) == quantile.Unbounded
  assert quantile.weighted_quantile(huge, 0.25)
    == quantile.weighted_quantile(small, 0.25)
}

pub fn huge_fit_200_test() {
  let scores = scores_200()
  let huge = list.repeat(1.0e308, 200)
  let assert Ok(cal) = calibration.fit(scores, weights.explicit(huge), 0.1)
  let assert Ok(uniform_cal) =
    calibration.fit(scores, weights.uniform(200), 0.1)
  assert calibration.threshold(cal) == calibration.threshold(uniform_cal)
  assert calibration.threshold(cal) == 181.0 /. 200.0
  assert calibration.n_eff(cal) == 200.0
  assert calibration.mass(cal) == 200.0 /. 201.0
}

pub fn tiny_alpha_default_bound_test() {
  assert calibration.default_n_eff_min(1.0e-300) == 1.0e308
  assert calibration.fit(scores_200(), weights.uniform(200), 1.0e-300)
    == Error(calibration.InsufficientMass)
}

pub fn normal_values_unchanged_test() {
  let n_eff = weights.n_eff([1.0, 2.0, 3.0])
  let diff = n_eff -. { 36.0 /. 14.0 }
  assert diff >. -1.0e-12 && diff <. 1.0e-12
  assert weights.mass([1.0, 2.0, 3.0]) == 6.0 /. 9.0
  assert weights.n_eff([]) == 0.0
  assert weights.n_eff([0.0, 0.0]) == 0.0
  assert weights.mass([]) == 0.0
  assert weights.mass([0.0, 0.0]) == 0.0
  assert weights.n_eff([-1.0, -2.0]) == 0.0
  assert weights.mass([-1.0, -2.0]) == 0.0
  assert quantile.weighted_quantile([], 0.1) == quantile.Unbounded
  assert quantile.weighted_quantile([#(0.5, 0.0)], 0.1) == quantile.Unbounded
}

fn scores_200() -> List(Float) {
  scores_go(1, [])
}

fn scores_go(n: Int, acc: List(Float)) -> List(Float) {
  case n > 200 {
    True -> list.reverse(acc)
    False -> scores_go(n + 1, [int.to_float(n) /. 200.0, ..acc])
  }
}

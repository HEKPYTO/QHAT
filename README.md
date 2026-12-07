# QHAT — conformal calibration gate for LLM decisions (Gleam)

A pure-Gleam library that turns caller-supplied confidence scores into prediction sets / accept-abstain decisions with finite-sample coverage, including under domain shift. Calibration sets expire when the world drifts; the gate refuses to serve rather than lie.

**Status:** Design approved, repo initialized 2026-12-07. Phase 0 kill-gate spike next (cached-logit shift reproduction). No library code yet beyond the `gleam new` skeleton.

Design documents are kept locally and are not tracked in this repository.

Licence: MIT (see `LICENSE`).

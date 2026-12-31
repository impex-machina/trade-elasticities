# Standard errors for estimates on the edge of the admissible region

## Why

Since v0.7.0 a market whose point estimate is not admissible takes the best point on the edge of the
admissible region ([`beyond_infinity_correction.md`](beyond_infinity_correction.md)). In v0.7.0 those
estimates, 30.5% of all, had no standard error. This note derives the one they have had since
v0.7.1. Records and comparisons named here that are not in the repository are in the tag `v0.17.0`.

## What

An edge optimum pins one structural coordinate (ω on the `omega_floor` /
`omega_cap` edges, σ on `sigma_cap`) and minimises the profiled HLIM
objective Q along the other, with the intercept θ₀ free. That is an
*unconstrained* M-estimator of φ = (θ₀, t) for the objective Q(θ(φ)), so the
HNCS sandwich that already serves the interior estimator applies through
the reparameterisation θ = θ(φ):

    Var(φ̂) = (J′H̄J)⁻¹ (J′Σ̄J) (J′H̄J)⁻¹,   J = ∂θ/∂φ  (3 × 2)

with H̄ = X′(P − D − α_c I)X and Σ̄ the same two-piece HNCS meat as the
interior estimator, evaluated at the constrained point and its objective
value α_c = Q_bd. The constrained first-order condition is J′(B − α_c A)b = 0,
and the projected curvature J′H̄J is the edge profile's second derivative at
an edge minimum up to the positive factor b′Ab — exactly the interior
argument, restricted to the tangent. In the full 3-space H̄ has a negative
direction at a constrained point (the unconstrained descent direction);
its projection onto the tangent is positive definite at a genuine edge
minimum, and when it is not the point is a degenerate corner and the SE is
reported NA with status `edge_se_curvature_not_pd`.

**What the curvature term leaves out.**
The exact second derivative of the profile along the edge is
d²Q(θ(φ))/dφ² = J′(∇²Q)J + Σ_k (∂Q/∂θ_k) · ∂²θ_k/∂φ∂φ′. At an interior
optimum ∇Q = 0 and the second term vanishes, which is the interior HNCS
argument. At a constrained edge optimum ∇Q ≠ 0 by definition (only its
tangential component J′∇Q is zero) and θ₁(t), θ₂(t) are nonlinear in the
free coordinate (∂²θ₁/∂σ² = 2ω/((1+ω)(σ−1)³), ∂²θ₂/∂σ² = −2/(σ−1)³ on the ω
edges; ∂²θ₁/∂ω² = −2/((1+ω)³(σ−1)), ∂²θ₂/∂ω² = −2/(1+ω)³ on `sigma_cap`),
so the implementation's J′H̄J omits a term of order |∇Q| · |θ″|. The
coverage below is close to that of interior estimates, so the omission is
second-order in practice; it is stated here so that the derivation is not
read as exact. (The term has a closed form, ∇Q = 2[(B − Q·A)b]_θ / b′Ab.)

The free coordinate is the structural parameter, so no further delta step
is needed: on the ω edges `sigma_se = √Var[2,2]` and `omega_se` is NA (the
pinned coordinate is not estimated); on `sigma_cap` the reverse. `rho_se`
follows from ρ = ω(σ−1)/(1+σω) by the one-dimensional delta rule
(|∂ρ/∂σ| = ω(1+ω)/(1+σω)², |∂ρ/∂ω| = (σ−1)/(1+σω)²).

Implementation: `hncs_parts_groups()` factors H̄ and Σ̄ out of
`hncs_sandwich_se_groups()` verbatim (interior SEs bit-identical, locked by
test); `hncs_edge_se_groups()` projects them; `estimate_cell_liml(edge_se =
"hncs")` — CLI `--stage1-edge-se hncs` — fills the SE fields on boundary
routes and stamps `edge_se_method` / `edge_se_status` on every row. Point
estimates, routing and every non-SE field are untouched (locked by test);
the default `none` reproduces v0.7.0 bit-for-bit.

## Coverage

On the simulated markets of Table A5 (`docs/methodology/liml_validation_tier1a.csv`, made by
`validation/capture_liml_validation.R`; twelve pairs of true values, 200 markets each) the 95%
intervals of σ hold the truth in

| true ω | estimates on the edge | estimates inside |
|---|---|---|
| 0.3 | 94.7% of 226 | 95.5% of 534 |
| 1 | 76.8% of 140 | 89.6% of 559 |
| 3 | 81.0% of 236 | 75.7% of 403 |
| all | 85.2% of 602 | 88.0% of 1,496 |

So the edge's standard errors do about as well as the interior ones. Where the true ω is large both
fall short; the estimates themselves are biased there (`sigma_bias` in the same file).

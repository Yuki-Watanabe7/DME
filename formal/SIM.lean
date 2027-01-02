import Mathlib.Data.Real.Basic
import Mathlib.Tactic.Linarith

/-! One-period SIM equations from src/models/sfc_sim.jl, over the reals. -/

namespace SIM
noncomputable section

structure Model where
  α1 : ℝ
  α2 : ℝ
  W : ℝ
  income : 0 < α1 ∧ α1 < 1
  wealth : 0 < α2 ∧ α2 < α1
  wage : 0 < W

structure Policy where
  G : ℝ
  θ : ℝ
  spending : 0 ≤ G
  rate : 0 < θ ∧ θ < 1

@[ext] structure Period where
  Y : ℝ
  Tax : ℝ
  YD : ℝ
  C : ℝ
  Hnext : ℝ
  N : ℝ

def d (m : Model) (p : Policy) : ℝ := 1 - m.α1 * (1 - p.θ)

def step (m : Model) (p : Policy) (Hprev : ℝ) : Period :=
  let Y := (p.G + m.α2 * Hprev) / d m p
  let Tax := p.θ * Y
  let YD := Y - Tax
  let C := m.α1 * YD + m.α2 * Hprev
  ⟨Y, Tax, YD, C, Hprev + (YD - C), Y / m.W⟩

theorem denominator_pos (m : Model) (p : Policy) : 0 < d m p := by
  exact sub_pos.mpr ((mul_lt_of_lt_one_right m.income.1 (sub_lt_self 1 p.rate.1)).trans m.income.2)

theorem goods_market (m : Model) (p : Policy) (Hprev : ℝ) :
    (step m p Hprev).Y = (step m p Hprev).C + p.G := by
  let Y := (step m p Hprev).Y
  have h : Y * d m p = p.G + m.α2 * Hprev :=
    div_mul_cancel₀ _ (denominator_pos m p).ne'
  unfold d at h
  change Y = m.α1 * (Y - p.θ * Y) + m.α2 * Hprev + p.G
  linarith only [h]

theorem stock_flow (m : Model) (p : Policy) (Hprev : ℝ) :
    (step m p Hprev).Hnext - Hprev = p.G - (step m p Hprev).Tax := by
  let s := step m p Hprev
  change Hprev + (s.Y - s.Tax - s.C) - Hprev = p.G - s.Tax
  linarith only [goods_market m p Hprev]

/-- Stock after t periods. The policy at index t applies to the next transition. -/
def stock {n : ℕ} (m : Model) (path : Fin n → Policy) (H0 : ℝ) : (t : ℕ) → t ≤ n → ℝ
  | 0, _ => H0
  | t + 1, h => (step m (path ⟨t, h⟩) (stock m path H0 t (Nat.le_of_succ_le h))).Hnext

theorem stock_flow_all {n : ℕ} (m : Model) (path : Fin n → Policy) (H0 : ℝ) (t : Fin n) :
    let Hprev := stock m path H0 t.val (Nat.le_of_lt t.isLt)
    stock m path H0 (t.val + 1) t.isLt - Hprev =
      (path t).G - (step m (path t) Hprev).Tax := by
  exact stock_flow m (path t) (stock m path H0 t.val (Nat.le_of_lt t.isLt))

-- Exact reference for the two periods in test/test_sfc_sim.jl.
def sampleModel : Model := ⟨3/5, 2/5, 2, by norm_num, by norm_num, by norm_num⟩
def samplePolicy : Policy := ⟨20, 1/5, by norm_num, by norm_num⟩

theorem first_period :
    step sampleModel samplePolicy 0 = ⟨500/13, 100/13, 400/13, 240/13, 160/13, 250/13⟩ := by
  ext <;> norm_num [step, d, sampleModel, samplePolicy]

theorem second_period :
    step sampleModel samplePolicy (step sampleModel samplePolicy 0).Hnext =
      ⟨8100/169, 1620/169, 6480/169, 4720/169, 3840/169, 4050/169⟩ := by
  rw [first_period]
  ext <;> norm_num [step, d, sampleModel, samplePolicy]

#print axioms denominator_pos
#print axioms goods_market
#print axioms stock_flow
#print axioms stock_flow_all
#print axioms first_period
#print axioms second_period

end
end SIM

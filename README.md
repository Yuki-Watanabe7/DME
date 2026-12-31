# DME — Dynamic Macroeconomic Models in Julia

動学的マクロ経済モデルを Julia で実装したパッケージです。

[図で見るDMEの概要](https://yuki-watanabe7.github.io/DME/overview.html)（約5分）では、設備投資の例を通して、DMEの目的、分析の流れ、システム構成を紹介します。

モデルの数値解法にとどまらず、以下を一つの共通 API で扱えます。

- **モデル計算**: 定常状態・移行経路・シミュレーション・インパルス応答（IRF）
- **可視化**: `plot_result` / `plot_irf` / `plot_comparison`
- **実データ接続**: FRED・e-Stat からの系列取得と前処理・モデル出力との定量比較
- **LLM による結果説明**: 分析コンテキスト（`AnalysisContext`）を構築し、自然言語の説明文を生成

## モデル一覧

| モデル | 分類 | 概要 |
|---|---|---|
| [Ramsey](docs/models/ramsey.md) | 長期成長 | 無限期間最適成長モデル。価値反復法と完全予見経路の計算をサポート |
| [Solow](docs/models/solow.md) | 長期成長 | 外生的貯蓄率による長期成長モデル。解析的定常状態と収束経路の計算をサポート |
| [RBC](docs/models/rbc.md) | 景気変動 | リアル・ビジネス・サイクルモデル。線形化（Blanchard-Kahn 法）によるインパルス応答計算をサポート |
| [IS-LM](docs/models/islm.md) | 短期政策 | 財市場・貨幣市場の同時均衡。財政・金融政策ショックの比較静学 |
| [AD-AS](docs/models/adas.md) | 短期政策 | 総需要・総供給モデル。物価と産出に対する需要・供給ショックの分析 |
| [New Keynesian](docs/models/new_keynesian.md) | 短期政策 | 3方程式 NK モデル。需要・コストプッシュ・金融政策ショックの IRF |
| [Mundell-Fleming](docs/models/mundell_fleming.md) | 開放経済 | 小国開放経済（変動相場制・完全資本移動）の政策効果分析 |
| [VAR](docs/models/var.md) | データ駆動 | 簡易ベクトル自己回帰（1 次）。多変量時系列のシミュレーションと IRF |
| [Keen](docs/models/keen.md) | 金融不安定性 | Minsky系金融不安定性モデル（連続時間 ODE）。良い均衡への収束と債務崩壊の双安定性を再現 |
| [SIM (SFC)](docs/models/sim_sfc.md) | Stock-Flow Consistent | 最小 SIM 型 SFC モデル。家計・政府の貨幣蓄積と全期の会計恒等式検証・財政ショックを再現 |

どのモデルを使うべきか迷った場合は[モデル選択ガイド](docs/model_selection_guide.md)を参照してください。

## セットアップ

Julia 1.x が必要です。

```julia
using Pkg
Pkg.activate(".")
Pkg.instantiate()
```

### 外部 API 設定（実データ・LLM 機能）

FRED・e-Stat・OpenAI など外部 API を使う場合は、環境変数ファイルを作成してください。

```bash
cp .env.example .env
# .env を開き、使用する API キーを設定する
```

**API キーなしでも動きます**。デフォルトは `fixture` モードのため、テスト・デモは API キー不要で実行できます。詳細は [設定・環境変数管理ガイド](docs/development/configuration.md) を参照してください。

## 使い方

### Orchestrator 向け CLI

非対話の Job として実行する場合は、例示スクリプトではなく stable CLI を使います。

```bash
dme simulate solow --periods 120 --out /var/lib/dme/artifacts
dme quality-export --out /var/lib/dme/artifacts
dme japan-fiscal run --fre-artifact <FRE acceptance artifact> --scenario-set <scenario set> \
    --out /var/lib/dme/artifacts
```

`dme japan-fiscal` は fiscal-regime-engine の acceptance artifact を observed context とし、scenario set の全 cell を
実行して Japan fiscal の handoff bundle を書きます。入力・終了コード・scenario set の検証は
[ADR 0030](docs/adr/0030-japan-fiscal-batch-command.md) と [CLI と artifact output contract](docs/cli.md) を参照してください。

`--out`（または `DME_ARTIFACT_OUTDIR`）で runtime ごとの出力先を注入できます。各コマンドは artifact の後に
`run-manifest.json`（run id・source commit・status・artifact の SHA-256 など）を書き、`--artifact-sink s3://…`
（または `DME_ARTIFACT_SINK`）を指定すると run bundle を上書き不能な形で S3 の `runs/<run-id>/` へ publish します。
command・exit code・生成 artifact・run manifest の詳細は [CLI と artifact output contract](docs/cli.md) を参照して
ください。ECS RunTask で実行するための image build・書き込み可能パス・non-root / read-only runtime・ECR publish・
artifact retention の要件は [batch container guide](docs/deployment/batch_container.md) と
[ADR 0026](docs/adr/0026-batch-artifact-retention-and-image-publication.md) に記載しています。

### Ramsey モデル

```julia
using DME

m = RamseyModel(0.3, 0.99, 0.25)  # α, β, δ

# 定常状態（NamedTuple で返す）
ep = steady_state(m)
ep.K  # 定常資本
ep.C  # 定常消費

# 完全予見経路（K0 から定常状態への移行）
path = transition_path(m, ep.K / 2)
path.K  # 資本系列
path.C  # 消費系列

# 価値反復法でポリシー関数を求め、シミュレーション
result = simulate(m, ep.K / 2)
result.K  # 資本系列
result.C  # 消費系列

# SimulationResult 型に変換（汎用的な後処理に便利）
sr = to_simulation_result(m, result, "simulate")
sr["K"]  # 変数系列の取得
nperiods(sr)  # 期間数
```

### RBC モデル

```julia
using DME

m = RBCModel(0.3, 0.99, 1.0, 0.025, 1.0, 0.9)  # α, β, γ, δ, μ, ρ

# 定常状態（NamedTuple で返す）
ep = steady_state(m)
ep.K   # 定常資本
ep.C   # 定常消費
ep.L   # 定常労働
ep.Y   # 定常産出

# 完全予見経路
path = transition_path(m, 1.0, ep.K)  # A0, K0

# インパルス応答（技術ショック ε₀ = 0.01）
irf = impulse_response(m, 0.01)
irf.ĉ  # 消費の対数偏差
irf.k̂  # 資本の対数偏差
```

### Solow モデル

```julia
using DME

m = SolowModel(0.3, 0.2, 0.1, 0.01, 0.02)  # α, s, δ, n, g

# 定常状態（解析解: 効率労働単位あたり）
ep = steady_state(m)
ep.k  # 定常資本
ep.y  # 定常産出
ep.c  # 定常消費

# 収束経路（k0 から定常状態へ T=100 期の前向き反復）
path = transition_path(m, ep.k / 2; T=100)
path.k    # 資本系列
path.y    # 産出系列
path.c    # 消費系列
path.inv  # 投資系列

# SimulationResult に変換してプロット
sr = to_simulation_result(m, path, "convergence")
p = plot_result(sr; vars=["k", "y", "c"], title="Solow 収束経路")
```

### プロット

`SimulationResult` を直接プロットできます。

```julia
using DME

m = RamseyModel(0.3, 0.99, 0.25)
ep = steady_state(m)
sr = to_simulation_result(m, simulate(m, ep.K / 2), "simulate")

# すべての変数をプロット
p = plot_result(sr)

# 特定の変数を指定してプロット
p = plot_result(sr; vars = ["K", "C"], title = "Ramsey 移行経路")

# Symbol でも指定可能
p = plot_result(sr; vars = :K, xlabel = "Period", ylabel = "Capital")
```

存在しない変数を指定すると、利用可能な変数名を含むエラーが返ります。

```julia
plot_result(sr; vars = "Z")
# ArgumentError: 次の変数が見つかりません: Z. 利用可能な変数: C, K
```

### モデルメタ情報

すべてのモデルは共通のメタ情報 API を持ちます。

```julia
using DME

m = RamseyModel(0.3, 0.99, 0.25)

model_name(m)          # "Ramsey Model"
state_variables(m)     # [:K]
control_variables(m)   # [:C]
parameters(m)          # (α = 0.3, β = 0.99, δ = 0.25)
```

### 実データ接続（FRED / e-Stat）

FRED・e-Stat の系列を取得し、前処理を経てモデル出力と比較できます。デフォルトは fixture モード（API キー不要）です。

```julia
using DME

# FRED から実質 GDP を取得（デフォルト: fixture モード）
gdp = fetch_fred_series("GDPC1")

# e-Stat から日本の統計系列を取得
cpi = fetch_estat_series("0003427113")

# 前処理: 対数化・前年比・標準化など
gdp_log = apply_log(gdp)
gdp_yoy = pct_change(gdp; periods = 4)

# モデル出力と実データの定量比較（SimulationResult 同士を変数マッピングで比較）
m = RBCModel(0.3, 0.99, 1.0, 0.025, 1.0, 0.9)
model_sr = to_simulation_result(m, impulse_response(m, 0.01), "tech_shock")
data_sr = to_simulation_result(standardize(gdp_yoy), "actual_data")
cr = compare_with_data(model_sr, data_sr; mapping = Dict("ŷ" => "FRED_GDPC1"))
cr.variables["ŷ"].rmse         # RMSE
cr.variables["ŷ"].correlation  # 相関係数
```

詳細は [FRED 接続ガイド](docs/data/fred.md)・[e-Stat 接続ガイド](docs/data/estat.md)・[前処理ユーティリティ](docs/data/preprocess.md) を参照してください。

### LLM による結果説明

シミュレーション結果を `AnalysisContext` に集約し、自然言語の説明を生成できます。`OPENAI_API_KEY` 未設定時は Mock プロバイダが使われるため、API キーなしで試せます。

```julia
using DME

m = RBCModel(0.3, 0.99, 1.0, 0.025, 1.0, 0.9)
sr = to_simulation_result(m, impulse_response(m, 0.01), "tech_shock")

ctx = AnalysisContext(m, sr; shock_description = "1% positive technology shock")
explanation = explain_result(ctx)   # 構造化された説明（caveats・免責付き）

# 実 LLM を呼ぶ場合
provider = create_provider()        # OPENAI_API_KEY があれば OpenAIProvider
response = complete_from_prompt(provider, build_explain_prompt(ctx))
```

出力の安全性ルールは [LLM 出力の安全性・免責・禁止表現ルール](docs/llm_safety.md) を参照してください。

## サンプルスクリプト

`examples/` ディレクトリに、機能ごとのデモスクリプトがあります。いずれも API キー不要で完走します。

| スクリプト | 内容 |
|---|---|
| [examples/growth_models.jl](examples/growth_models.jl) | **長期成長・景気変動デモ**。Ramsey / RBC / Solow の定常状態・移行経路・IRF・プロット API の使い方を示す。 |
| [examples/policy_analysis.jl](examples/policy_analysis.jl) | **短期政策分析デモ**。IS-LM / AD-AS / New Keynesian による財政・金融・需要・供給ショックの比較と各モデルの使い分けを示す。 |
| [examples/model_overview_demo.jl](examples/model_overview_demo.jl) | **モデル横断デモ**。Ramsey / Solow / RBC / Mundell-Fleming / New Keynesian を共通 API で横断し、可視化・横断比較までの一連のワークフローを示す。 |
| [examples/real_data_demo.jl](examples/real_data_demo.jl) | **実データ接続デモ**。FRED からのデータ取得（fixture / live モード）・前処理・SimulationResult 変換・モデル比較・可視化・AnalysisContext 接続を示す。 |
| [examples/ai_economist_demo.jl](examples/ai_economist_demo.jl) | **AIエコノミスト統合デモ**。モデル選択 → シミュレーション → 実データ取得 → 前処理 → モデル比較 → AnalysisContext → docs コンテキスト → LLM 説明生成の一連のフロー。 |
| [examples/minsky_diagnostics_demo.jl](examples/minsky_diagnostics_demo.jl) | **Minsky 統合デモ**。Keen モデルの良い均衡回帰経路・高債務崩壊経路の両方について、資金調達区分診断（Hedge/Speculative/Ponzi）・金融不安定性連続診断指標とサマリー・regime timeline / diagnostics plot・シナリオ比較を一通り実行する。 |
| [examples/keen_empirical_demo.jl](examples/keen_empirical_demo.jl) | **Keen 実証統合デモ**。米国 Keen 実証 MVP について、実データ取得 → 観測系列変換 → 限定キャリブレーション → in-sample/out-of-sample 検証 → observed proxy / model の金融不安定性 regime 比較 → 感応度分析 → 可視化 → 機械可読レポート出力までを完走する。fixture モードは API キー不要・決定的。 |
| [examples/keen_empirical_ai_economist.jl](examples/keen_empirical_ai_economist.jl) | **Keen 実証 AIエコノミスト統合デモ**。データ取得 → 実証分析（推定・検証・regime・感応度）→ 拡張 AnalysisContext → 根拠付き LLM 説明 → クロスモデル比較 → 数値・図表・説明・provenance の run 単位保存までを再現可能に完走する。offline（fixture + deterministic）は API キー不要・決定的。詳細: [docs/examples/keen_empirical_ai_economist.md](docs/examples/keen_empirical_ai_economist.md)。 |
| [examples/sfc_ai_economist_demo.jl](examples/sfc_ai_economist_demo.jl) | **SFC対応 AIエコノミスト統合デモ**。baseline / 財政ショックシナリオ → SFC会計表・全期の会計恒等式検証 → モデル能力metadata → 比較API v2（合成データ）→ Keen–SFC概念対応・比較レポート → 根拠付きLLM説明 → 数値・図表・説明・provenanceのrun単位保存までを再現可能に完走する。乱数を使わず完全に決定的・API キー不要。詳細: [docs/examples/sfc_ai_economist.md](docs/examples/sfc_ai_economist.md)。 |
| [examples/capex_credit_cycle_demo.jl](examples/capex_credit_cycle_demo.jl) | **部門別CAPEX・信用循環モデル統合デモ**。Sc0（baseline）〜Sc4（需要期待下方修正+CAPEX削減+信用ショック+金融緩和）の5シナリオ実行 → 会計恒等式検証（12項目）→ 診断（ラベル・資金繰り・ループ利得・非線形性近傍・反実仮想寄与）→ 閾値感応度 → 判定問題Q2–Q4の回答 → 比較API v2（mechanismモード）→ 可視化 → provenanceのrun単位保存までを再現可能に完走する。乱数を使わず完全に決定的・API キー不要・ネットワークアクセスなし。詳細: [docs/examples/capex_credit_cycle_demo.md](docs/examples/capex_credit_cycle_demo.md)。 |
| [examples/event_driven_capex_scenario_demo.jl](examples/event_driven_capex_scenario_demo.jl) | **日付付き複数イベントScenario統合デモ**。8ケース（baseline / 需要見通し下方修正 / CAPEX削減+受注キャンセル / +credit spread+lending standard / +policy rate緩和 / 同一四半期の複数イベントの決定論的合成 / unmapped fixture / invalid fixture）を `run_scenario` で実行 → `Sc0`–`Sc4` との数値互換性確認 → 9イベント型カバレッジ確認 → 決定性・replay確認 → 成果物（scenario/event_log/manifest/result_summary/comparison/report）のケース単位保存までを再現可能に完走する。乱数を使わず完全に決定的・API キー不要・ネットワークアクセスなし。詳細: [docs/examples/event_driven_capex_scenario_demo.md](docs/examples/event_driven_capex_scenario_demo.md)。 |
| [examples/financial_instability_holdout_demo.jl](examples/financial_instability_holdout_demo.jl) | **2026-09 Financial-Instability Live Holdoutデモ**。Part A（`:LongRateFundingShock`）・Part B（EDP financial-stress 8系列consumer）・Part D（構造化診断）を接続し、`FinancialInstabilityAssessment`（trigger/weak_credit/funding/broad_conditions/model_amplification/minsky_diagnosticの6次元 + rule-based `overall_status`）を構築、JSON artifact + reportを保存する。長期金利repricing単独では`overall_status`が`:confirmed`にならないルールを型で強制する。入力データ・API キーとも不要（fixtureモード既定）・ネットワークアクセスなし・決定的。詳細: [docs/examples/financial_instability_holdout_demo.md](docs/examples/financial_instability_holdout_demo.md)。 |
| [examples/capex_credit_cycle_empirical_demo.jl](examples/capex_credit_cycle_empirical_demo.jl) | **部門別CAPEX・信用循環モデル 実証統合デモ**。合成（synthetic）データで series catalog → raw observation → measurement/dataset → 定常水準較正・識別診断・限定推定（`literature_default`/`calibrated`/`estimated`）→ historical episode 選定 → 履歴再生 → dimension別validation → robustness/sensitivityの7段を完走し、identity chain付きcanonical artifact・人間可読レポートを保存する。2回実行の決定性・保存済みartifactからの再構築・会計検証12項目のacc_passを確認する。乱数を使わず完全に決定的・API キー不要・ネットワークアクセスなし。詳細: [docs/examples/capex_credit_cycle_empirical_demo.md](docs/examples/capex_credit_cycle_empirical_demo.md)。 |
| [examples/real_rate_model_artifact_export.jl](examples/real_rate_model_artifact_export.jl) | **Real-rate model artifact 生成デモ**。New Keynesian モデル（fixture calibration）→ 期待インフレ率・model-implied実質政策金利のartifact構築 → RFC 8785正準JSONでatomic保存 → 読み込み・hash再検証までを完走する。乱数を使わず完全に決定的・API キー不要。詳細: [docs/examples/real_rate_model_artifact.md](docs/examples/real_rate_model_artifact.md)。 |
| [examples/japan_fiscal_scenario_lab_demo.jl](examples/japan_fiscal_scenario_lab_demo.jl) | **Japan Fiscal Scenario Lab 実行例**。架空の FRE snapshot（observed context）と explicit Scenario Assumption を別々に置き、5 scenario family を各 family の primary モデルで baseline と比較実行 → not_representable セル・必須 assumption 未指定が実行されないことを確認 → Market Analyzer 向け versioned handoff bundle を書き出し fail closed に読み戻して replay する。乱数を使わず完全に決定的・API キー不要・ネットワークアクセスなし。詳細: [docs/architecture/japan_fiscal_scenario_handoff.md](docs/architecture/japan_fiscal_scenario_handoff.md)。 |

```bash
julia --project=. examples/growth_models.jl
julia --project=. examples/policy_analysis.jl
julia --project=. examples/model_overview_demo.jl
julia --project=. examples/real_data_demo.jl
julia --project=. examples/ai_economist_demo.jl
julia --project=. examples/minsky_diagnostics_demo.jl
julia --project=. examples/keen_empirical_demo.jl
julia --project=. examples/keen_empirical_ai_economist.jl
julia --project=. examples/sfc_ai_economist_demo.jl
julia --project=. examples/capex_credit_cycle_demo.jl
julia --project=. examples/japan_fiscal_scenario_lab_demo.jl
```

実データ・実 LLM で実行する場合は環境変数を設定します。

```bash
export FRED_API_KEY=your_api_key_here
export DME_DATA_MODE=live
export OPENAI_API_KEY=sk-...
julia --project=. examples/ai_economist_demo.jl
```

Keen 実証デモは取得モードと図・レポートの出力先を環境変数で切り替えます（fixture が既定・正、`source unavailable` 時に fixture へ暗黙 fallback せず失敗理由を表示）。

```bash
# fixture（既定・API キー不要・決定的）
julia --project=. examples/keen_empirical_demo.jl

# live（FRED API、要 API キー） / rest_api（要 DATA_PROVIDER_BASE_URL）。図・JSON の出力先を指定
DME_DATA_MODE=live FRED_API_KEY=... KEEN_DEMO_OUTDIR=./out \
  julia --project=. examples/keen_empirical_demo.jl
```

Keen 実証 AIエコノミスト統合デモは、上記の実証分析に加えて根拠付き LLM 説明・クロスモデル比較・provenance 保存まで行います。offline（fixture + MockLLMProvider）が既定・正で決定的、`OPENAI_API_KEY` 設定時のみ実 LLM を呼びます。

```bash
# offline（既定・API キー不要・決定的）。成果物は artifacts/keen_empirical_ai_economist/ へ
julia --project=. examples/keen_empirical_ai_economist.jl

# 実データ + 実 LLM。出力先を指定
DME_DATA_MODE=live FRED_API_KEY=... OPENAI_API_KEY=sk-... KEEN_AI_DEMO_OUTDIR=./out \
  julia --project=. examples/keen_empirical_ai_economist.jl
```

> 実証結果の限界: 観測系列は理論変数（ω・λ・d）の近似 proxy、calibrated parameter は採用期間・proxy・weight・bounds 依存、observed regime も集計 proxy 診断、out-of-sample fit は危機予測能力を意味しない。本デモは投資助言・政策判断の自動化を目的としない。

SFC対応 AIエコノミスト統合デモは、外部データ取得や乱数を一切使わず完全に決定的です（LLM provider のみ環境変数で切り替え可能）。

```bash
# 既定（API キー不要・決定的）。成果物は artifacts/sfc_ai_economist/ へ
julia --project=. examples/sfc_ai_economist_demo.jl

# 実 LLM。出力先を指定
OPENAI_API_KEY=sk-... SFC_AI_DEMO_OUTDIR=./out \
  julia --project=. examples/sfc_ai_economist_demo.jl
```

> SFC の限界: SIM は金融不安定性・企業債務・分配動学・危機regime を持たない大域安定な需要決定モデル。比較 API v2 の「実データ」は本デモ用の合成 proxy であり観測データではない。Keen–SFC の比較不能概念に数値 metric を生成しない。本デモは投資助言・危機確率・政策最適性の自動化を目的としない。

部門別CAPEX・信用循環モデル統合デモは、外部データ取得・LLM呼び出し・乱数を一切使わず完全に決定的です（切り替え可能な設定は出力先のみ）。

```bash
# 唯一の経路（API キー不要・ネットワークアクセスなし・決定的）。成果物は artifacts/capex_credit_cycle_demo/ へ
julia --project=. examples/capex_credit_cycle_demo.jl

# 出力先を指定
CAPEX_CC_DEMO_OUTDIR=./out julia --project=. examples/capex_credit_cycle_demo.jl
julia --project=. examples/japan_fiscal_scenario_lab_demo.jl
```

> 部門別CAPEX・信用循環モデルの限界: パラメータは例示値であり実データ較正を経ていない。会計は残差部門 `SX` を置いて閉じており経済全体で閉じていない（`accounting_closure = :partial`）。`A`・`share_C` は反実仮想寄与であり因果推定ではない。`funding_pressure_s` はデフォルトを内生化しない診断ラベルであり信用イベントの予測ではない。本デモは投資判断・政策立案の根拠として使用することを意図しない。

日付付き複数イベントScenario統合デモは、外部データ取得・LLM呼び出し・乱数を一切使わず完全に決定的です（切り替え可能な設定は出力先のみ）。`CapexShockSpec`/`capex_scenario`（理論シナリオ仕様）と `ScenarioAssumption`/`run_scenario`（暦日付きイベント由来の仮定）は並置維持される別経路であり、本デモは後者を実演します。

```bash
# 唯一の経路（API キー不要・ネットワークアクセスなし・決定的）。成果物は artifacts/event_driven_capex_scenario_demo/ へ
julia --project=. examples/event_driven_capex_scenario_demo.jl

# 出力先を指定
EDCS_DEMO_OUTDIR=./out julia --project=. examples/event_driven_capex_scenario_demo.jl
```

> 日付付き複数イベントScenarioの限界: `unmapped_target`/`unsupported_model` は「影響が無い」ことを意味せず、モデルが構造上その事象を表現しないことを示す。`propagation_order` はモデル内の系列順序であり統計的因果効果ではない。`:as_of` を実装していないため「その時点で判断できた」とは述べない。本デモは投資判断・政策立案の根拠として使用することを意図しない。

部門別CAPEX・信用循環モデル 実証統合デモは、外部データ取得・乱数を一切使わず完全に決定的です。入力データはすべて合成（synthetic）です。

```bash
# 唯一の経路（API キー不要・ネットワークアクセスなし・決定的）。成果物は artifacts/capex_credit_cycle_empirical_demo/ へ
julia --project=. examples/capex_credit_cycle_empirical_demo.jl

# 出力先を指定
CCC_EMPIRICAL_DEMO_OUTDIR=./out julia --project=. examples/capex_credit_cycle_empirical_demo.jl
```

> 部門別CAPEX・信用循環モデル実証統合デモの限界: 入力データはすべて合成であり実際の米国経済データではない。fit は因果妥当性・景気後退確率・投資助言ではない。企業開示は較正入力に用いていない。`:as_of` を実装していない。本デモは投資判断・政策立案の根拠として使用することを意図しない。

## テスト

```bash
julia --project=. -e "using Pkg; Pkg.test()"
```

`software-quality-dashboard` 連携用の Julia品質Export（`julia-quality-export/v1`、API キー・
ネットワーク不要・決定的）は `scripts/quality_export.jl` で生成できます。詳細は
[Julia品質Export Contract](docs/contract/julia-quality-export-v1.md) を参照してください。

```bash
julia --project=. scripts/quality_export.jl   # 既定出力先: artifacts/quality/quality-export.json
```

`src/**/*.jl` の docstring から API リファレンスをビルドして検査することもできます
（Documenter.jl は docstring のビルド検査に使います。生成した API リファレンスは GitHub Pages への公開対象外です。
[ADR 0017](docs/adr/0017-documenter-adoption-and-docs-quality-export.md)）。

```bash
julia --project=docs -e "using Pkg; Pkg.instantiate()"   # 初回のみ
julia --project=docs docs/make.jl                        # 生成物: docs/build/（git 管理外）
```

## ドキュメント

### ガイド

| ドキュメント | 内容 |
|---|---|
| [モデル選択ガイド](docs/model_selection_guide.md) | 問い・現象からモデルを選ぶためのリファレンス。比較表・決定木・各モデルの限界 |
| [モデル能力・概念定義 metadata](docs/model_capabilities.md) | 各モデルの部門・金融機構・対応API・実証能力の機械可読プロファイルと変数の概念定義・横断比較表・追加手順 |
| [Keen–SFC 概念対応・比較レポート](docs/analysis/keen_sfc_comparison.md) | Keen と最小 SIM 型 SFC モデルの概念対応表・比較不能の理由・会計/動学機構の差・数値比較の可否・次期 Minsky-SFC のギャップ |
| [出力結果の読み方](docs/simulation_outputs.md) | 定常状態・移行経路・IRF・水準/対数偏差の概念と出力例 |
| [API リファレンス](docs/api.md) | Public/Internal API の一覧・シグネチャ・移行ガイド |
| [Keen 実証 AIエコノミスト統合デモ](docs/examples/keen_empirical_ai_economist.md) | データ取得 → 実証分析 → 根拠付き LLM 説明 → クロスモデル比較 → provenance 保存の再現可能な統合デモの実行手順・成果物・設定例 |
| [SFC対応 AIエコノミスト統合デモ](docs/examples/sfc_ai_economist.md) | baseline/財政ショック → SFC会計検証 → 比較API v2 → Keen–SFC比較レポート → 根拠付きLLM説明 → provenance保存の再現可能な統合デモの実行手順・成果物・設定例 |
| [部門別CAPEX・信用循環モデル統合デモ](docs/examples/capex_credit_cycle_demo.md) | Sc0–Sc4シナリオ実行 → 会計検証 → 診断・閾値感応度 → 判定問題Q2–Q4の回答 → 比較API v2（mechanismモード）→ 可視化 → provenance保存の再現可能な統合デモの実行手順・成果物・設定例 |
| [日付付き複数イベントScenario統合デモ](docs/examples/event_driven_capex_scenario_demo.md) | 8ケース（baseline/需要見通し/CAPEX+受注/信用+貸出/政策金利/同時イベント合成/negative fixture）の`run_scenario`実行 → Sc0–Sc4数値互換性確認 → 9イベント型カバレッジ → 決定性・replay確認 → 成果物保存の再現可能な統合デモの実行手順・成果物・Phase 1 API（`CapexShockSpec`）との使い分け |
| [2026-09 Financial-Instability Live Holdoutデモ](docs/examples/financial_instability_holdout_demo.md) | Part A/B/Dを接続した`FinancialInstabilityAssessment`構築・保存デモの実行手順・overall_statusのルール・成果物（Issue #260 Part D） |
| [部門別CAPEX・信用循環モデル 実証統合デモ](docs/examples/capex_credit_cycle_empirical_demo.md) | 合成データでcatalog→raw observation→measurement/dataset→較正/識別/推定（3種のparameter set）→episode選定→履歴再生→validation→robustnessの7段を完走しidentity chain付きartifact・人間可読レポートを保存する再現可能な統合デモの実行手順・成果物・結果の限界 |
| [Real-rate model artifact 生成デモ](docs/examples/real_rate_model_artifact.md) | New Keynesian モデル → 期待インフレ率・model-implied実質政策金利のartifact構築 → 検証 → atomic保存までの再現可能な実行手順・成果物・economic-data-providerへの受け渡し手順 |

### モデル解説

| ドキュメント | 内容 |
|---|---|
| [Ramsey モデル](docs/models/ramsey.md) | 無限期間最適成長モデルの目的・変数・パラメータ・出力・限界 |
| [Solow モデル](docs/models/solow.md) | 外生的貯蓄率による長期成長モデルの解説 |
| [RBC モデル](docs/models/rbc.md) | リアル・ビジネス・サイクルモデルの目的・変数・IRF・限界 |
| [IS-LM モデル](docs/models/islm.md) | 財市場・貨幣市場の同時均衡モデルの解説 |
| [AD-AS モデル](docs/models/adas.md) | 総需要・総供給モデルの解説 |
| [New Keynesian モデル](docs/models/new_keynesian.md) | 3方程式 NK モデルの解説 |
| [Mundell-Fleming モデル](docs/models/mundell_fleming.md) | 小国開放経済モデルの解説 |
| [VAR モデル](docs/models/var.md) | 簡易ベクトル自己回帰モデルの解説 |
| [Keen モデル](docs/models/keen.md) | Minsky系金融不安定性モデルの目的・変数・パラメータ・出力・限界 |
| [最小 SIM 型 SFC モデル](docs/models/sim_sfc.md) | `SIMModel` の目的・方程式・会計表・変数の単位/時点・財政ショック定義・限界・`sfc_result` adapter |
| [小国開放経済モデル設計方針](docs/models/open_economy_design.md) | 候補モデル比較と Mundell-Fleming 選定の経緯 |
| [Minsky系金融不安定性モデル設計方針](docs/models/minsky_design.md) | Keen / Ryoo / Godley-Lavoie (SFC) の候補比較と Keen モデル選定の経緯 |
| [Minsky系（Keen）モデル DME統合設計](docs/models/minsky_integration_design.md) | Keen モデルのインターフェース適合・ソルバー接続・出力スキーマ・LLM メタデータ設計 |
| [Minsky 資金調達区分診断](docs/models/minsky_regime_diagnostics.md) | Hedge / Speculative / Ponzi の操作的定義・仮定・型/関数契約・限界の設計 |
| [Minsky 連続診断指標・サマリー](docs/models/minsky_diagnostics_summary.md) | カバレッジ比率・マージン・regime滞在比率・peak/minimum・発散時点の指標定義とサマリー契約 |
| [Keen モデル 実証化戦略](docs/models/keen_empirical_strategy.md) | 実データ接続の観測方程式・単位変換・共通頻度・年単位ODE↔四半期の時間軸契約・固定/推定パラメータ分離・識別戦略・検証方針 |
| [SFC 統合設計（最小 SIM 型モデル）](docs/models/sfc_integration_design.md) | SIM 型モデルの方程式・部門・金融資産・貸借対照表/取引フロー行列・会計恒等式の検証契約・型/API スケッチ |
| [部門別CAPEX・信用循環モデル](docs/models/capex_credit_cycle.md) | `CapexCreditCycleModel` の目的・部門/変数・パラメータ・期内処理順序・定常状態・シナリオSc0–Sc4・診断層・出力の読み方・限界 |
| [部門別CAPEX・信用循環モデル 分析契約](docs/models/capex_credit_cycle_analysis_contract.md) | AI・半導体CAPEX調整の基準ユースケース・判定問題・比較シナリオ・`broad_downturn` の操作的定義・初期MVP対象外 |
| [部門別CAPEX・信用循環モデル 因果グラフ](docs/models/capex_credit_cycle_causal_graph.md) | ノード/エッジ仕様（符号・時間差・関数形・観測可能性・実装優先度）・増幅ループ R1–R4・減衰/遮断経路 B1–B7・株式評価の媒介経路・分岐条件候補 |
| [部門別CAPEX・信用循環モデル 部門境界と変数定義](docs/models/capex_credit_cycle_sectors_variables.md) | 部門区分（5部門）の候補比較と採用理由・部門責務・実物/金融フロー図・二重計上を避ける集計規約・役割分類の判定規則・変数辞書・DME共通API適合方針 |
| [部門別CAPEX・信用循環モデル ストック・フロー会計表](docs/models/capex_credit_cycle_stock_flow.md) | 残差部門を含む貸借対照表/取引フロー行列・残高更新式・CAPEX資金調達恒等式（キャンセル/延期を含む）・株価の作用経路・デフォルトの初期扱い・会計恒等式の検証契約 |
| [部門別CAPEX・信用循環モデル 責務境界とモデル間比較契約](docs/models/capex_credit_cycle_model_boundaries.md) | Keen/SIM/New Keynesian/VAR との横断比較表・含める責務と含めない責務の採否・概念対応と数値比較可否の2層分離・同名変数の非同一視・イベント翻訳可否表・SFC との重複整理 |
| [部門別CAPEX・信用循環モデル 動学方程式と数値計算契約](docs/models/capex_credit_cycle_equations.md) | 離散時間ハイブリッド方式と陽解法の選定・全循環の遅れ指定・期内処理順序に沿った全方程式・パラメータ辞書と固定/較正/推定区分・baseline と定常条件・数値ガードの3層分離と打ち切り契約・ループ利得と寄与分解の評価方式 |
| [部門別CAPEX・信用循環モデル 観測方程式・識別戦略・検証方針](docs/models/capex_credit_cycle_empirical_strategy.md) | 観測可能性の分類・観測方程式（単位/部門範囲/頻度集計/vintage/methodology metadata）・逆較正入力の観測対応・データソース境界と企業開示の扱い・パラメータの固定/較正/限定推定/シナリオ/感応度区分と推定ブロック・識別リスクと弱識別時の対応規則・履歴再生候補の必要条件・数値fitと構造的検証の分離・因果と予測上の限界 |
| [モデル解説テンプレート](docs/models/template.md) | 新規モデルの解説ドキュメント作成用テンプレート |

### 実データ接続

| ドキュメント | 内容 |
|---|---|
| [FRED API 接続ガイド](docs/data/fred.md) | FRED クライアントの使い方・API キー設定・fixture モード |
| [e-Stat API 接続ガイド](docs/data/estat.md) | e-Stat クライアントの使い方・appId 設定・日本統計系列 |
| [DataSeries / MacroDataset 利用ガイド](docs/data/data_series_guide.md) | 実データ標準型の構造と操作 |
| [実データ前処理ユーティリティ](docs/data/preprocess.md) | 欠損値補完・対数・差分・移動平均・標準化・頻度変換 |
| [モデル変数と実データ系列のマッピング表](docs/data/variable_mapping.md) | 各モデル変数と実データ系列の対応・単位・変換注意事項 |
| [金融ストレス観測 利用ガイド](docs/data/financial_stress.md) | credit-tier（30日物 A2/P2・AA 非金融CP金利）・SOFR・TGCR・IORB・長期金利の8系列のEDP経由取得・同日整列差分/変化の派生指標・EDPの提供停止（410 `distribution_stopped`）を含む失敗statusの扱い（Issue #260 Part B・#312） |
| [日本マクロデータ接続 設計方針](docs/data/japan_macro_sources.md) | BOJ・内閣府・財務省・総務省のデータソース整理・優先順位・ライセンス |

### アーキテクチャ・LLM 層

| ドキュメント | 内容 |
|---|---|
| [モデル共通インターフェース](docs/architecture/model_interface.md) | 抽象型階層・命名方針・新規モデル追加ルール |
| [パッケージ構成とアーキテクチャ概要](docs/architecture/package_structure.md) | ソースツリー・include 順序・Node 型階層・補間 |
| [AIエコノミスト化アーキテクチャ](docs/architecture/ai_economist.md) | 分析カーネル・データ層・LLM 層の全体構成とデータフロー |
| [LLM 接続層の設計](docs/architecture/llm_layer.md) | LLM 層の責務・入出力仕様・禁止事項・安全性方針 |
| [LLM Provider 設定ガイド](docs/architecture/llm_provider.md) | provider 抽象化・OpenAI 設定・MockProvider・差し替え方法 |
| [AnalysisContext 設計](docs/architecture/analysis_context.md) | LLM へ渡す構造化コンテキスト型の設計・構造・利用例 |
| [クロスモデル推論層の設計](docs/architecture/cross_model_reasoning.md) | Keen 実証結果と既存モデルの概念対応・mapping 導出・出力 section・安全性（ADR 0006） |
| [マクロイベント変換契約](docs/architecture/macro_event_contract.md) | 観測イベント/解釈シグナル/シナリオ仮定/適用モデル入力の4層分離・共通イベント属性・イベント型のモデル入力マッピング表・同時/競合/重複イベントの処理・イベントログと再現契約・API 境界 |
| [シナリオ時間軸の意味論](docs/architecture/scenario_time_semantics.md) | 四半期の内部時刻表現・期首一括適用・公表日/経済的有効日/判明時刻の区別・適用四半期の割当規則・持続/減衰の時間形状・vintage と as-of 規則 |
| [Japan Fiscal Scenario Lab capability / mapping 契約](docs/architecture/japan_fiscal_scenario_capability.md) | 5 scenario family（低成長+高金利・財政再建・金融抑圧・高成長/生産性・JGB funding-cost）× 候補モデル11種=55セルのrepresentability判定（`representable`/`partial`/`not_representable`）と判定規則・明示的Scenario Assumption概念9種の単位/時点基準とイベント層target conceptとの対応・family別の分解規則と禁止代理の列挙・モデル別mapping（変数/単位/時間軸/換算）と#276への実装要件・gap register 15件（`G-01`利付き政府債務ストック不在・`G-02`日本較正済みモデル不在・`G-03`GDP成長率パス入力不在ほか）・FRE contextを`observed_context_only`に固定しaffinity/share/confidenceをmagnitudeへ変換しない契約・`claim_level`による「言えること/言えないこと」の分離（Issue #274） |
| [イベント・シナリオ実行層 統合設計](docs/architecture/macro_event_runtime_integration.md) | 契約と実装の整合レビュー（差異30件と解決先）・共通イベント層/シナリオ層/モデル固有mapping層/実行層の責務分離・`src/scenarios/` の配置とinclude順序・4層レコード型とイベント型レジストリ・`Scenario`/`run_scenario`/比較診断/シリアライズの公開API・失敗契約の3層分離と実行ステータス・時点指定2基準と時間形状6種・既存シナリオAPIの並置維持と共通化範囲・イベントログ/hash/metadata予約キー/replay契約・テスト戦略・実装作業の分解 |
| [Japan Fiscal Scenario Lab claim-level / coverage 契約](docs/architecture/japan_fiscal_claim_level_contract.md) | #274 の capability findings を #275 scenario schema・#276 result artifact・#277 fixture・Market Analyzer consumer へ lossless に伝播する契約・`claim_level` 4段階ごとの主張可能な診断と `numeric_semantics`（model-unit相対/正規化偏差/日本の量）・現在55セルに `magnitude` が0件であることのload時invariant・representability と coverage（概念/出力/チャネル）の分離・family と同粒度の因果チャネル25本と被覆状況（F1成長・F3 BOJ/JGB吸収・F5 sovereign legがunsupported）・`family_complete` が全セルfalseであること・禁止する主張8種・実行時検証 `japan_fiscal_validate_claims` と違反コード7種・downstream handoff requirements 22件（`H-01`–`H-22`）・日本較正で `claim_level` を上げる際のversioning rule（Issue #285） |
| [Japan Fiscal Scenario Lab scenario catalog / explicit assumption schema / FRE context 契約](docs/architecture/japan_fiscal_scenario_schema_contract.md) | FRE snapshot を保持する`JapanFiscalFREContext`（observed_context_only）と明示的assumptionを保持する`JapanFiscalScenarioAssumption`の型分離・5 scenario familyの catalog を `japan_fiscal_family_spec`（#274）からそのまま導出し独自に再定義しない決定（`H-01`）・magnitudeの0とmissingを「concept ごとに assumption が存在するか」で区別する設計・`magnitude_source=:external_belief`のconstruction時拒否（`H-04`）・`unit`/`direction`をconcept/magnitudeから導出しフィールドとして二重保持しない設計・`japan_fiscal_assumption_set_hash`（assumption集合のみ）と`japan_fiscal_scenario_content_hash`（scenario全体、両contract versionを含む）の2種のhash分離によるFRE context非依存性の保証（`H-05`）・hash自己参照排除・RFC 8785正準化+SHA-256・fail closed decode（未知キー/hash改変の検出）・`japan_fiscal_scenario_schema_contract()`によるMarket Analyzer向け単一Dict export（Issue #275） |
| [Japan Fiscal Scenario Lab model adapter / scenario runner / result artifact 契約](docs/architecture/japan_fiscal_scenario_result_contract.md) | #274 が採用した14セルを一般 macro-event レイヤーを経由せず各モデルの既存 public API で実行する adapter・「評価区間の先頭期からの恒久 step」を唯一の適用規則とする決定・9モデル×14セルの concept→variable 単位換算表・`claim_level` が許す診断だけを計算する設計・coverage の丸ごと埋め込み（H-06）・F5 の sovereign / private leg 分離（H-11）・`japan_fiscal_validate_claims` による実行前検査（H-07）・`Union{JapanFiscalScenarioResult,JapanFiscalScenarioRejection}` による拒否・hash と atomic write（Issue #276。result artifact は #277 で 2.0.0 に改訂） |
| [Japan Fiscal Scenario Lab deterministic E2E・fixture・Market Analyzer handoff 契約](docs/architecture/japan_fiscal_scenario_handoff.md) | Japan Fiscal Scenario の vertical slice（FRE snapshot → explicit Scenario Assumption → model-specific mapping → deterministic artifact）を fixture で完全再現し Market Analyzer へ受け渡す consumer boundary・FRE / DME / Market Analyzer の責務境界と consumer が守る規則（Julia 型を共有しない・未知 major / hash 不一致 / schema 違反の fail closed・missing を 0 にしない・claim_level を昇格させない）・result artifact 2.0.0 への改訂（`artifact_kind`・family 全概念の `assumption_disposition`（explicit / not_specified × applied / held_at_baseline / not_accepted / conversion_not_implemented）・必須概念の未指定を 0 とみなさず `missing_required_assumption` で拒否・`primary_balance` の変換未実装を `conversion_not_implemented` で拒否・構造化された rejection・version chain / coverage / claim_level 整合の fail closed decode・入力順非依存・`generated_at` の注入）・versioned handoff bundle `japan-fiscal-scenario-handoff/1.0.0`（`index.json`・契約 export 4 種・scenario・artifact・SHA-256・`bundle_content_hash`・artifact から導出した case 要約と検査される tags・consumer が拒否すべき negative artifact 6 種）・`schemas/` の JSON Schema 3 種（result / rejection・scenario・handoff index）と `x-semantic-invariants`・representative fixture（scenario 16・case 31。5 family すべてに実行結果・not_representable・必須 assumption 未指定。FRE なし / unavailable / score だけ変更・explicit zero・変換未実装・未対応 unit / horizon ほかの入力エラー）・決定論 / round-trip / replay の保証範囲（数値以外の完全一致と数値の許容誤差・hash 完全一致は `exact_match` として別報告）・semantic guardrails の検査対応・scenario interpretation guide（claim_level・numeric_semantics・direction は最終期の符号・peak / trough・「ショック後 n 期」・onset / recovery の定義・モデル別の注意）・既知の限界・Issue #273 の DME 側完了条件との対応（Issue #277） |
| [PNE sector-output-path 受け入れ契約（cross-model input 契約）](docs/architecture/pne_sector_output_integration.md) | production-network-engine の `production-network-sector-output-path/v1` を観測事実ではなく upstream model-derived scenario result として受理する契約・L1/L2/event由来L3のいずれにもせず `L3` の兄弟型 `ModelDerivedInput` を置き `L4`（`AppliedModelInput`）で合流させる意味論・受理（`X1`）→互換性判定（`X2`）→mapping（`X3`）→`ModelDerivedInput`（`X4`）→モデル固有mapping（`X5`）→実行（`X6`）→保存/replay（`X7`）の処理段と段別の禁止事項・PNE v1 の schema/semantic invariant の Julia 再実装と DME 側 `content_hash`（RFC 8785）による identity・geography を `(system, economy_id)` 完全一致で判定し既定 fail closed とする規則と transmission mode 3種（`:same_economy`/`:explicit_cross_economy`（v1 受理先なし）/`:hypothetical_override`（synthetic source 限定））・現行 Japan-PNE→US-CCC を3 mode すべてで別コードで拒否する negative golden・target model 選定（CCC のみ。適用先は `ext_demand_s2`/`_s3` への派生中間需要チャネル1種、他の外生5変数と CCC 対応部門自身の供給能力は `unmapped_target_concept`、他10モデルは `unsupported_target_model`）と受理条件 `DD-1`–`DD-8`（producer set の産出不変を機械検査し供給ショックの需要ショック化を防ぐ）・DME 所有の mapping artifact（`dme.cross-model-mapping/1.0.0`）と weight basis 3種・unmapped source sector の明示宣言・再正規化しない coverage・時間 mapping（quarter 恒等/month→quarter 平均のみ受理、anchor 必須・部分四半期拒否・horizon 末未回復拒否・2基準の配置）・event registry を経由せず `run_cross_model_scenario` を新設し `run_scenario`/`Scenario`/`AppliedModelInput`/`scenario.json` を変更しない決定・拒否30種/警告10種・provenance chain と metadata 予約キー10個・PNE bytes 不要の replay・gap register `PG-01`–`PG-11`・実装分解 `PN-1`–`PN-3`（#281–#283）（Issue #280）。`X1`–`X3`（PNE v1 の受理・compatibility report・mapping 適用）は #281 で実装済み（`src/scenarios/pne_sector_output_path.jl`・`cross_model_mapping.jl`・`cross_model_compatibility.jl`、実装時の明確化は同書 §19）。`X4`–`X7`（`ModelDerivedInput`・CCC cross-model adapter・`run_cross_model_scenario`・保存/replay）は #282 で実装済み（`src/scenarios/cross_model_input.jl`・`adapters/capex_credit_cycle_cross_model_adapter.jl`・`cross_model_runner.jl`、同書 §20）。cross-repository の fixture・provenance・replay E2E は #283 で固定済み（PNE の実 CLI 経路で生成した synthetic fixture `test/fixtures/pne/producer/` による `X1`→`X7` の完走、公式 2020 Japan IO 由来 bridge artifact の identity metadata のみを commit した `test/fixtures/pne/official_jp/` による Japan→US CCC の 3 mode 拒否 golden、vendor schema の contract surface golden と schema 駆動 mutation による drift 検出、PNE checkout と照合する `test/fixtures/pne/regenerate_cross_repo.jl`、`test/test_pne_cross_repo_e2e.jl`、同書 §21） |
| [部門別CAPEX・信用循環モデル 実証統合設計](docs/architecture/capex_credit_cycle_empirical_integration.md) | 実証化契約と実装済みモデル層/イベント層/データ層の整合レビュー（差異30件と解決先）・catalog→raw observation→measurement→dataset→較正/識別/推定→履歴再生→検証/robustness の7段データフローと段別の禁止事項・追加11ファイルの配置とinclude順序/export・公開型23個/公開関数23個/公開定数21個の契約・失敗契約の3層分離と段別ステータス語彙・標本端点の決定規則とvintage semantics・パラメータ6区分の注入点と `structural` 引数の新設・逆較正48 targetキーの観測対応表・履歴再生をイベント層APIを変えずに構成する3段構成・検証7 dimensionとrobustness 7軸・hash 5種とprovenance連結・テスト戦略62項目・実装作業の分解 |
| [Julia品質Export Contract](docs/contract/julia-quality-export-v1.md) | `software-quality-dashboard` 連携用に DME が所有する versioned contract（`julia-quality-export/v1`）。トップレベル構造・予約ツール名7種のresult構造（Pkg.test/Aqua.jl/JuliaFormatter.jl/Coverage.jl/JET.jl/BenchmarkTools.jl/Documenter.jl）・status別必須/禁止フィールド・redaction方針・versioning方針・Julia API・fast/slow/docs lane の実行方法とArtifact公開 |
| [PNE sector-output-path contract（vendor）](docs/contract/pne/README.md) | production-network-engine が所有する `production-network-sector-output-path/v1` の JSON Schema と contract fixture（`test/fixtures/pne/sector_output_path/v1/`）の vendor コピー・`MANIFEST.json` による upstream commit と SHA-256 の固定・同期手順（Issue #281） |
| [LLM 出力の安全性・免責・禁止表現ルール](docs/llm_safety.md) | 禁止表現・必須記載・プロンプトテンプレート・出力チェックリスト |

### 設計決定記録（ADR）

| ドキュメント | 内容 |
|---|---|
| [ADR 0001: Minsky系モデルとして Keen モデルを採用](docs/adr/0001-minsky-model-selection.md) | Minsky系金融不安定性モデル初版の採用決定と選定理由 |
| [ADR 0002: Keen モデルの統合方式](docs/adr/0002-minsky-integration-design.md) | 既存インターフェース準拠・自前 RK4・LLM 層無拡張という統合方針の決定記録 |
| [ADR 0003: Minsky 資金調達区分の診断層](docs/adr/0003-minsky-financing-regime-diagnostics.md) | 診断を Keen 本体から分離した読み取り専用層とし hysteresis を不採用とする決定記録 |
| [ADR 0004: Keen モデル実証化の識別戦略](docs/adr/0004-keen-empirical-calibration-strategy.md) | 米国基準・指数/比率の検証義務・Δt=0.25 の時間軸契約・固定/推定分離・ODE residual 採用の決定記録 |
| [ADR 0005: Keen 実証結果の AI 説明契約](docs/adr/0005-keen-ai-explanation-contract.md) | 観測・測定・推定・モデル出力・診断proxy・感応度を分離する根拠階層、source reference、禁止解釈、構造化出力・fallback 契約 |
| [ADR 0006: クロスモデル推論契約](docs/adr/0006-cross-model-reasoning-contract.md) | 概念対応（ModelConceptMapping）の明示、repository metadata 限定、同名変数の非同一視、比較不能の非統合、fit 比較制限の決定記録 |
| [ADR 0007: SFC 統合契約](docs/adr/0007-sfc-integration-contract.md) | SIM 型を初版 SFC とし、会計恒等式をモデル方程式と別の検証契約とする・不整合を自動補正せず構造化・SFCResult を別型で adapter 接続・compare v1 非破壊/v2 加算の決定記録 |
| [ADR 0008: Real-rate model artifact 統合契約](docs/adr/0008-real-rate-model-artifact-export.md) | economic-data-provider ADR 006 準拠の JSON artifact 生成・RFC 8785 正準化の実装範囲・hash 自己参照排除・UTC固定・rate_basis統一とP1Y集約方式・期待インフレ率の閉形式導出・horizon限定の決定記録 |
| [ADR 0009: 部門別CAPEX・信用循環モデルの責務境界](docs/adr/0009-capex-credit-cycle-model-responsibilities.md) | Keen 拡張ではなく独立モデルとする・責務を判定問題に必要な範囲へ限定する・会計整合性を残差部門つき部分閉鎖に限定し SFC を名乗らない・横断比較で保証するもの/しないものの分離の決定記録 |
| [ADR 0010: マクロイベント変換・シナリオ時間軸契約](docs/adr/0010-macro-event-scenario-contract.md) | イベントを4層に分離し belief を直接モデル入力へ変換しない・適用先を外生変数に限定し近似適用を行わない・期首一括適用・固定順合成による順序依存の排除・magnitude 捏造禁止・event_set_hash による再現契約の決定記録 |
| [ADR 0011: 部門別CAPEX・信用循環モデルの動学契約](docs/adr/0011-capex-credit-cycle-dynamics-contract.md) | 動学を陽解法の離散時間系とし期内に同時方程式を置かない・全循環の遅れを列挙する・主体最適化と均衡求解を置かない・数値ガードを経済制約/制約違反/打ち切りの3層へ分離する・推定対象を行動パラメータの一部に限定する・baseline を成長率ゼロの定常状態とし逆較正で与える・ループ利得と寄与分解を反実仮想で定義する決定記録 |
| [ADR 0012: 部門別CAPEX・信用循環モデルの実証化契約](docs/adr/0012-capex-credit-cycle-empirical-contract.md) | 観測方程式をmetadata付き変換契約として定義する・企業開示を較正入力から除外する・起点ショック規模と診断閾値を較正しない・`:as_of` を実装せず「その時点で判断できた」と述べない・推定をブロック分割し順序を固定する・弱識別時の対応を事前に規則化する・Q4を履歴再生から外し増幅度を観測から計算しない・数値fitと構造的検証を分離し単一pass/failを課さない・実証fitを因果/危機確率/投資助言へ読み替えない決定記録 |
| [ADR 0013: 部門別CAPEX・信用循環モデルの統合実装契約](docs/adr/0013-capex-credit-cycle-integration-contract.md) | 文書間の不一致を暗黙に吸収せず31件を登録し解決先を明示する・上流改訂を改訂節として行い改訂節を正本とする・統合の名目で経済的判断を新設せず因果グラフの欠落は差し戻しとして保持する・在庫を当期価格で評価し `valchg_s ≡ 0` を撤回する・`price_s` を先決変数としてステップ5冒頭で確定し資本財受注の価格と時点を揃える・閉じ変数を `capex_defer_s1` の1本に確定し超過を `funding_forced_s` として観測可能にする・`exogenous_variables` を既定メソッド付きで新設する・数値解法設定を共通 `SolverOptions` へ追加しない・`simulate` は系列のみ返し完全な結果を別型で返す・定常条件違反を入力エラーとして扱いT3の例外禁止と区別する・会計プリミティブを再利用するが `SFCResult` を返さない・能力語彙を拡張しない・`SimulationResult` 非変更とmetadata予約キー20個・潜在変数を出力しつつ観測可能性を保持する・NaN伝播停止を4箇所に固定する・診断閾値を外部化しループ作動からラベルを推論しない・イベント層との接続点を1点に限定しイベント基盤を先取りしない・動学テストで数値の期待値を固定せず反例テストを必須とする・実装作業を8件へ分解する決定記録 |
| [ADR 0014: Digital Twin / Digital Shadow の名称使用条件](docs/adr/0014-digital-twin-naming-conditions.md) | 現段階でDigital Twin / Digital Shadowを名乗らない・`Digital Shadow` の最低条件4件（定期取込・乖離の継続記録・vintage・provenanceと再現）と `Digital Twin` の追加条件4件（継続同期・状態推定・予測誤差更新・予測性能の継続報告）を先に固定する・充足判定を実装Issueとテスト/デモの提示で行い自己申告しない・「部分的な」「〜的」等の緩和表現を禁じる・条件を緩める変更は本ADRの改訂としてのみ行う・LLM層の禁止表現へ追加する決定記録 |
| [ADR 0015: イベント・シナリオ実行層の統合実装契約](docs/adr/0015-macro-event-runtime-contract.md) | 契約と既存実装の差異30件を登録し解決先を明示する・4層をレコード型としイベント型9種を宣言的レジストリで持つ・層飛ばしを型で禁じる・時点指定を暦日基準とモデル期基準の2基準とし混在を拒否する・失敗を例外/構造化拒否/警告の3層へ分け実行ステータスを4値に固定する・適用先を持たないイベントを既定でfail closedとする・既存シナリオAPIを非推奨にせず並置維持し時間形状と合成のみ共通化する・外生パスをモデル実行前に全期確定させる・`SimulationResult` 非変更とイベント層metadata予約キー・replay入力をScenario artifactに限定する・hash対象を明示しvolatile fieldを除外する・部門集約と `:as_of` を実装しない決定記録 |
| [ADR 0019: 長期金利・funding-cost shockの分離契約](docs/adr/0019-long-rate-funding-shock-contract.md) | イベント型を9種から10種へ拡張し `:LongRateFundingShock` を追加する・新しい exogenous 変数を追加せず既存の `spread_shock_ex` を適用先とし加算合成する・生データ分解（`FundingShockComponents`）とモデル入力変換（`FundingShockPassThrough`、versioned）を分離し暗黙の1:1マッピングにしない・残差を`term premium`と呼ばない・`credit_spread_shift_bps`は既存`:CreditSpreadShock`に委ね二重計上を避ける・`:PolicyRateChange`との型レベルの独立性を保証する決定記録（Issue #260 Part A） |
| [ADR 0020: Japan fiscal scenario capability契約](docs/adr/0020-japan-fiscal-scenario-capability-contract.md) | 5 scenario family×11モデル=55セルの判定を実装前に固定し宣言的レジストリで持つ・representabilityを宣言値でなくfamily仕様（required_concepts/required_outputs）からの導出値として強制する・表現不能な概念を`:not_accepted`行として理由つきで記録し禁止代理をfamily別に列挙する・FRE snapshotを`observed_context_only`に固定し`:external_belief`を受理しない・金融抑圧を単一政策金利ショックへ縮約せず3概念へ分けAD-ASを`not_representable`と判定する・`claim_level=:magnitude`を`japan_calibrated`のときのみ許し該当セルを0にする・GDP成長率パスを受け取るモデルが存在しないことを確定し生産性ショックと区別する・VARを構造識別不在により全familyで`not_representable`とする・JGB funding-costをsovereign legとprivate pass-through legに分け#260契約の再利用範囲を要素別に確定する・ギャップ15件を限界として登録する・familyごとに`:primary`を1つだけ置きモデル合成を行わない・モデル方程式と既存APIを変更しない決定記録 |
| [ADR 0021: Japan fiscal claim-level契約](docs/adr/0021-japan-fiscal-claim-level-contract.md) | `claim_level` を「主張してよい診断」と「数値系列の意味づけ」へ機械可読に展開する・`magnitude` 0件をload時invariantとして検査する・representability と coverage を別フィールドで追跡し #274 registry から導出する・family と同粒度の因果チャネルを宣言し `family_complete` を全セルfalseとする・未較正モデルの数値系列は保持しつつラベルを `numeric_semantics` で制御する・契約を文書でなく実行時検証関数として提供し未対応の非開示も違反とする・禁止する主張8種を語彙として固定する・downstream handoff requirements 22件を宣言的レジストリで持つ・`claim_level` 昇格の条件とversion規則を先に固定しconsumerの暗黙昇格を禁じる・#274 registryとモデル方程式を変更しない決定記録 |
| [ADR 0022: Japan fiscal scenario schema契約](docs/adr/0022-japan-fiscal-scenario-schema-contract.md) | FRE contextを`JapanFiscalFREContext`として型分離しmagnitudeを計算する関数の引数に一切現れないようにする・0とmissingの区別をnullable fieldでなく「assumptionが存在するか」で表す・`unit`/`direction`をconcept/magnitudeからの導出値としフィールドとして二重保持しない・`magnitude_source=:external_belief`をconstruction時に拒否する・scenario catalogを#274の`japan_fiscal_family_spec`からそのまま導出し独自に再定義しない（load時invariantで検査）・family単位のhorizon/persistence代表値をcatalogに持たせずper-model粒度の誤読を避ける・content_hashをprovenanceのフィールドとして持たずhash自己参照を排除する（ADR 0008と同型）・`assumption_set_hash`（context非依存）と`scenario_content_hash`（両contract version含む）を分離しH-05をテストでなく関数の性質として満たす・fail closed decodeで未知キー混入とhash改変を検出する決定記録 |
| [ADR 0023: Japan fiscal scenario result artifact契約](docs/adr/0023-japan-fiscal-scenario-result-artifact-contract.md) | assumption を評価区間の先頭期からの恒久 step としてのみ適用する・9モデルいずれも一般 macro-event レイヤーを経由せず既存 public API を直接呼ぶ・診断を `claim_level` が許す範囲だけ計算しフィールド自体を作らない・`Union{Result,Rejection}` で型分岐させる・baseline / scenario を同一 baseline params から導出し一致を構成上保証する・coverage を丸ごと埋め込む（H-06）・F5 の sovereign / private leg 分離（H-11）・Greek 文字パラメータ名を値配列としてハッシュする・hash 自己参照排除と atomic write・新しい日本較正を発明しない決定記録 |
| [ADR 0024: PNE sector-output-path の cross-model input 契約](docs/adr/0024-pne-sector-output-cross-model-input-contract.md) | PNE の産出パスを upstream model-derived scenario result として扱い第5の層を追加せず `L3` の兄弟型 `ModelDerivedInput` を置き `L4` で合流させる・PNE package を import せず v1 の schema/semantic invariant を Julia で再実装し DME 側 `content_hash` を正本 identity とし PNE の `hash_document` を再計算しない・geography を `(system, economy_id)` 完全一致で fail closed とし transmission mode 3種を既定値なしで宣言させる・`:explicit_cross_economy` の受理先を空集合とする・`:hypothetical_override` を synthetic source に限り Japan-PNE→US-CCC をどの mode でも拒否する・対象を CCC のみとし適用先を `ext_demand_s2`/`_s3` への派生中間需要チャネルに限り producer set の産出不変を検査する・mapping を DME 所有の versioned artifact とし unmapped を明示宣言させ `:declared_target_share` を再正規化しない・時間 mapping を quarter/month に限り部分四半期と horizon 末未回復を拒否する・event registry を経由せず `run_cross_model_scenario` を新設し既存 API/schema/hash を変更しない・cross-model の拒否/警告を独立語彙とし `on_unmapped=:warn` で緩めない・provenance chain と metadata 予約キー10個・`scenario.json` を書かない別 schema の成果物と PNE bytes 不要の replay の決定記録 |
| [ADR 0025: Japan fiscal scenario deterministic E2E・consumer handoff 契約](docs/adr/0025-japan-fiscal-scenario-handoff-contract.md) | 必須概念の未指定を 0 とみなさず `missing_required_assumption` で拒否する・adapter の実装済み概念を宣言し変換未実装の explicit assumption を `conversion_not_implemented` で拒否し実行後に applied_inputs と照合する・family 全概念の `assumption_disposition` を持たせ黙殺と 0 化をコンストラクタと JSON Schema の両方で表現不能にする・拒否を構造化し `artifact_kind` で判別させる・result artifact を 2.0.0 に上げ互換経路を設けない・入力順非依存・`generated_at` の注入・versioned handoff bundle と artifact から導出した要約の load 時検査・`schemas/` の JSON Schema と `x-semantic-invariants`（src に汎用バリデータを置かない）・consumer が拒否すべき negative artifact 6 種・replay を数値以外の完全一致と数値の許容誤差で成立させ hash 完全一致を別報告にする・magnitude を FRE snapshot と独立した入力で明示する決定記録 |
| [ADR 0026: batch artifact retention と batch image publication 契約](docs/adr/0026-batch-artifact-retention-and-image-publication.md) | Fargate task 終了後の artifact retention を S3 object sink とし EFS と ephemeral+CloudWatch を理由つきで却下する・`--out` への書き込みを正本として artifact の後に `run-manifest.json`（`dme-run-manifest/v1`）を書き sink では `<prefix>/runs/<run-id>/` へ artifact→manifest の順に `If-None-Match: *` で PUT し manifest の無い prefix を未完了とする・run id を `--run-id`>`DME_RUN_ID`>ECS task id>生成値の単回使用とし再利用を `412`/exit 4 で拒否する・失敗 run は category だけの失敗 manifest を publish しホストパス/credential/自由記述を記録しない・AWS 固有コードを `src/batch/artifact_sink.jl` に閉じ新しい依存無しで SigV4 を実装する・image を AL2023 minimal + checksum 検証済み公式 Julia 1.13.1 tarball（CI・Manifest と揃えて固定）+`microdnf upgrade`・root 所有のコード/depot・artifact volume と `/tmp` のみ書き込み可・OCI label にする・main の承認済み commit を dispatch で `Pkg.test()`→amd64 build/検証→OIDC→immutable SHA tag→ECR から pull した digest の再検証→ECR scan `COMPLETE` 待ちと A8 evidence の順で publish する・Julia runtime を evidence で追跡する決定記録（改訂 1＝Issue #295 の Julia 更新、改訂 3＝Issue #296 の native ECR 比較に基づく AL2023 選択。新しい本番 digest の公開・PAP handoff はマージ後） |
| [ADR 0028: public リポジトリとして公開してよい範囲](docs/adr/0028-public-repository-scope.md) | DME を public のまま維持する決定（2026-11-06）と、その条件を記録する。fixture は出典区分（synthetic・public-statistics-derived・withheld）を1つずつ持ち、公表統計を基にしたものには出典を表記する。FRED から取得した値と第三者が著作権を持つ値はそのまま commit しない。AWS アカウント ID は認証情報ではないので secret にはしない。ただし commit する文書・evidence では `<pap-account-id>` に置き換え、publish ログでは最初の step で伏せ、tracked file に入っていないかをテストで検査する。Actions のログと artifact は公開物として扱う。git 履歴の書き換え・既存ログの削除・LICENSE の選定は対象外 |
| [ADR 0029: ICE BofA 2系列の提供停止への追従と代替指標](docs/adr/0029-ice-bofa-distribution-stop-and-replacement-indicators.md) | EDP 契約6.0.0（EDP ADR 072）で提供が止まった ICE BofA の CCC & Lower OAS・US High Yield OAS（と同じ権利表示の US Corporate OAS）を、FRED 区分 "Public Domain: Citation Requested" の系列で置き換える決定記録。`weak_credit_state` を 30日物 A2/P2 − AA 非金融CP金利の同日差分（`cp_a2p2_minus_aa_bp`、catalog 2.0.0・assessment/rule 2.0.0。閾値の数値は据え置きで未較正）に、CCC の `spread` を `HQMCB10YRP − GS10`（主系列）と `RIFSPPNA2P2D90NB − TB3MS`（alternative proxy）に置き換え、`CapexSeriesSpec.reference_key` による差分構成を measurement 層に追加する。EDP の HTTP 410 `distribution_stopped` を `:distribution_stopped` status として障害・データなしと区別し（`detail.code`・`reason_code` のトークンだけを保持）、holdout の3 dimension に `input_statuses` を持たせる。再配布できない ID を両 catalog の validator が拒否する。HY・CCC 層を観測しなくなる限界と、Moody's 系・CPFF・GZ spread を見送った理由を記録（Issue #312）。改訂1（Issue #314、EDP 契約6.1.0・EDP ADR 073）: CCC catalog の FRED の `provider_series_id` を素の ID にして validator で `FRED_` 接頭辞を拒否し、`fred.jl` の `:rest_api` を素の ID で要求する（`DataSeries.id` は `FRED_<id>` のまま、`daily` 等は `Monthly` に寄せず拒否）。EDP が日次で返す `RIFSPPNA2P2D90NB` を CCC adapter が暦月平均へ縮約する `daily_reduction` を追加し、`spread` の provider gap を外す |
| [ADR 0030: Japan fiscal scenario の batch コマンドと scenario set 契約](docs/adr/0030-japan-fiscal-batch-command.md) | `dme japan-fiscal run`（FRE current acceptance artifact と scenario set を入力に全 cell を実行し、handoff bundle を `<out>/japan-fiscal/handoff/` に、run manifest を `<out>/japan-fiscal/run-manifest.json` に書いて ADR 0026 の sink へ publish する）と `dme japan-fiscal validate-scenario-set`（モデルを実行せず PAP が pin に写す検証レポートを stdout に書く）の決定記録。入力はローカルのパスか input store（`--input-store`/`DME_INPUT_STORE`、SigV4 GET、404 は exit 2・それ以外は exit 4、16 MiB 上限、run 開始前に読む）。FRE artifact は必要なフィールドだけを読み、受け付ける版（artifact 1.0.0、snapshot 1.6.0–1.8.0）を明示し、`semantic_digest` を Python `json.dumps` と同じ規則で snapshot から再計算して `snapshot_id = fre-snapshot:sha256:<semantic_digest>`（finance-checker ADR-0060 の `exact`）にする。二重実行が再現しない artifact を拒否し、regime_determination を finance-checker と同じ規則で決め、FRE の score を magnitude にしない。scenario set `japan-fiscal-scenario-set/1.0.0`（`schemas/japan-fiscal-scenario-set-v1.schema.json`。重複キー・未知キー・未参照 scenario を拒否、cell 100 件・horizon 200 期まで、必須 assumption の欠落は文書の不正ではなく `missing_required_assumption` の rejection）と検証レポート `japan-fiscal-scenario-set-report/1.0.0`（`japan_fiscal_preflight` で run と同じ判定）。一部・全部の cell が rejection でも公開できれば exit 0、モデル失敗は exit 3。tag の内容からの導出・最初の適格な result からの negative artifact・publish 前の自己 load・URI とホストのパスを含めないこと。preset を作らない理由と見送った選択肢（宣言 digest の流用・FRE schema の取り込み・1.6.0 限定・cell ごとの run）を記録（Issue #316・#317） |
| [ADR 0018: 部門別CAPEX・信用循環モデルの実証実装契約](docs/adr/0018-capex-credit-cycle-empirical-runtime-contract.md) | 実証層を7段の一方向データフローとする・系列catalogの正本をDME内のversioned定義とし企業開示が較正roleを持つことをvalidatorで拒否する・providerが返さないmetadataを `missing` として保持し宣言値で埋めない・`capex_credit_cycle_model` に非破壊の `structural` を追加する・逆較正48キーに由来区分を付け観測から作れない量を観測較正値として提示しない・`ext_demand_s` の分割が識別されないことを明記し識別仮定を固定する・方程式別残差を推定層に閉じて実装し一致をテストで統制する・弱識別対応を事前適用と事前固定/事後発火の2段に分ける・履歴再生をイベント層APIを変えずに構成し助走区間の外生を定常固定にする・vintageの未申告を `"unknown"` とする・検証に総合スコア/pass-fail/観測側増幅度のフィールドを型として作らない・`SimulationResult` 非変更・artifact identityを5種のhashで連結する決定記録 |
| [ADR 0016: Julia品質Export Contract v1](docs/adr/0016-julia-quality-export-contract.md) | `software-quality-dashboard` 連携用に DME が契約を所有する初のケース（real-rate model artifact とは逆方向）・`tools` を open な辞書とし各ツールの `result` 構造を本Issueで確定しない・`status` 5値ごとに必須/禁止フィールドを構造的に強制し `0`/未計測/未導入/実行失敗を混同しない・自由記述フィールドは自動redact、構造化データは秘匿情報らしき文字列を検出したら reject する2層防御・real-rate model artifact のUTC固定/正準JSON/atomic write/汎用バリデータ不使用のdoctrineを踏襲・上書き可能なephemeral artifactとしhash自己参照フィールドを持たない決定記録 |
| [ADR 0017: Documenter.jl の採用範囲とドキュメント品質Export](docs/adr/0017-documenter-adoption-and-docs-quality-export.md) | Documenter.jlを「公開サイトの生成器」ではなく「docstringのビルド検査器」として採用し`deploydocs`を呼ばない・サイトの対象を`src/**`のdocstringに限定し既存Markdownを移行しない・APIページの対象ファイル一覧を`docs/make.jl`が`src/`走査で生成し割り当て漏れをビルド失敗にする・doctest/linkcheckを初期導入では実行しない・warningを無条件にfailへ昇格させずDocumenterエラークラスごとに方針を決める・ビルド失敗をツール実行の失敗と区別する・カテゴリ別件数を取得できない場合は`null`にする・docs変更で起動する独立workflowとする・ビルド失敗はCI失敗として扱いwarningは扱わない決定記録 |

### 開発

| ドキュメント | 内容 |
|---|---|
| [品質チェックとローカル検証手順](docs/development/quality_checks.md) | Aqua.jl・JuliaFormatter・テスト実行方法・品質Export の各 lane（fast / JET slow / benchmark slow / Documenter docs）のローカル実行手順 |
| [Keen 実証説明の LLM 回帰テストと安全性評価](docs/development/keen_llm_regression.md) | 契約/parser/シナリオ/golden/forbidden の評価レイヤー・安全性評価器・fixture 再生成/追加手順・任意 provider 評価 |
| [ECS RunTask batch container guide](docs/deployment/batch_container.md) | batch image の base・書き込み可能パス・read-only root・OCI label・検証スクリプト・ECR publish と scan evidence・S3 artifact retention・PAP への handoff（ADR 0026） |
| [依存パッケージ管理と注意点](docs/development/dependency_management.md) | JuMP・Interpolations・NLsolve の注意点・Manifest.toml 管理 |
| [設定・環境変数管理ガイド](docs/development/configuration.md) | API キー設定・fixture/mock モード・CI 運用方針 |

## 外部データソース

本パッケージが利用する外部データソースおよびその利用条件を示します。

| サービス | 利用条件・クレジット |
|---|---|
| [政府統計総合窓口（e-Stat）](https://www.e-stat.go.jp/) | このサービスは、政府統計総合窓口(e-Stat)のAPI機能を使用していますが、サービスの内容は国によって保証されたものではありません。 |
| [FRED（Federal Reserve Economic Data）](https://fred.stlouisfed.org/) | データは St. Louis Fed が提供する FRED API 経由で取得します。利用には [FRED 利用規約](https://fred.stlouisfed.org/docs/api/terms_of_use.html) が適用されます。 |

このリポジトリは public です。テスト用 fixture の出典区分と出典表記は [`test/fixtures/README.md`](test/fixtures/README.md) にあり、公開してよい範囲は [ADR 0028](docs/adr/0028-public-repository-scope.md) で決めています。

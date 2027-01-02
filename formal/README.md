# SIM の会計恒等式を Lean 4 で検証する

[モデル解説 §4–5](../docs/models/sim_sfc.md) の式を [SIM.lean](SIM.lean) に実数上で記述し、
[Julia の `_sim_run`](../src/models/sfc_sim.jl) と同じ順に 1 期を計算する。
固定するのは所得・富からの消費性向（`0 < α1 < 1, 0 < α2 < α1`）と賃金率（`W > 0`）。
政府支出と税率（`G ≥ 0, 0 < θ < 1`）は毎期選べる。初期貨幣残高は負を含む任意の実数とする。
消費・税・可処分所得から貯蓄を計算して残高を更新し、政府赤字との一致を導く。

| 定理 | 経済的な意味と導出 |
|---|---|
| `denominator_pos` | `d = 1 − α1(1 − θ) > 0`。産出の閉形式でゼロ除算が起きない。 |
| `goods_market` | 産出の式の両辺に分母を掛け、税と消費の式を使うと `Y = C + G`。生産と需要が一致する。 |
| `stock_flow` | 家計の貯蓄から更新した貨幣残高について `Hnext − Hprev = YD − C = G − Tax`。[会計表](../src/analysis/sfc_sim_adapter.jl) の政府赤字 `saving` と一致する。取引行列の貨幣増減は家計が `−saving`、政府が `+saving`。 |
| `stock_flow_all` | 任意の長さ `n` の政策系列について、`stock` が前期末残高を引き継ぐ。各 `t = 0,…,n−1` の推移に `stock_flow` を適用でき、両政策が同時に変化しても成立する。 |

## 再現手順

Git、Lean のバージョン管理ツール elan、DME の Julia 環境を用意し、リポジトリ直下から実行する。
Lean と Lake は [lean-toolchain](lean-toolchain)、mathlib と間接依存は [lake-manifest.json](lake-manifest.json) に固定した。
初回は依存の取得にネットワークが必要。mathlib のビルド済みファイルは使う範囲だけ取得する。

```sh
cd formal
lake exe cache get Mathlib.Data.Real.Basic Mathlib.Tactic.Linarith
lake build
cd ..
julia --project=. -e 'using DME, Test, Dates; include("test/test_sfc_primitives.jl"); include("test/test_sfc_accounting.jl"); include("test/test_sfc_sim.jl")'
```

`lake build` で 6 定理の `#print axioms` を確認する。各定理の依存は Lean 標準の
命題外延性 `propext`、選択公理 `Classical.choice`、商の同値性に関する `Quot.sound` のみ。
未証明の穴を表す `sorryAx` や独自の公理への依存があれば検証失敗とする。
Julia では [SIM テスト](../test/test_sfc_sim.jl) が `simulate` の結果を、`first_period`・`second_period`
で証明した分数を `Float64` に変換した値と絶対誤差 `10⁻¹²` で照合する。外部データや API キーは不要。
入力は `(α1, α2, θ, G, W, H0) = (3/5, 2/5, 1/5, 20, 2, 0)`。
1 期目の期末残高は `160/13`、これを引き継ぐ 2 期目は `3840/169`。
税は Lean の `Tax` と Julia の `T`、期末残高は `Hnext` と `H` が対応する。

## 保証範囲

証明は実数上の数式を対象とする。Julia の実装との対応は上記の数値テストで確認する。
`Float64` の丸め・オーバーフロー、NaN・Inf の伝播、会計判定の許容誤差、数値ソルバー、
会計表全体の実装や実データへの適合性は証明の対象外。既存の Julia テストが引き続き数値挙動を検査する。

## 実測と継続判断

Apple Silicon の macOS で Lean 4.24.0 を一時展開し、固定した依存のソースから
ビルド成果物と mathlib キャッシュが空の状態で再現した。Lean 本体の取得時間は除く。

| 工程 | 所要時間の目安 |
|---|---:|
| 依存ソースの準備（初回の mathlib タグ取得後に `lake update` で履歴と間接依存を取得） | 約 4 分 6 秒 |
| `lake exe cache get …`（783 ファイル、空のキャッシュからの再現時） | 47 秒 |
| `lake build`（初回 / 変更なしで再実行） | 8.1 秒 / 1.5 秒 |
| 上記の Julia テスト（パッケージ読み込みを含む） | 15 秒 |

依存の取得時間は回線で変わる。固定済みの環境を使う通常の再現では `lake update` は不要。
自動検証に組み込む場合は `formal/` の変更時に独立したジョブを使い、
`lean-toolchain` と `lake-manifest.json` の内容をキーに `.lake/`（実測約 1.7 GB）を再利用する案がある。
今回は手元での検証と既存の Julia テストで運用し、Lean の導入は `formal/` 内に限定した。

消費式で前期の富の寄与だけを加算から減算に変える実験を、Lean の一時コピーと Julia の
別プロセスでそれぞれ行った。Lean では `goods_market` と `second_period` の証明が失敗した。
Julia の照合では 12 件中、2 期目の消費と期末残高が失敗した。初期残高がゼロの 1 期目だけでは
この誤りを検出できない。元の式では 6 定理と対象の Julia テスト 1,535 件が通った。

SIM に限って継続し、次は [モデル解説 §4.1](../docs/models/sim_sfc.md#41-定常状態)
の定常値を代入して 1 期後も残高が変わらないことを証明する案を推奨する。
今回の作業量は定義・証明・公理表示を含む Lean 約 90 行と Julia の照合 19 行。
式や出力の変更時は `step` と Julia の計算順、両言語の具体例を一緒にレビューする必要がある。
定常値の検証なら同じ `step` を再利用できる。

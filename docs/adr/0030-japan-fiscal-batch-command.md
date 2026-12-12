# ADR 0030: Japan fiscal scenario の batch コマンドと scenario set 契約

- **ステータス**: 採用
- **日付**: 2026-12-12
- **関連Issue**: [#316](https://github.com/Yuki-Watanabe7/DME/issues/316)（batch コマンド）・[#317](https://github.com/Yuki-Watanabe7/DME/issues/317)（scenario set の schema と検証コマンド）
- **前提ADR**: [ADR 0022](0022-japan-fiscal-scenario-schema-contract.md)（scenario schema・FRE context の型分離）・[ADR 0023](0023-japan-fiscal-scenario-result-artifact-contract.md)（result artifact）・[ADR 0025](0025-japan-fiscal-scenario-handoff-contract.md)（handoff bundle）・[ADR 0026](0026-batch-artifact-retention-and-image-publication.md)（run manifest・artifact sink）・[ADR 0028](0028-public-repository-scope.md)（fixture の出典区分）
- **関連ドキュメント**: [DME CLI](../cli.md) §「Japan fiscal scenario」・[ECS RunTask batch container guide](../deployment/batch_container.md)・[handoff 契約](../architecture/japan_fiscal_scenario_handoff.md)

---

## コンテキスト

Japan Fiscal Scenario Lab は #274–#277 で、FRE snapshot を observed context とし、人が置いた explicit assumption だけを magnitude とする実行と、Market Analyzer 向けの handoff bundle を Julia API として用意した。PAP（platform）はこれを ECS の batch として定期実行し、finance-checker は bundle を FRE の current snapshot と照合する。そのために次の3点が欠けていた。

1. DME を Julia 式なしで呼ぶ batch コマンド。入力は FRE の current acceptance artifact（FRE ADR-0023）と、レビュー済みの assumption の集合である。
2. assumption の集合を PAP が保存・pin できる文書の契約（#317）。PAP は assumption の値を作らず、family も選ばない。pin には scenario ごとの `assumption_set_hash` と cell の一覧を写す（PAP ADR 0019）。
3. finance-checker ADR-0060 が `exact` と判定できる snapshot の識別子。finance-checker は保存された `snapshot_id` が `fre-snapshot:sha256:<semantic_digest>` のときだけ `exact` とする。

## 決定

### 1. コマンドは `dme japan-fiscal run` と `dme japan-fiscal validate-scenario-set` の2つにする

```text
dme japan-fiscal run --fre-artifact A --scenario-set S [--input-store URI]
                     [--out DIR] [--run-id ID] [--artifact-sink URI]
dme japan-fiscal validate-scenario-set --scenario-set S [--input-store URI]
```

- `run` は scenario set のすべての cell（scenario × model × horizon）を `japan_fiscal_run` で実行し、handoff bundle（`japan-fiscal-scenario-handoff/1.0.0`）を `<out>/japan-fiscal/handoff/` に書く。最後に `<out>/japan-fiscal/run-manifest.json` を書き、sink があれば publish する（ADR 0026）。
- `validate-scenario-set` はモデルを実行せず、検証レポートを stdout に書く（§4）。
- 1回の run で scenario set 全体を実行する。cell ごとの run には分けない。1つの bundle の中で、FRE context・契約の版・`generated_at` が揃うからである。

sink 上の key は `<prefix>/runs/<run-id>/japan-fiscal/handoff/index.json` と `<prefix>/runs/<run-id>/japan-fiscal/run-manifest.json` になる。PAP の文書にある例（`dme/runs/<id>/handoff/index.json`）とは異なる。既存コマンド（`simulation/solow/`・`quality/`）と同じく、コマンドのディレクトリを1段挟む規則に揃えた。

### 2. 入力はローカルのパスか input store の key とする

- input store が無いとき、`--fre-artifact` と `--scenario-set` はローカルのパスである。
- `--input-store s3://<bucket>[/<prefix>]`（または `DME_INPUT_STORE`）があるとき、両者は store root からの相対 key である。key は `/` 区切りの各 segment が `^[A-Za-z0-9][A-Za-z0-9._-]*$` に一致しなければならない。先頭の `/`・`s3://`・`..` は拒否する。`DME_INPUT_STORE_ENDPOINT` は S3 互換サーバーを指す（ローカル検証用）。
- 取得は SigV4 署名の GET で行う。実装は sink と同じ `src/batch/artifact_sink.jl` に置く。AWS 固有コードはこのファイルに閉じたままにする（ADR 0026 §5）。
- 失敗の分類は次のとおり。
  - 入力エラー（exit 2）: store や key の形式不正、object が無い（HTTP 404）、16 MiB を超える。
  - I/O エラー（exit 4）: それ以外の HTTP 応答と通信失敗。
  - `s3:ListBucket` の無い role では、object が無いときに S3 が 403 を返すため exit 4 になる。
- 入力の読み込みと decode は run の開始前に行う。入力エラーでは run manifest を書かない。`dme-run-manifest/v1` の `exit_code` は 2 を含まず、既存コマンドの option 検証とも揃う。
- run manifest の `command.arguments` には、入力を `{source, location, sha256, bytes}` で記録する。`source` は `filesystem` か `s3`、`location` は `s3://<bucket>/<key>` か `null`、`sha256` は文書のバイト列の `sha256:<hex>` である。ホストのパスは記録しない。PAP は pin の `document_sha256` とこの値を照合できる。

### 3. FRE acceptance artifact は必要なフィールドだけを読み、FRE の schema を所有しない

- 受け付ける版を明示する。acceptance artifact は `artifact_schema_version` 1.0.0、snapshot は `versions.schema_version` 1.6.0・1.7.0・1.8.0 である。それ以外は入力エラーとする。DME が読むフィールドの構造と意味は 1.6.0–1.8.0 で変わらない（1.7.0 は参考指標、1.8.0 は `metrics[]` の基準期の追加）。
- `JapanFiscalFREContext.snapshot_id` は `fre-snapshot:sha256:<semantic_digest>` とする。`semantic_digest` は artifact の宣言値を写さず、FRE と同じ規則で snapshot から再計算し、宣言値と一致することを確かめる。規則は Python の `json.dumps(sort_keys=True, ensure_ascii=False, separators=(",", ":"))` の SHA-256 で、float は CPython の `repr` と同じ最短表記にする。こうすると、DME が読んだフィールドと identity が同じ snapshot を指すことが保証される。
- 次の artifact は受け付けない。
  - 二重実行が再現していないもの（`double_run.reproducible` が `true` でない、digest が一致しない、`runs` が 2 未満）。
  - `country` が `JP` でないもの。
  - `vintage_basis` が FRE の語彙（`as_released`・`latest_vintage`）に無いもの。
- `regime_determination` は finance-checker ADR-0060 の判定と同じ規則で決める。
  - `regime.status = unavailable` は `:unavailable` とする。
  - primary が null のときは `primary_indeterminate_reason` で決める。`insufficient_evaluated_archetypes` は `:unavailable`、`ambiguous_under_missing_dimensions` と `affinity_tie` は `:ambiguous`、reason も無いときは `:unavailable` とする。
  - `is_ambiguous = true` は `:ambiguous` とする（primary は持たない）。
  - それ以外は `:primary` とする。
- FRE の score の写し方は次のとおり。
  - affinity・share・confidence・dimension score・constraint pressure・quality confidence は observed context として写すだけで、magnitude の導出には使わない（#274、`H-04`）。
  - FRE が `null` を返した archetype と dimension は、0 で埋めずにキーごと欠く。
  - `dominant_drivers` は FRE に対応するフィールドが無いので空にする。DME は driver を選ばない。
- 実装は `japan_fiscal_fre_context_from_acceptance`（`src/scenarios/japan_fiscal_fre_acceptance.jl`）である。

### 4. scenario set 文書（`japan-fiscal-scenario-set/1.0.0`）

JSON Schema は [`schemas/japan-fiscal-scenario-set-v1.schema.json`](../../schemas/japan-fiscal-scenario-set-v1.schema.json)、decoder は `japan_fiscal_scenario_set_from_dict` である。

- **キー集合**: `schema_version`・`set_id`・`name`・`notes`・`assumption_source`・`scenarios[]`（`scenario_id`・`family`・`name`・`notes`・`assumptions[]`）・`cells[]`（`scenario_id`・`model`・`horizon`）で、どの階層も過不足を許さない。
- **assumption の表記**: scenario artifact の `assumptions[]` と同じ7フィールドである。schema の定義は scenario schema のものをそのまま写し、一致をテストで検査する。
- **FRE context を持たない**: observed context は batch コマンドが acceptance artifact から作り、すべての scenario に同じものを付ける。`japan_fiscal_assumption_set_hash` は FRE context を含まないので、検証時と実行時で同じ値になる。
- **fail closed**: 次のものを拒否する。
  - 未知のキー、同じキーが2回現れること（JSON parser によって勝つ値が異なるため）、未知の版。
  - scenario_id・cell・assumption_id・concept の重複。
  - 存在しない scenario を指す cell、どの cell からも参照されない scenario。
  - family に無い concept、unit・direction の不整合、`external_belief`。
  - 整数でない horizon、範囲外の horizon（1–200）、101 件以上の cell。
- **必須 assumption の欠落は文書の不正ではない**: その cell は `missing_required_assumption` の rejection になり、欠けた assumption を 0 で補わない（ADR 0025）。
- **case_id**: `<scenario_id>.<model の _ を - にしたもの>.h<horizon>` とする。bundle のファイル名にそのまま使える。

検証レポート（`japan-fiscal-scenario-set-report/1.0.0`、[`schemas/japan-fiscal-scenario-set-report-v1.schema.json`](../../schemas/japan-fiscal-scenario-set-report-v1.schema.json)）は RFC 8785 正準 JSON の1行である。内容は次のとおり。

- 文書のバイト列の `document_sha256`。
- scenario ごとの `assumption_set_hash`。
- cell ごとの予定（`result` か `rejection`、その `rejection_code`、関係する concept）。

予定は `japan_fiscal_run` と同じ判定関数 `japan_fiscal_preflight` で決めるので、レポートと実行結果は食い違わない。不正な文書ではレポートを書かず、stderr に理由を書いて exit 2 で終わる。

preset（DME が配布する既定の scenario set）は今回は作らない。`assumption_source = preset` は語彙として予約する。どの scenario set を実行するかは PAP の運用が決める。DME が既定値を配ると、その値が推奨値として読まれるおそれがある。

### 5. run の意味: 公開できれば exit 0

- **全 cell の実行**: すべての cell を実行し、result と rejection（`not_adopted`・`missing_required_assumption`・`conversion_not_implemented`）を bundle に入れる。一部または全部の cell が rejection でも、bundle を書いて公開できれば exit 0 とする。
- **exit 3**: `japan_fiscal_run` の例外（モデルの失敗）は exit 3 で、失敗の run manifest を書く（ADR 0026）。
- **case の tag**: artifact の内容から導出する（`japan_fiscal_handoff_derived_tags`）。load 時の整合検査と同じ規則なので、手で付けた tag と内容が食い違うことはない。
- **negative artifact**: cell の順で最初に適格な result から6種を作る。適格とは time path を持ち、必須概念を `applied` で持つことである。適格な cell が無ければ negative artifact は置かない（load は通る）。
- **generated_at**: run の開始時刻（`started_at`）とする。hash の対象外である。
- **公開前の検査**: publish する前に、書いた bundle を `load_japan_fiscal_handoff` で consumer と同じように読み直す。失敗すれば DME の不具合として exit 1 にする。
- **run manifest の artifacts**: bundle の全ファイルを `japan-fiscal-scenario-handoff/1.0.0` として列挙する。各ファイルの個別の契約は bundle の `index.json` が示す。順序は `index.json` を最後にし、その後に run manifest が続く。
- **上書きしない**: `<out>/japan-fiscal` が既にあれば入力エラーとする。
- **URI とホストのパスを含めない**: bundle は URI とホストのパスを含まない。テストで全ファイルを検査する。

## 見送りとした選択肢

| 選択肢 | 見送った理由 |
|---|---|
| artifact が宣言する `semantic_digest` をそのまま `snapshot_id` にする | DME が読んだフィールドと digest が同じ snapshot を指す保証が無い。書き換えられた snapshot を `exact` として通してしまう |
| FRE の Python パッケージや schema を DME に取り込む | FRE の schema の所有が DME に移る。必要なのは数個のフィールドと digest の規則だけである |
| snapshot 1.6.0 だけを受け付ける（PAP・finance-checker の現状に合わせる） | FRE main は 1.8.0 を出す。DME が読むフィールドは変わっていない。どの版を本番で使うかは PAP の pin が決める |
| 入力の読み込みを run の中で行い、入力エラーも失敗 manifest に残す | exit 2 は run ではない（既存コマンドの option 検証と同じ）。manifest schema の `exit_code` を広げる必要もない |
| cell ごとに run を分ける | bundle の FRE context・`generated_at`・契約の版を揃えられない。PAP が cell の数だけ task を管理することになる |
| 必須 assumption が欠けた scenario set を文書エラー（exit 2）にする | 欠落は scenario の性質であり、rejection として bundle に残すほうが consumer に情報が残る。0 で補うことは ADR 0025 で禁じている |

## 影響

- **PAP**:
  - 入力 key を `DME_INPUT_STORE` の root からの相対で渡す。
  - bundle は `runs/<run-id>/japan-fiscal/` の下に置かれる。
  - pin の `document_sha256`・`assumption_set_hash`・cell は `validate-scenario-set` のレポートから写せる。
  - DME は `assumption_source` に `fixture`・`analysis` も受け付ける。本番 run を `user`・`preset` に限るのは PAP の方針として PAP 側で検査する。
- **finance-checker**: bundle の scenario の `fre_context.snapshot_id` が `fre-snapshot:sha256:<semantic_digest>` の形になるので、ADR-0060 の `exact` を判定できる。PAP と finance-checker が現在受け付ける snapshot は 1.6.0 だけで、FRE main は 1.8.0 を出す。この差は DME ではなく PAP・finance-checker 側で揃える必要がある。
- **FRE**: snapshot schema の版を上げたときは、DME が読むフィールドの意味が変わっていないことを確かめてから `JAPAN_FISCAL_FRE_SNAPSHOT_SCHEMA_VERSIONS` に加える。digest の規則が変われば DME の再計算が一致せず、入力エラーとして検出される。
- **fixture**: `test/fixtures/japan_fiscal/fre_acceptance/` は synthetic である。FRE の架空 fixture（FY2100–FY2104）を FRE 自身のコードで評価した出力で、生成 commit を `MANIFEST.json` に記録した。`test/fixtures/japan_fiscal/scenario_set/example.json` も synthetic である。
- **検証**:
  - `test/test_japan_fiscal_batch.jl` は in-memory の S3 で input store と sink を検査する。
  - `scripts/verify_japan_fiscal_sink.sh` は versitygw（実際の S3 互換サーバー）で次を確かめる。input store からの読み込み、publish、取得し直した bundle の load、run id の再利用の拒否（exit 4）、存在しない key（exit 2）。

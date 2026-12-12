# FRE current acceptance artifact の fixture（Issue #316）

出典区分: **synthetic**（[ADR 0028](../../../../docs/adr/0028-public-repository-scope.md) §1）。

`dme japan-fiscal run` の入力になる fiscal-regime-engine（FRE）の current acceptance artifact
（`artifact_schema_version` 1.0.0）です。値はすべて架空で、実在の統計・FRE の本番出力ではありません。

- FRE 自身のコード（`run_current_acceptance()` と `write_current_acceptance_artifacts()`）で生成しました。
  EDP は `httpx.MockTransport` で置き換え、FRE の合成 fixture `fixtures/jp/baseline`（架空の FY2100–FY2104）を
  返しています。ネットワークにはアクセスしていません。
- そのため `semantic_digest` などの digest は FRE が計算した値です。DME の reader
  （`japan_fiscal_fre_context_from_acceptance`）はこれを snapshot から再計算して照合します。
- 生成元の FRE commit と各ファイルの SHA-256・digest は [`MANIFEST.json`](MANIFEST.json) にあります。

| ディレクトリ | 内容 |
|---|---|
| `primary-fy2103/` | 全系列を返した FY2103 の評価。regime は `ok`、primary は `FINANCIAL_REPRESSION` |
| `primary-fy2104/` | 全系列を返した FY2104 の評価。regime は `ok`、primary は `FISCAL_STRESS` |
| `unavailable-fy2103/` | 2 系列だけを返した FY2103 の評価。regime は `unavailable`（primary なし） |

## 再生成

FRE の作業ツリーに未コミットの変更があっても影響しないよう、記録したい commit を `git archive` で
展開してから実行します。

```bash
git -C <fre-checkout> archive <commit> | tar -x -C <fre-export>
<fre-checkout>/.venv/bin/python -I test/fixtures/japan_fiscal/fre_acceptance/generate_from_fre.py \
    --fre-root <fre-export> --fre-commit <commit> --out test/fixtures/japan_fiscal/fre_acceptance
```

FRE の snapshot schema の版が変わったら、`JAPAN_FISCAL_FRE_SNAPSHOT_SCHEMA_VERSIONS` に加える前に、DME が読む
フィールドの意味が変わっていないことを FRE の変更履歴で確認してください（ADR 0030）。

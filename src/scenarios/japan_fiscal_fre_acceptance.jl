# japan_fiscal_fre_acceptance.jl: fiscal-regime-engine（FRE）の current acceptance artifact から
# Japan Fiscal Scenario Lab の observed context（`JapanFiscalFREContext`）を作る reader（Issue #316）。
#
# FRE の `current-acceptance`（FRE ADR-0023）は live EDP を 1 回だけ読み、凍結した入力から 2 回評価して
# `artifact.json` を書く。DME はこの artifact から `JapanFiscalFREContext` を作るのに必要なフィールドだけを
# 読み、FRE の schema は所有しない。設計方針（ADR 0030）:
#
#   - 受け付ける版を明示する。acceptance artifact は `JAPAN_FISCAL_FRE_ACCEPTANCE_ARTIFACT_VERSIONS`、
#     snapshot は `JAPAN_FISCAL_FRE_SNAPSHOT_SCHEMA_VERSIONS`。それ以外は入力エラー（`ArgumentError`）。
#   - `snapshot_id` は `fre-snapshot:sha256:<semantic_digest>`（finance-checker ADR-0060 の `exact` の条件）。
#     `semantic_digest` は artifact が宣言する値をそのまま写さず、FRE と同じ規則（Python の
#     `json.dumps(sort_keys=True, ensure_ascii=False, separators=(",", ":"))` の SHA-256）で snapshot から
#     再計算し、宣言値と一致することを確かめる。DME が読んだフィールドと identity が同じ snapshot を
#     指すことを保証するためである。
#   - 二重実行が再現していない artifact（`double_run.reproducible = false`、digest の不一致）は受け付けない。
#   - FRE の score（affinity・share・confidence・dimension score・constraint pressure・quality confidence）は
#     observed context として写すだけで、shock magnitude の導出には使わない（#274、`H-04`）。この
#     ファイルに magnitude を返す関数は無く、`JapanFiscalScenarioAssumption` を作る経路も無い。
#   - 評価されなかった archetype・dimension は 0 で埋めずにキーごと欠く（FRE が `null` を返す値）。
#
# 依存: scenarios/japan_fiscal_scenario_schema.jl（JapanFiscalFREContext）・artifacts/json_io.jl。
#
# 設計契約: docs/adr/0030-japan-fiscal-batch-command.md

"受け付ける FRE current acceptance artifact の `artifact_schema_version`（FRE ADR-0023）。"
const JAPAN_FISCAL_FRE_ACCEPTANCE_ARTIFACT_VERSIONS = ("1.0.0",)

"""
受け付ける FRE snapshot の `versions.schema_version`。DME が読むフィールド（regime・dimensions・
constraint pressure・quality・versions・as_of・vintage_basis）の構造と意味は 1.6.0–1.8.0 で変わらない
（1.7.0 は参考指標 `interest_to_gdp`、1.8.0 は `metrics[]` の基準期の追加。FRE `contract.py` の変更履歴）。
"""
const JAPAN_FISCAL_FRE_SNAPSHOT_SCHEMA_VERSIONS = ("1.6.0", "1.7.0", "1.8.0")

"`JapanFiscalFREContext.snapshot_id` の接頭辞（`fre-snapshot:sha256:<semantic_digest>`。finance-checker ADR-0060）。"
const JAPAN_FISCAL_FRE_SNAPSHOT_ID_PREFIX = "fre-snapshot:sha256:"

const _JF_FRE_VINTAGE_BASES = ("as_released", "latest_vintage")
const _JF_FRE_REGIME_STATUSES = ("ok", "degraded", "unavailable")
"FRE の `primary_indeterminate_reason` => DME の `regime_determination`（primary が決まらない場合）。"
const _JF_FRE_INDETERMINATE_DETERMINATION = Dict(
    "insufficient_evaluated_archetypes" => :unavailable,
    "ambiguous_under_missing_dimensions" => :ambiguous,
    "affinity_tie" => :ambiguous,
)
const _JF_HEX64 = r"^[0-9a-f]{64}$"

# ===========================================================================
# FRE の semantic_digest（Python json.dumps と同じ規則での正準化）
# ===========================================================================

"""
    _jf_python_float_repr(x::Float64) -> String

Python の `float.__repr__`（`json.dumps` が float に使う表記）と同じ文字列。桁は最短の往復表現
（Julia の `repr` と同じ桁）で、指数表記にするのは小数点位置 `decpt`（値 = 0.d₁d₂… × 10^decpt）が
`decpt <= -4` または `decpt > 16` のとき（CPython `format_float_short` の `'r'` モード）。
"""
function _jf_python_float_repr(x::Float64)::String
    isfinite(x) || throw(ArgumentError("FRE snapshot に有限でない数値があります: $(x)"))
    x == 0 && return signbit(x) ? "-0.0" : "0.0"
    s = repr(x)
    negative = startswith(s, "-")
    negative && (s = s[2:end])
    mantissa, exponent = occursin('e', s) ? split(s, 'e') : (s, "0")
    integer_part, fraction_part =
        occursin('.', mantissa) ? split(mantissa, '.') : (mantissa, "")
    digits = integer_part * fraction_part
    decpt = length(integer_part) + parse(Int, exponent)
    leading = length(digits) - length(lstrip(digits, '0'))
    digits = rstrip(digits[(leading + 1):end], '0')
    decpt -= leading
    n = length(digits)
    body = if decpt <= -4 || decpt > 16
        e = decpt - 1
        (n == 1 ? digits : digits[1:1] * "." * digits[2:end]) *
        "e" *
        (e < 0 ? "-" : "+") *
        lpad(string(abs(e)), 2, '0')
    elseif decpt <= 0
        "0." * "0"^(-decpt) * digits
    elseif decpt >= n
        digits * "0"^(decpt - n) * ".0"
    else
        digits[1:decpt] * "." * digits[(decpt + 1):end]
    end
    return negative ? "-" * body : body
end

function _jf_python_json_string!(io::IO, s::AbstractString)
    print(io, '"')
    for c in s
        if c == '"'
            print(io, "\\\"")
        elseif c == '\\'
            print(io, "\\\\")
        elseif c == '\n'
            print(io, "\\n")
        elseif c == '\r'
            print(io, "\\r")
        elseif c == '\t'
            print(io, "\\t")
        elseif c == '\b'
            print(io, "\\b")
        elseif c == '\f'
            print(io, "\\f")
        elseif c < ' '
            print(io, "\\u", string(UInt32(c); base = 16, pad = 4))
        else
            print(io, c)
        end
    end
    print(io, '"')
    return nothing
end

"""
`json.dumps(x, sort_keys=True, ensure_ascii=False, separators=(",", ":"))`（Python）と同じバイト列を
書く。`x` は JSON を読んだ値（`Dict{String,Any}`・`Vector{Any}`・`String`・`Int`・`Float64`・
`Bool`・`nothing`）。整数と浮動小数点数は JSON 上の表記どおり区別される（`1` と `1.0`）。
"""
function _jf_python_json!(io::IO, x)
    if x === nothing
        print(io, "null")
    elseif x isa Bool
        print(io, x ? "true" : "false")
    elseif x isa Integer
        print(io, string(x))
    elseif x isa AbstractFloat
        print(io, _jf_python_float_repr(Float64(x)))
    elseif x isa AbstractString
        _jf_python_json_string!(io, x)
    elseif x isa AbstractVector
        print(io, '[')
        for (i, v) in enumerate(x)
            i > 1 && print(io, ',')
            _jf_python_json!(io, v)
        end
        print(io, ']')
    elseif x isa AbstractDict
        print(io, '{')
        # Python は str を code point 順に並べる。Julia の String 比較（UTF-8 のバイト順）と同じ順序。
        for (i, k) in enumerate(sort!([String(k) for k in keys(x)]))
            i > 1 && print(io, ',')
            _jf_python_json_string!(io, k)
            print(io, ':')
            _jf_python_json!(io, x[k])
        end
        print(io, '}')
    else
        throw(ArgumentError("FRE snapshot に JSON でない値があります: $(typeof(x))"))
    end
    return nothing
end

"""
    japan_fiscal_fre_semantic_digest(snapshot::AbstractDict) -> String

FRE の `semantic_digest`（`fiscal_regime.domain.acceptance.semantic_digest`）を snapshot の JSON から
再計算する（64 桁の小文字 16 進）。FRE は `FiscalRegimeSnapshot.model_dump(mode="json")` を
`json.dumps(sort_keys=True, ensure_ascii=False, separators=(",", ":"))` で正準化して SHA-256 を取る。
`snapshot` は FRE の artifact を読んだ値（`json_read_strict` の出力）を渡す。
"""
function japan_fiscal_fre_semantic_digest(snapshot::AbstractDict)::String
    io = IOBuffer()
    _jf_python_json!(io, snapshot)
    return bytes2hex(SHA.sha256(take!(io)))
end

# ===========================================================================
# reader
# ===========================================================================

function _jf_fre_field(d, key::AbstractString, label::AbstractString)
    d isa AbstractDict || throw(
        ArgumentError(
            "FRE acceptance artifact: $(label) は object でなければなりません（DME が読むフィールド）",
        ),
    )
    haskey(d, key) || throw(
        ArgumentError(
            "FRE acceptance artifact: $(label).$(key) がありません（DME が読むフィールド）",
        ),
    )
    return d[key]
end

function _jf_fre_string(d, key, label)::String
    v = _jf_fre_field(d, key, label)
    (v isa AbstractString && !isempty(v)) || throw(
        ArgumentError(
            "FRE acceptance artifact: $(label).$(key) は空でない文字列でなければなりません",
        ),
    )
    return String(v)
end

function _jf_fre_optional_number(d, key, label)::Union{Float64, Nothing}
    v = _jf_fre_field(d, key, label)
    v === nothing && return nothing
    (v isa Real && !(v isa Bool) && isfinite(v)) || throw(
        ArgumentError(
            "FRE acceptance artifact: $(label).$(key) は有限の数値か null でなければなりません",
        ),
    )
    return Float64(v)
end

function _jf_fre_list(d, key, label)::Vector{Any}
    v = _jf_fre_field(d, key, label)
    v isa AbstractVector || throw(
        ArgumentError(
            "FRE acceptance artifact: $(label).$(key) は配列でなければなりません",
        ),
    )
    return collect(Any, v)
end

function _jf_fre_check_version(version::String, accepted, label::AbstractString)
    version in accepted || throw(
        ArgumentError(
            "FRE acceptance artifact: 未対応の $(label) です（受け付ける版: $(join(accepted, ", "))、" *
            "実値: $(version)）。DME が読むフィールドの意味を確認してから受け付ける版を追加する。",
        ),
    )
    return nothing
end

"FRE の regime から DME の `regime_determination`・`primary_regime` を決める（ADR 0030 の対応表）。"
function _jf_fre_determination(regime::AbstractDict)
    status = _jf_fre_string(regime, "status", "snapshot.regime")
    status in _JF_FRE_REGIME_STATUSES || throw(
        ArgumentError(
            "FRE acceptance artifact: 未知の snapshot.regime.status です: $(status)",
        ),
    )
    primary = _jf_fre_field(regime, "primary", "snapshot.regime")
    primary === nothing ||
        (primary isa AbstractString && !isempty(primary)) ||
        throw(
            ArgumentError(
                "FRE acceptance artifact: snapshot.regime.primary は文字列か null でなければなりません",
            ),
        )
    is_ambiguous = _jf_fre_field(regime, "is_ambiguous", "snapshot.regime")
    is_ambiguous isa Bool || throw(
        ArgumentError(
            "FRE acceptance artifact: snapshot.regime.is_ambiguous は真偽値でなければなりません",
        ),
    )
    reason = _jf_fre_field(regime, "primary_indeterminate_reason", "snapshot.regime")
    reason === nothing ||
        haskey(_JF_FRE_INDETERMINATE_DETERMINATION, reason) ||
        throw(
            ArgumentError(
                "FRE acceptance artifact: 未知の snapshot.regime.primary_indeterminate_reason です: $(reason)",
            ),
        )

    if status == "unavailable"
        primary === nothing || throw(
            ArgumentError(
                "FRE acceptance artifact: regime.status=unavailable なのに regime.primary があります",
            ),
        )
        return (:unavailable, nothing)
    elseif primary === nothing
        is_ambiguous && throw(
            ArgumentError(
                "FRE acceptance artifact: regime.is_ambiguous=true なのに regime.primary がありません",
            ),
        )
        reason === nothing && return (:unavailable, nothing)
        return (_JF_FRE_INDETERMINATE_DETERMINATION[reason], nothing)
    elseif is_ambiguous
        return (:ambiguous, nothing)
    end
    return (:primary, String(primary))
end

"`entries` の `key_field` => `value_field` のうち、値が null でないものだけを集める（0 で埋めない）。"
function _jf_fre_scores(entries::Vector{Any}, key_field, value_field, label)
    out = Dict{String, Float64}()
    for (i, e) in enumerate(entries)
        k = _jf_fre_string(e, key_field, "$(label)[$(i)]")
        haskey(out, k) && throw(
            ArgumentError("FRE acceptance artifact: $(label) の $(k) が重複しています"),
        )
        v = _jf_fre_optional_number(e, value_field, "$(label)[$(i)]")
        v === nothing || (out[k] = v)
    end
    return out
end

"""
    japan_fiscal_fre_context_from_acceptance(doc::AbstractDict) -> JapanFiscalFREContext

FRE current acceptance artifact（`artifact.json` を `json_read_strict` で読んだ値）から observed context を
作る。入力の不正はすべて `ArgumentError`（CLI では終了コード 2）:

- `artifact_schema_version` が `JAPAN_FISCAL_FRE_ACCEPTANCE_ARTIFACT_VERSIONS`、`snapshot.versions.schema_version`
  が `JAPAN_FISCAL_FRE_SNAPSHOT_SCHEMA_VERSIONS` に無い
- `double_run.reproducible` が `true` でない、`semantic_digests` / `regime_digests` が `runs` 件の同一値でない
- snapshot から再計算した `semantic_digest` が `double_run.semantic_digests` と一致しない
- `snapshot.country` が `JP` でない、`snapshot.vintage_basis` が FRE の語彙（`as_released` / `latest_vintage`）に無い
- DME が読むフィールドの欠落・型の不一致・未知の regime 状態

対応（FRE snapshot → `JapanFiscalFREContext`）:

| フィールド | FRE |
|---|---|
| `snapshot_id` | `fre-snapshot:sha256:<semantic_digest>` |
| `as_of` / `vintage_basis` | `snapshot.as_of` / `snapshot.vintage_basis` |
| `regime_determination` / `primary_regime` | `snapshot.regime` の status・primary・is_ambiguous・primary_indeterminate_reason（ADR 0030） |
| `regime_affinity` / `regime_share` | `snapshot.regime.scores[]` の affinity / share（null の archetype は欠く） |
| `regime_confidence` | `snapshot.regime.confidence` |
| `dimension_score` | `snapshot.dimensions[]` の score（null の dimension は欠く） |
| `constraint_pressure` | `snapshot.constraint_pressure.pressure` |
| `data_quality_score` | `snapshot.quality.confidence` |
| `dominant_drivers` | 空（FRE に対応するフィールドが無く、DME は driver を選ばない） |
| `methodology_version` / `policy_version` | `snapshot.versions` |
"""
function japan_fiscal_fre_context_from_acceptance(doc::AbstractDict)::JapanFiscalFREContext
    _jf_fre_check_version(
        _jf_fre_string(doc, "artifact_schema_version", "\$"),
        JAPAN_FISCAL_FRE_ACCEPTANCE_ARTIFACT_VERSIONS,
        "artifact_schema_version",
    )
    snapshot = _jf_fre_field(doc, "snapshot", "\$")
    versions = _jf_fre_field(snapshot, "versions", "snapshot")
    snapshot_schema = _jf_fre_string(versions, "schema_version", "snapshot.versions")
    _jf_fre_check_version(
        snapshot_schema,
        JAPAN_FISCAL_FRE_SNAPSHOT_SCHEMA_VERSIONS,
        "snapshot.versions.schema_version",
    )

    double_run = _jf_fre_field(doc, "double_run", "\$")
    runs = _jf_fre_field(double_run, "runs", "double_run")
    (runs isa Integer && !(runs isa Bool) && runs >= 2) || throw(
        ArgumentError(
            "FRE acceptance artifact: double_run.runs は 2 以上の整数でなければなりません",
        ),
    )
    digests = Dict{String, Vector{String}}()
    for key in ("semantic_digests", "regime_digests")
        values_ = _jf_fre_list(double_run, key, "double_run")
        (
            length(values_) == runs &&
            all(v -> v isa AbstractString && occursin(_JF_HEX64, v), values_)
        ) || throw(
            ArgumentError(
                "FRE acceptance artifact: double_run.$(key) は runs 件の 64 桁 16 進でなければなりません",
            ),
        )
        digests[key] = String.(values_)
    end
    reproducible = _jf_fre_field(double_run, "reproducible", "double_run")
    (
        reproducible === true &&
        allequal(digests["semantic_digests"]) &&
        allequal(digests["regime_digests"])
    ) || throw(
        ArgumentError(
            "FRE acceptance artifact: 二重実行が再現していません（double_run.reproducible=" *
            "$(repr(reproducible))、または digest が一致しない）。非決定な snapshot は observed context にしない。",
        ),
    )
    declared = first(digests["semantic_digests"])
    snapshot isa AbstractDict || throw(
        ArgumentError("FRE acceptance artifact: snapshot は object でなければなりません"),
    )
    recomputed = japan_fiscal_fre_semantic_digest(snapshot)
    recomputed == declared || throw(
        ArgumentError(
            "FRE acceptance artifact: snapshot から再計算した semantic_digest が double_run の値と一致しません" *
            "（宣言: $(declared)、再計算: $(recomputed)）。snapshot が書き換えられたか、FRE の digest 規則が変わった。",
        ),
    )

    country = _jf_fre_string(snapshot, "country", "snapshot")
    country == "JP" || throw(
        ArgumentError(
            "FRE acceptance artifact: snapshot.country は JP でなければなりません（実値: $(country)）",
        ),
    )
    vintage_basis = _jf_fre_string(snapshot, "vintage_basis", "snapshot")
    vintage_basis in _JF_FRE_VINTAGE_BASES || throw(
        ArgumentError(
            "FRE acceptance artifact: 未知の snapshot.vintage_basis です（受け付ける値: " *
            "$(join(_JF_FRE_VINTAGE_BASES, ", "))、実値: $(vintage_basis)）",
        ),
    )
    as_of = try
        Date(_jf_fre_string(snapshot, "as_of", "snapshot"), dateformat"yyyy-mm-dd")
    catch error
        error isa ArgumentError &&
            occursin("FRE acceptance artifact", error.msg) &&
            rethrow()
        throw(
            ArgumentError(
                "FRE acceptance artifact: snapshot.as_of は YYYY-MM-DD でなければなりません",
            ),
        )
    end

    regime = _jf_fre_field(snapshot, "regime", "snapshot")
    determination, primary_regime = _jf_fre_determination(regime)
    scores = _jf_fre_list(regime, "scores", "snapshot.regime")
    pressure = _jf_fre_field(snapshot, "constraint_pressure", "snapshot")
    quality = _jf_fre_field(snapshot, "quality", "snapshot")

    return JapanFiscalFREContext(;
        snapshot_id = JAPAN_FISCAL_FRE_SNAPSHOT_ID_PREFIX * declared,
        as_of,
        vintage_basis,
        regime_determination = determination,
        primary_regime,
        regime_affinity = _jf_fre_scores(
            scores,
            "archetype",
            "affinity",
            "snapshot.regime.scores",
        ),
        regime_share = _jf_fre_scores(
            scores,
            "archetype",
            "share",
            "snapshot.regime.scores",
        ),
        regime_confidence = _jf_fre_optional_number(
            regime,
            "confidence",
            "snapshot.regime",
        ),
        dimension_score = _jf_fre_scores(
            _jf_fre_list(snapshot, "dimensions", "snapshot"),
            "dimension_id",
            "score",
            "snapshot.dimensions",
        ),
        constraint_pressure = _jf_fre_optional_number(
            pressure,
            "pressure",
            "snapshot.constraint_pressure",
        ),
        dominant_drivers = String[],
        data_quality_score = _jf_fre_optional_number(
            quality,
            "confidence",
            "snapshot.quality",
        ),
        methodology_version = _jf_fre_string(
            versions,
            "methodology_version",
            "snapshot.versions",
        ),
        policy_version = _jf_fre_string(versions, "policy_version", "snapshot.versions"),
        notes = "FRE current acceptance artifact $(doc["artifact_schema_version"])（snapshot " *
                "schema $(snapshot_schema)、regime.status=$(regime["status"])）から DME が読んだ observed " *
                "context。shock magnitude の導出には使わない。",
    )
end

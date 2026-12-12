# japan_fiscal_scenario_set.jl: Japan Fiscal Scenario Lab の scenario set 文書（Issue #317）と、
# batch コマンド（Issue #316）が実行する cell の組み立て。
#
# scenario set は、人がレビューした explicit Scenario Assumption の集合と、それを実行する cell
# （scenario × model × horizon）の一覧を 1 つの JSON 文書にまとめたもの。PAP はこの文書を保存して
# その SHA-256 を pin し、DME の batch コマンド（`dme japan-fiscal run`）へ渡す。PAP は assumption の
# 値を作らず、scenario family も選ばない。設計方針（ADR 0030）:
#
#   - 文書は `JAPAN_FISCAL_SCENARIO_SET_SCHEMA_VERSION` の 1 版だけを受け付け、未知のキー・同じキーの
#     重複・未知の版を拒否する（fail closed）。JSON Schema は `schemas/japan-fiscal-scenario-set-v1.schema.json`。
#   - assumption の表記は scenario artifact（#275）の `assumptions[]` と同じ 7 フィールドで、
#     `japan_fiscal_assumption_from_dict` で decode する（unit・direction と concept・magnitude の不一致、
#     `magnitude_source = external_belief` の拒否は #275 と同じ）。
#   - scenario set は FRE context を持たない。observed context は batch コマンドが FRE の acceptance
#     artifact から作り、全 scenario に同じものを付ける（`japan_fiscal_scenario_set_with_fre_context`）。
#     `japan_fiscal_assumption_set_hash` は FRE context を含まないので、検証時と実行時で同じ値になる。
#   - 必須の assumption が欠けた cell は文書の不正ではない。検証は `japan_fiscal_preflight`（`japan_fiscal_run`
#     と同じ判定）でその cell が `missing_required_assumption` の rejection になることを報告し、0 で補わない。
#
# 依存: scenarios/japan_fiscal_scenario_schema.jl（scenario・assumption の型と decode）・
# scenarios/japan_fiscal_result.jl（japan_fiscal_preflight）・scenarios/japan_fiscal_handoff.jl
# （JapanFiscalHandoffCase・契約 version）・artifacts/json_io.jl（json_read_strict）。
#
# 設計契約: docs/adr/0030-japan-fiscal-batch-command.md

"scenario set 文書の契約 version。"
const JAPAN_FISCAL_SCENARIO_SET_SCHEMA_VERSION = "japan-fiscal-scenario-set/1.0.0"

"scenario set 文書の JSON Schema（DME 所有。リポジトリルートからの相対パス）。"
const JAPAN_FISCAL_SCENARIO_SET_JSON_SCHEMA = "schemas/japan-fiscal-scenario-set-v1.schema.json"

"scenario set の検証レポート（`dme japan-fiscal validate-scenario-set` の出力）の契約 version。"
const JAPAN_FISCAL_SCENARIO_SET_REPORT_SCHEMA_VERSION = "japan-fiscal-scenario-set-report/1.0.0"

"scenario set の検証レポートの JSON Schema（DME 所有）。"
const JAPAN_FISCAL_SCENARIO_SET_REPORT_JSON_SCHEMA = "schemas/japan-fiscal-scenario-set-report-v1.schema.json"

"1 つの scenario set が持てる cell の上限（batch の計算量を文書の段階で抑える）。"
const JAPAN_FISCAL_SCENARIO_SET_MAX_CELLS = 100

"cell の horizon の上限（期）。"
const JAPAN_FISCAL_SCENARIO_SET_MAX_HORIZON = 200

"`set_id`・`scenario_id` の形式（handoff bundle のファイル名と run manifest の path に使う）。"
const _JF_SET_ID_PATTERN = r"^[a-z][a-z0-9-]{0,63}$"

const _JF_SET_KEYS =
    ("schema_version", "set_id", "name", "notes", "assumption_source", "scenarios", "cells")
const _JF_SET_SCENARIO_KEYS = ("scenario_id", "family", "name", "notes", "assumptions")
const _JF_SET_CELL_KEYS = ("scenario_id", "model", "horizon")

"""
    JapanFiscalScenarioSetCell

scenario set の cell 1 件（scenario × model × horizon）。

## フィールド
- `scenario_id::String`
- `model::Symbol` : `JAPAN_FISCAL_CANDIDATE_MODELS`
- `horizon::Int` : 1 以上 `JAPAN_FISCAL_SCENARIO_SET_MAX_HORIZON` 以下
"""
struct JapanFiscalScenarioSetCell
    scenario_id::String
    model::Symbol
    horizon::Int
end

"""
    JapanFiscalScenarioSet

scenario set 文書を decode した値。`scenarios` の各 scenario は FRE context を持たない
（`fre_context === nothing`）。`provenance.assumption_source` は文書の `assumption_source`。

## フィールド
- `set_id::String` / `name::String` / `notes::String`
- `assumption_source::Symbol` : `JAPAN_FISCAL_ASSUMPTION_SOURCES`
- `scenarios::Vector{JapanFiscalScenario}` : 文書の順
- `cells::Vector{JapanFiscalScenarioSetCell}` : 文書の順（実行と handoff の順序）
"""
struct JapanFiscalScenarioSet
    set_id::String
    name::String
    notes::String
    assumption_source::Symbol
    scenarios::Vector{JapanFiscalScenario}
    cells::Vector{JapanFiscalScenarioSetCell}
end

function _jf_set_check_id(label::AbstractString, id::AbstractString)
    occursin(_JF_SET_ID_PATTERN, id) || throw(
        ArgumentError(
            "scenario set: $(label) は $(_JF_SET_ID_PATTERN.pattern) に一致しなければなりません（実値: $(repr(id))）",
        ),
    )
    return nothing
end

function _jf_set_list(v, label::AbstractString)
    v isa AbstractVector ||
        throw(ArgumentError("scenario set: $(label) は配列でなければなりません"))
    return v
end

"""
    japan_fiscal_scenario_set_from_dict(d) -> JapanFiscalScenarioSet

scenario set 文書（JSON を読んだ値）を fail closed で decode する。不正はすべて `ArgumentError`:
キー集合の過不足、`schema_version` の不一致、`set_id`・`scenario_id` の形式、scenario_id の重複、
scenario 内の assumption_id の重複、family・model・concept の語彙、assumption の unit・direction の
不整合、`magnitude_source = external_belief`、horizon が整数でない・範囲外、cell が無い・上限を超える、
同じ (scenario_id, model, horizon) の重複、存在しない scenario を指す cell、どの cell からも参照されない
scenario。
"""
function japan_fiscal_scenario_set_from_dict(d::AbstractDict)::JapanFiscalScenarioSet
    d isa AbstractDict || throw(
        ArgumentError("scenario set: 文書のトップレベルは object でなければなりません"),
    )
    _jf_check_keys("scenario set", d, _JF_SET_KEYS)
    version = _jf_as_string(d["schema_version"], "schema_version")
    version == JAPAN_FISCAL_SCENARIO_SET_SCHEMA_VERSION || throw(
        ArgumentError(
            "scenario set: 未対応の schema_version です（受理: $(JAPAN_FISCAL_SCENARIO_SET_SCHEMA_VERSION)、実値: $(version)）",
        ),
    )
    set_id = _jf_as_string(d["set_id"], "set_id")
    _jf_set_check_id("set_id", set_id)
    assumption_source = _jf_as_symbol(d["assumption_source"], "assumption_source")
    _jf_check(assumption_source, JAPAN_FISCAL_ASSUMPTION_SOURCES, "assumption_source")
    provenance = JapanFiscalScenarioProvenance(; assumption_source = assumption_source)

    scenario_entries = _jf_set_list(d["scenarios"], "scenarios")
    isempty(scenario_entries) && throw(ArgumentError("scenario set: scenarios が空です"))
    scenarios = JapanFiscalScenario[]
    for (i, s) in enumerate(scenario_entries)
        label = "scenarios[$(i)]"
        s isa AbstractDict ||
            throw(ArgumentError("scenario set: $(label) は object でなければなりません"))
        _jf_check_keys("scenario set $(label)", s, _JF_SET_SCENARIO_KEYS)
        scenario_id = _jf_as_string(s["scenario_id"], "$(label).scenario_id")
        _jf_set_check_id("$(label).scenario_id", scenario_id)
        any(x -> x.scenario_id == scenario_id, scenarios) && throw(
            ArgumentError("scenario set: scenario_id=$(scenario_id) が重複しています"),
        )
        assumptions = JapanFiscalScenarioAssumption[
            japan_fiscal_assumption_from_dict(a) for
            a in _jf_set_list(s["assumptions"], "$(label).assumptions")
        ]
        ids = [a.assumption_id for a in assumptions]
        length(unique(ids)) == length(ids) || throw(
            ArgumentError(
                "scenario set: scenario_id=$(scenario_id) の assumption_id が重複しています（assumption_set_hash は assumption_id 順で決まる）",
            ),
        )
        push!(
            scenarios,
            JapanFiscalScenario(;
                scenario_id = scenario_id,
                family = _jf_as_symbol(s["family"], "$(label).family"),
                name = _jf_as_string(s["name"], "$(label).name"),
                notes = _jf_as_string(s["notes"], "$(label).notes"),
                assumptions = assumptions,
                provenance = provenance,
            ),
        )
    end

    cell_entries = _jf_set_list(d["cells"], "cells")
    isempty(cell_entries) && throw(ArgumentError("scenario set: cells が空です"))
    length(cell_entries) <= JAPAN_FISCAL_SCENARIO_SET_MAX_CELLS || throw(
        ArgumentError(
            "scenario set: cells は $(JAPAN_FISCAL_SCENARIO_SET_MAX_CELLS) 件以下でなければなりません（実値: $(length(cell_entries))）",
        ),
    )
    cells = JapanFiscalScenarioSetCell[]
    for (i, c) in enumerate(cell_entries)
        label = "cells[$(i)]"
        c isa AbstractDict ||
            throw(ArgumentError("scenario set: $(label) は object でなければなりません"))
        _jf_check_keys("scenario set $(label)", c, _JF_SET_CELL_KEYS)
        scenario_id = _jf_as_string(c["scenario_id"], "$(label).scenario_id")
        any(s -> s.scenario_id == scenario_id, scenarios) || throw(
            ArgumentError(
                "scenario set: $(label) の scenario_id=$(scenario_id) が scenarios にありません",
            ),
        )
        model = _jf_as_symbol(c["model"], "$(label).model")
        _jf_check(model, JAPAN_FISCAL_CANDIDATE_MODELS, "$(label).model")
        horizon = c["horizon"]
        (horizon isa Integer && !(horizon isa Bool)) || throw(
            ArgumentError(
                "scenario set: $(label).horizon は整数でなければなりません（実値: $(repr(horizon))）",
            ),
        )
        1 <= horizon <= JAPAN_FISCAL_SCENARIO_SET_MAX_HORIZON || throw(
            ArgumentError(
                "scenario set: $(label).horizon は 1 以上 $(JAPAN_FISCAL_SCENARIO_SET_MAX_HORIZON) 以下でなければなりません（実値: $(horizon)）",
            ),
        )
        cell = JapanFiscalScenarioSetCell(scenario_id, model, Int(horizon))
        cell in cells && throw(
            ArgumentError(
                "scenario set: cell (scenario_id=$(scenario_id), model=$(model), horizon=$(horizon)) が重複しています",
            ),
        )
        push!(cells, cell)
    end
    unreferenced = [
        s.scenario_id for s in scenarios if !any(c -> c.scenario_id == s.scenario_id, cells)
    ]
    isempty(unreferenced) || throw(
        ArgumentError(
            "scenario set: どの cell からも参照されない scenario があります: $(unreferenced)",
        ),
    )

    return JapanFiscalScenarioSet(
        set_id,
        _jf_as_string(d["name"], "name"),
        _jf_as_string(d["notes"], "notes"),
        assumption_source,
        scenarios,
        cells,
    )
end

"""
    read_japan_fiscal_scenario_set(bytes_or_string) -> JapanFiscalScenarioSet

scenario set 文書を `json_read_strict`（同じキーの重複を拒否する）で読み、
`japan_fiscal_scenario_set_from_dict` で decode する。
"""
read_japan_fiscal_scenario_set(source::Union{AbstractString, AbstractVector{UInt8}}) =
    japan_fiscal_scenario_set_from_dict(_jf_set_require_object(json_read_strict(source)))

function _jf_set_require_object(x)
    x isa AbstractDict || throw(
        ArgumentError("scenario set: 文書のトップレベルは object でなければなりません"),
    )
    return x
end

"cell に対応する handoff case の ID（`<scenario_id>.<model の _ を - にしたもの>.h<horizon>`）。"
japan_fiscal_scenario_set_case_id(
    cell::JapanFiscalScenarioSetCell,
)::String = "$(cell.scenario_id).$(replace(String(cell.model), '_' => '-')).h$(cell.horizon)"

function _jf_set_scenario(set::JapanFiscalScenarioSet, scenario_id::AbstractString)
    return set.scenarios[findfirst(s -> s.scenario_id == scenario_id, set.scenarios)]
end

"""
    japan_fiscal_scenario_set_with_fre_context(set, fre_context) -> JapanFiscalScenarioSet

全 scenario に同じ observed context（`fre_context`。`nothing` も可）を付けた scenario set を返す。
assumption・provenance は変えないので `japan_fiscal_assumption_set_hash` は変わらない。
"""
function japan_fiscal_scenario_set_with_fre_context(
    set::JapanFiscalScenarioSet,
    fre_context::Union{JapanFiscalFREContext, Nothing},
)::JapanFiscalScenarioSet
    scenarios = JapanFiscalScenario[
        JapanFiscalScenario(;
            scenario_id = s.scenario_id,
            family = s.family,
            name = s.name,
            notes = s.notes,
            fre_context = fre_context,
            assumptions = s.assumptions,
            provenance = s.provenance,
        ) for s in set.scenarios
    ]
    return JapanFiscalScenarioSet(
        set.set_id,
        set.name,
        set.notes,
        set.assumption_source,
        scenarios,
        set.cells,
    )
end

"""
    japan_fiscal_scenario_set_cases(set) -> Vector{JapanFiscalHandoffCase}

cell を文書の順に handoff case へ変換する（case_id は `japan_fiscal_scenario_set_case_id`、tag は空。
batch コマンドは `build_japan_fiscal_handoff(...; derive_tags = true)` で内容から tag を付ける）。
"""
function japan_fiscal_scenario_set_cases(set::JapanFiscalScenarioSet)
    return JapanFiscalHandoffCase[
        JapanFiscalHandoffCase(;
            case_id = japan_fiscal_scenario_set_case_id(cell),
            purpose = "scenario set $(set.set_id) の cell（scenario $(cell.scenario_id) × model " *
                      "$(cell.model) × horizon $(cell.horizon)）",
            scenario = _jf_set_scenario(set, cell.scenario_id),
            model = cell.model,
            horizon = cell.horizon,
        ) for cell in set.cells
    ]
end

"""
    japan_fiscal_scenario_set_report(set; document_sha256) -> Dict{String,Any}

`dme japan-fiscal validate-scenario-set` が出力する検証レポート（`JAPAN_FISCAL_SCENARIO_SET_REPORT_SCHEMA_VERSION`）。
PAP はこの値を pin に写す。

- `document_sha256` : 文書のバイト列の SHA-256（`"sha256:<hex>"`。呼び出し側が計算して渡す）
- `scenarios[]` : `scenario_id`・`family`・`assumption_set_hash`（`japan_fiscal_run` が artifact に書く値と同じ）・
  explicit assumption の concept
- `cells[]` : `scenario_id`・`model`・`horizon`・`case_id`・その cell の artifact の種類（`result` / `rejection`）・
  `rejection_code`・`concepts`。`japan_fiscal_preflight`（`japan_fiscal_run` と同じ判定）で決め、モデルは実行しない
"""
function japan_fiscal_scenario_set_report(
    set::JapanFiscalScenarioSet;
    document_sha256::AbstractString,
)::Dict{String, Any}
    occursin(r"^sha256:[0-9a-f]{64}$", document_sha256) || throw(
        ArgumentError("document_sha256 は sha256:<64 桁の 16 進> でなければなりません"),
    )
    cells = Any[]
    for cell in set.cells
        preflight =
            japan_fiscal_preflight(cell.model, _jf_set_scenario(set, cell.scenario_id))
        push!(
            cells,
            Dict{String, Any}(
                "scenario_id" => cell.scenario_id,
                "model" => String(cell.model),
                "horizon" => cell.horizon,
                "case_id" => japan_fiscal_scenario_set_case_id(cell),
                "artifact_kind" =>
                    preflight.rejection_code === nothing ? "result" : "rejection",
                "rejection_code" =>
                    preflight.rejection_code === nothing ? nothing :
                    String(preflight.rejection_code),
                "concepts" => String.(preflight.concepts),
            ),
        )
    end
    return Dict{String, Any}(
        "report_schema_version" => JAPAN_FISCAL_SCENARIO_SET_REPORT_SCHEMA_VERSION,
        "status" => "valid",
        "scenario_set_schema_version" => JAPAN_FISCAL_SCENARIO_SET_SCHEMA_VERSION,
        "contract_versions" => _jf_handoff_contract_versions(),
        "set_id" => set.set_id,
        "assumption_source" => String(set.assumption_source),
        "document_sha256" => String(document_sha256),
        "scenarios" => Any[
            Dict{String, Any}(
                "scenario_id" => s.scenario_id,
                "family" => String(s.family),
                "assumption_set_hash" => japan_fiscal_assumption_set_hash(s),
                "explicit_assumption_concepts" =>
                    sort([String(a.concept) for a in s.assumptions]),
            ) for s in set.scenarios
        ],
        "cells" => cells,
    )
end

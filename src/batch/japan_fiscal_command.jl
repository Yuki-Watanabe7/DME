# `dme japan-fiscal`: the Japan fiscal scenario batch command (Issues #316, #317; ADR 0030).
#
#   dme japan-fiscal run --fre-artifact A --scenario-set S [--input-store URI]
#                        [--out DIR] [--run-id ID] [--artifact-sink URI]
#   dme japan-fiscal validate-scenario-set --scenario-set S [--input-store URI]
#
# `run` reads a fiscal-regime-engine current acceptance artifact (observed context
# only) and a scenario set (explicit assumptions and the cells to run), runs every
# cell with `japan_fiscal_run`, and writes the Japan fiscal handoff bundle
# (`japan-fiscal-scenario-handoff/1.0.0`) under `<out>/japan-fiscal/handoff/`, then
# `<out>/japan-fiscal/run-manifest.json`, then publishes both to the artifact sink
# (ADR 0026). A cell the models cannot represent, or one that lacks a required
# assumption, is a rejection artifact in the bundle, not a failure: the run exits 0
# whenever the bundle is published.
#
# Exit codes (docs/cli.md): 2 for an invalid input (missing file or object, an
# unsupported FRE version, a scenario set that violates its schema) detected before
# the run starts, so no manifest is written; 3 when a model fails; 4 for an
# artifact, sink or input store I/O failure.
#
# `validate-scenario-set` decodes a scenario set and prints its validation report
# (`japan-fiscal-scenario-set-report/1.0.0`) on stdout, without running a model.

const _DME_CLI_JAPAN_FISCAL_USAGE = """
Usage:
  dme japan-fiscal run --fre-artifact PATH --scenario-set PATH
                       [--input-store s3://BUCKET[/PREFIX]] [--out DIR]
                       [--run-id ID] [--artifact-sink URI]
  dme japan-fiscal validate-scenario-set --scenario-set PATH
                       [--input-store s3://BUCKET[/PREFIX]]

run
  Reads a fiscal-regime-engine current acceptance artifact (artifact schema
  1.0.0, snapshot schema 1.6.0, 1.7.0 or 1.8.0) as observed context and a scenario
  set (japan-fiscal-scenario-set/1.0.0), runs every cell, and writes the handoff
  bundle to OUT/japan-fiscal/handoff/ and the run manifest to
  OUT/japan-fiscal/run-manifest.json. OUT/japan-fiscal must not exist. Cells the
  models cannot represent and cells without a required assumption become
  rejection artifacts; the run still exits 0.

validate-scenario-set
  Prints the scenario set's validation report (japan-fiscal-scenario-set-report/1.0.0)
  as JSON on stdout: each scenario's assumption_set_hash and each cell's expected
  artifact kind and rejection code. No model is run and nothing is written.

Inputs:
  Without an input store, --fre-artifact and --scenario-set are local paths. With
  --input-store (or DME_INPUT_STORE), they are keys relative to the store root;
  DME_INPUT_STORE_ENDPOINT selects an S3-compatible endpoint.

Exit codes: 0 success (run: the bundle was written and, with a sink, published),
2 invalid input, 3 model failure, 4 artifact, sink or input store I/O failure.
"""

const _DME_JAPAN_FISCAL_BUNDLE_DIR = "japan-fiscal"
const _DME_JAPAN_FISCAL_HANDOFF_DIR = "japan-fiscal/handoff"

function _dme_japan_fiscal(
    args::Vector{String},
    stdout::IO,
    stderr::IO,
    env,
    transport,
)::Int
    if isempty(args) || args[1] in ("--help", "-h") || "--help" in args || "-h" in args
        print(stdout, _DME_CLI_JAPAN_FISCAL_USAGE)
        return 0
    end
    subcommand, rest = args[1], args[2:end]
    subcommand == "run" &&
        return _dme_japan_fiscal_run(rest, stdout, stderr, env, transport)
    subcommand == "validate-scenario-set" &&
        return _dme_japan_fiscal_validate(rest, stdout, stderr, env, transport)
    throw(
        _DmeCliUsageError(
            "unknown japan-fiscal subcommand: $subcommand (expected run or validate-scenario-set)",
        ),
    )
end

function _dme_require_option(options::Dict{String, String}, name::String)::String
    haskey(options, name) || throw(_DmeCliUsageError("option --$name is required"))
    return options[name]
end

"""Decode an input document; a malformed one is an input error (exit code 2)."""
function _dme_japan_fiscal_decode(decode, what::AbstractString)
    try
        return decode()
    catch error
        error isa ArgumentError || rethrow()
        throw(_DmeCliUsageError("invalid $what: $(sprint(showerror, error))"))
    end
end

function _dme_japan_fiscal_read_fre_context(document::_DmeInputDocument)
    return _dme_japan_fiscal_decode("FRE acceptance artifact") do
        parsed = json_read_strict(document.bytes)
        parsed isa AbstractDict ||
            throw(ArgumentError("the top level of the document must be a JSON object"))
        japan_fiscal_fre_context_from_acceptance(parsed)
    end
end

_dme_japan_fiscal_read_scenario_set(document::_DmeInputDocument) =
    _dme_japan_fiscal_decode("scenario set") do
        read_japan_fiscal_scenario_set(document.bytes)
    end

_dme_document_sha256(document::_DmeInputDocument)::String =
    "sha256:" * bytes2hex(sha256(document.bytes))

"""How the run manifest records an input: never a host path."""
_dme_input_manifest_entry(document::_DmeInputDocument) = Dict{String, Any}(
    "source" => document.source,
    "location" => document.location,
    "sha256" => _dme_document_sha256(document),
    "bytes" => length(document.bytes),
)

function _dme_japan_fiscal_validate(
    arguments::Vector{String},
    stdout::IO,
    stderr::IO,
    env,
    transport,
)::Int
    options = _dme_parse_options_indexed(arguments, Set(["scenario-set", "input-store"]))
    store = _dme_input_store(get(options, "input-store", nothing), env)
    document = _dme_read_input(
        store,
        _dme_require_option(options, "scenario-set"),
        Ref{Union{Nothing, _DmeAwsCredentials}}(nothing),
        env,
        transport,
    )
    scenario_set = _dme_japan_fiscal_read_scenario_set(document)
    report = japan_fiscal_scenario_set_report(
        scenario_set;
        document_sha256 = _dme_document_sha256(document),
    )
    write(stdout, canonical_json_bytes(report))
    println(stdout)
    return 0
end

function _dme_japan_fiscal_run(
    arguments::Vector{String},
    stdout::IO,
    stderr::IO,
    env,
    transport,
)::Int
    options = _dme_parse_options_indexed(
        arguments,
        Set([_DME_CLI_RUN_OPTIONS..., "fre-artifact", "scenario-set", "input-store"]),
    )
    fre_argument = _dme_require_option(options, "fre-artifact")
    set_argument = _dme_require_option(options, "scenario-set")

    # Every input problem is found before the run starts (exit code 2, no manifest).
    store = _dme_input_store(get(options, "input-store", nothing), env)
    _dme_artifact_sink(get(options, "artifact-sink", nothing), env)
    output_dir = _dme_output_dir(options, env)
    bundle_root = joinpath(output_dir, _DME_JAPAN_FISCAL_BUNDLE_DIR)
    ispath(bundle_root) && throw(
        _DmeCliUsageError(
            "$bundle_root already exists: a run never overwrites a bundle; choose an empty --out",
        ),
    )
    credentials = Ref{Union{Nothing, _DmeAwsCredentials}}(nothing)
    fre_document = _dme_read_input(store, fre_argument, credentials, env, transport)
    set_document = _dme_read_input(store, set_argument, credentials, env, transport)
    fre_context = _dme_japan_fiscal_read_fre_context(fre_document)
    scenario_set = japan_fiscal_scenario_set_with_fre_context(
        _dme_japan_fiscal_read_scenario_set(set_document),
        fre_context,
    )
    cases = japan_fiscal_scenario_set_cases(scenario_set)

    run = _dme_begin_run(options, env, transport, stderr)
    # The bundle's generated_at is the run's start (outside every hash).
    generated_at = DateTime(chop(run.started_at))
    command = Dict{String, Any}(
        "name" => "japan-fiscal",
        "model" => nothing,
        "arguments" => Dict{String, Any}(
            "fre-artifact" => _dme_input_manifest_entry(fre_document),
            "scenario-set" => _dme_input_manifest_entry(set_document),
        ),
    )

    files = Dict{String, Any}()
    manifest_path, published = _dme_execute_run(
        run,
        command,
        output_dir,
        _DME_JAPAN_FISCAL_BUNDLE_DIR,
        stderr,
        env,
        transport,
    ) do
        files = try
            build_japan_fiscal_handoff(
                cases;
                generated_at,
                negative_source_case_id = :auto,
                derive_tags = true,
            )
        catch error
            throw(
                _DmeCliModelError(
                    "Japan fiscal scenario run failed: $(sprint(showerror, error))",
                ),
            )
        end
        handoff_dir = joinpath(output_dir, _DME_JAPAN_FISCAL_HANDOFF_DIR)
        try
            _jf_write_handoff_files(handoff_dir, files)
        catch error
            throw(
                _DmeCliIOError(
                    "failed to write the handoff bundle to $handoff_dir: $(sprint(showerror, error))",
                ),
            )
        end
        # The bundle is published only if it loads the way a consumer loads it.
        load_japan_fiscal_handoff(handoff_dir)
        # index.json goes last among the artifacts; the run manifest follows it.
        paths = sort!([p for p in keys(files) if p != "index.json"])
        push!(paths, "index.json")
        return [
            _DmeRunArtifact(
                "$(_DME_JAPAN_FISCAL_HANDOFF_DIR)/$path",
                JAPAN_FISCAL_HANDOFF_SCHEMA_VERSION,
            ) for path in paths
        ]
    end

    index = files["index.json"]
    kinds = [files["artifacts/$(c["case_id"]).json"] for c in index["cases"]]
    rejection_codes =
        [k["rejection_code"] for k in kinds if k["artifact_kind"] == "rejection"]
    println(stdout, "dme japan-fiscal run: success")
    println(stdout, "  fre snapshot_id: ", fre_context.snapshot_id)
    println(stdout, "  fre regime_determination: ", fre_context.regime_determination)
    println(
        stdout,
        "  scenario set: ",
        scenario_set.set_id,
        " (",
        length(scenario_set.scenarios),
        " scenarios, ",
        length(cases),
        " cells)",
    )
    println(stdout, "  results: ", length(kinds) - length(rejection_codes))
    println(stdout, "  rejections: ", length(rejection_codes))
    for code in sort(unique(rejection_codes))
        println(stdout, "    ", code, ": ", count(==(code), rejection_codes))
    end
    println(
        stdout,
        "  handoff: ",
        joinpath(output_dir, _DME_JAPAN_FISCAL_HANDOFF_DIR, "index.json"),
    )
    _dme_print_run_summary(stdout, run, output_dir, manifest_path, published)
    return 0
end

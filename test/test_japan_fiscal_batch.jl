# Japan fiscal batch command (Issues #316, #317; ADR 0030).
#
#   - scenario set: the JSON Schema and the decoder accept the synthetic example and reject
#     invalid documents (the schema catches structure, the decoder also the semantic invariants);
#   - `validate-scenario-set`: the report passes its schema and its assumption_set_hash equals
#     the value `japan_fiscal_run` writes for the same document;
#   - FRE acceptance reader: the snapshot_id is `fre-snapshot:sha256:<semantic_digest>`, the digest
#     is recomputed the way FRE computes it (Python json.dumps), tampering and unsupported versions
#     are input errors;
#   - `run`: the bundle loads fail closed with its negative artifacts, has no URI or host path,
#     a missing required assumption is a rejection and the run still exits 0, and changing only the
#     FRE context leaves every result unchanged (ADR 0025 decision 12);
#   - input store and artifact sink through an in-memory S3 (signed GET, If-None-Match PUT, run id
#     reuse refused). The same paths are checked against a real S3-compatible server by
#     scripts/verify_japan_fiscal_sink.sh.
#
# The FRE acceptance artifacts under fixtures/japan_fiscal/fre_acceptance/ are synthetic (ADR 0028
# §1): FRE's own acceptance code ran against FRE's fictional FY2100–2104 fixture bundle.

using Test
using DME
using Dates

@isdefined(jf_schema_errors) ||
    include(joinpath(@__DIR__, "fixtures", "japan_fiscal", "json_schema_subset.jl"))

const _JFB_DIR = joinpath(@__DIR__, "fixtures", "japan_fiscal")
const _JFB_FRE_DIR = joinpath(_JFB_DIR, "fre_acceptance")
_jfb_fre_path(name) = joinpath(_JFB_FRE_DIR, name, "artifact.json")
const _JFB_SET_PATH = joinpath(_JFB_DIR, "scenario_set", "example.json")

_jfb_plain(text) = DME._jf_json_to_plain(DME.json_read(text isa Vector{UInt8} ? String(copy(text)) : text))
_jfb_read(path) = _jfb_plain(read(path, String))
_jfb_bytes(x) = canonical_json_bytes(x)

const _JFB_FRE_MANIFEST = _jfb_read(joinpath(_JFB_FRE_DIR, "MANIFEST.json"))
_jfb_fre_variant(name) = only(v for v in _JFB_FRE_MANIFEST["variants"] if v["name"] == name)

const _JFB_SET_SCHEMA = jf_load_schema("japan-fiscal-scenario-set-v1.schema.json")
const _JFB_REPORT_SCHEMA = jf_load_schema("japan-fiscal-scenario-set-report-v1.schema.json")
const _JFB_SCENARIO_SCHEMA = jf_load_schema("japan-fiscal-scenario-v1.schema.json")
const _JFB_RESULT_SCHEMA = jf_load_schema("japan-fiscal-scenario-result-v2.schema.json")
const _JFB_HANDOFF_SCHEMA = jf_load_schema("japan-fiscal-scenario-handoff-v1.schema.json")
const _JFB_MANIFEST_SCHEMA = jf_load_schema("dme-run-manifest-v1.schema.json")

"Run `dme` in-process: `(code, stdout, stderr)`."
function _jfb_main(args; env = Dict{String, String}(), transport = DME._dme_http_transport)
    out, err = IOBuffer(), IOBuffer()
    code = dme_main(args; stdout = out, stderr = err, env, transport)
    return (code, String(take!(out)), String(take!(err)))
end

_jfb_write_json(path, doc) = (open(io -> DME.json_pretty(io, doc), path, "w"); path)

function _jfb_error(f)
    try
        f()
    catch error
        return error
    end
    return nothing
end

"Every file of a written handoff bundle: relative path => bytes."
function _jfb_bundle_files(dir)
    files = Dict{String, Vector{UInt8}}()
    for (root, _, names) in walkdir(dir), name in names
        path = joinpath(root, name)
        files[replace(relpath(path, dir), '\\' => '/')] = read(path)
    end
    return files
end

"""
In-memory S3 for the input store and the artifact sink: GET returns a stored object
(404 `NoSuchKey` otherwise), PUT honors `If-None-Match: *` like S3. `status_for` maps a
key to a forced HTTP status.
"""
function _jfb_fake_s3(objects = Dict{String, Vector{UInt8}}(); status_for = Dict{String, Int}())
    calls = NamedTuple[]
    transport = function (method, url, headers, body; timeout = 30)
        header_dict = Dict(lowercase(k) => v for (k, v) in headers)
        bucket_key = replace(url, r"^https?://[^/]+/" => "")
        bucket, key = split(bucket_key, '/'; limit = 2)
        push!(calls, (; method, url, bucket, key, headers = header_dict))
        haskey(status_for, key) && return (
            status = status_for[key],
            body = Vector{UInt8}("<Error><Code>Forced</Code></Error>"),
        )
        object_key = "$bucket/$key"
        if method == "GET"
            haskey(objects, object_key) && return (status = 200, body = copy(objects[object_key]))
            return (status = 404, body = Vector{UInt8}("<Error><Code>NoSuchKey</Code></Error>"))
        elseif method == "PUT"
            if get(header_dict, "if-none-match", "") == "*" && haskey(objects, object_key)
                return (
                    status = 412,
                    body = Vector{UInt8}("<Error><Code>PreconditionFailed</Code></Error>"),
                )
            end
            objects[object_key] = copy(body)
            return (status = 200, body = UInt8[])
        end
        return (status = 405, body = UInt8[])
    end
    return (; transport, objects, calls)
end

# Path-style addressing (an S3-compatible endpoint) keeps the bucket in the URL path.
const _JFB_S3_ENV = Dict(
    "AWS_REGION" => "ap-northeast-1",
    "AWS_ACCESS_KEY_ID" => "AKIAJFBTESTKEY",
    "AWS_SECRET_ACCESS_KEY" => "jfb-test-secret",
    "DME_INPUT_STORE" => "s3://pap-fiscal-inputs/dme",
    "DME_INPUT_STORE_ENDPOINT" => "http://127.0.0.1:9999",
    "DME_ARTIFACT_SINK" => "s3://pap-fiscal-artifacts/dme",
    "DME_ARTIFACT_SINK_ENDPOINT" => "http://127.0.0.1:9999",
)

"The keys of a Dict that depend on the FRE context (everything else must not)."
const _JFB_FRE_DEPENDENT_KEYS = Set([
    "observed",
    "fre_context_identity",
    "scenario_content_hash",
    "result_content_hash",
    "rejection_content_hash",
    "generated_at",
])

@testset "Japan fiscal batch command (Issues #316, #317)" begin
    # ---- scenario set: schema and decoder --------------------------------------------------
    @testset "scenario set: the schema and the decoder accept the synthetic example" begin
        for schema in (_JFB_SET_SCHEMA, _JFB_REPORT_SCHEMA)
            @test isempty(jf_schema_unsupported_keywords(schema))
        end
        @test _JFB_SET_SCHEMA["x-contract-version"] == JAPAN_FISCAL_SCENARIO_SET_SCHEMA_VERSION
        @test _JFB_REPORT_SCHEMA["x-contract-version"] ==
              JAPAN_FISCAL_SCENARIO_SET_REPORT_SCHEMA_VERSION
        @test isfile(joinpath(JF_SCHEMA_DIR, "..", JAPAN_FISCAL_SCENARIO_SET_JSON_SCHEMA))
        @test isfile(joinpath(JF_SCHEMA_DIR, "..", JAPAN_FISCAL_SCENARIO_SET_REPORT_JSON_SCHEMA))
        # Shared definitions are copies of the scenario schema's: they cannot drift.
        for name in ("assumption", "family", "model", "assumptionConcept", "direction", "sha256")
            @test _jfb_bytes(_JFB_SET_SCHEMA["\$defs"][name]) ==
                  _jfb_bytes(_JFB_SCENARIO_SCHEMA["\$defs"][name])
        end
        for name in ("family", "model", "assumptionConcept", "sha256")
            @test _jfb_bytes(_JFB_REPORT_SCHEMA["\$defs"][name]) ==
                  _jfb_bytes(_JFB_SCENARIO_SCHEMA["\$defs"][name])
        end
        @test _JFB_SET_SCHEMA["\$defs"]["assumptionSource"]["enum"] ==
              String.(collect(JAPAN_FISCAL_ASSUMPTION_SOURCES))
        @test _JFB_SET_SCHEMA["properties"]["cells"]["maxItems"] ==
              JAPAN_FISCAL_SCENARIO_SET_MAX_CELLS
        @test _JFB_SET_SCHEMA["\$defs"]["cell"]["properties"]["horizon"]["maximum"] ==
              JAPAN_FISCAL_SCENARIO_SET_MAX_HORIZON
        @test _jfb_bytes(_JFB_REPORT_SCHEMA["properties"]["contract_versions"]) ==
              _jfb_bytes(_JFB_HANDOFF_SCHEMA["properties"]["contract_versions"])

        doc = _jfb_read(_JFB_SET_PATH)
        @test isempty(jf_schema_errors(_JFB_SET_SCHEMA, doc))
        set = read_japan_fiscal_scenario_set(read(_JFB_SET_PATH))
        @test set.set_id == "jf-synthetic-example"
        @test set.assumption_source === :fixture
        @test length(set.scenarios) == 4 && length(set.cells) == 8
        @test all(s -> s.fre_context === nothing, set.scenarios)
        @test all(s -> s.provenance.assumption_source === :fixture, set.scenarios)
        @test [japan_fiscal_scenario_set_case_id(c) for c in set.cells][1:3] == [
            "f2-consolidation.sim.h20",
            "f2-consolidation.islm.h12",
            "f2-consolidation.new-keynesian.h20",
        ]
        # Attaching an FRE context changes no assumption_set_hash.
        fre = japan_fiscal_fre_context_from_acceptance(_jfb_read(_jfb_fre_path("primary-fy2103")))
        with_fre = japan_fiscal_scenario_set_with_fre_context(set, fre)
        @test all(s -> s.fre_context === fre, with_fre.scenarios)
        @test [japan_fiscal_assumption_set_hash(s) for s in with_fre.scenarios] ==
              [japan_fiscal_assumption_set_hash(s) for s in set.scenarios]
        @test [c.case_id for c in japan_fiscal_scenario_set_cases(with_fre)] ==
              [japan_fiscal_scenario_set_case_id(c) for c in set.cells]
    end

    @testset "scenario set: invalid documents are rejected" begin
        base = _jfb_read(_JFB_SET_PATH)
        first_scenario(d) = d["scenarios"][1]
        first_assumption(d) = d["scenarios"][1]["assumptions"][1]
        # (label, mutation, whether the JSON Schema alone detects it)
        mutations = [
            ("unknown top-level key", d -> (d["extra"] = 1), true),
            ("missing cells", d -> delete!(d, "cells"), true),
            ("other schema_version", d -> (d["schema_version"] = "japan-fiscal-scenario-set/2.0.0"), true),
            ("set_id pattern", d -> (d["set_id"] = "Bad_Id"), true),
            ("unknown scenario key", d -> (first_scenario(d)["fre_context"] = nothing), true),
            ("unknown family", d -> (first_scenario(d)["family"] = "stagflation"), true),
            ("unknown model", d -> (d["cells"][1]["model"] = "dsge"), true),
            ("horizon 0", d -> (d["cells"][1]["horizon"] = 0), true),
            ("horizon above the cap", d -> (d["cells"][1]["horizon"] = 201), true),
            ("horizon not an integer", d -> (d["cells"][1]["horizon"] = 1.5), true),
            ("horizon as a string", d -> (d["cells"][1]["horizon"] = "20"), true),
            ("external_belief magnitude", d -> (first_assumption(d)["magnitude_source"] = "external_belief"), true),
            ("empty scenarios", d -> (d["scenarios"] = Any[]), true),
            ("empty cells", d -> (d["cells"] = Any[]), true),
            ("too many cells", d -> (d["cells"] = Any[Dict("scenario_id" => "f2-consolidation", "model" => "sim", "horizon" => h) for h in 1:101]), true),
            ("duplicate scenario_id", d -> push!(d["scenarios"], deepcopy(first_scenario(d))), false),
            ("duplicate cell", d -> push!(d["cells"], deepcopy(d["cells"][1])), false),
            ("cell of an unknown scenario", d -> (d["cells"][1]["scenario_id"] = "f9-unknown"), false),
            ("unreferenced scenario", d -> filter!(c -> c["scenario_id"] != "f5-funding-cost", d["cells"]), false),
            ("duplicate assumption_id", d -> (first_scenario(d)["assumptions"][2]["assumption_id"] = first_assumption(d)["assumption_id"]), false),
            ("duplicate concept", d -> (first_scenario(d)["assumptions"][2]["concept"] = first_assumption(d)["concept"]; first_scenario(d)["assumptions"][2]["unit"] = first_assumption(d)["unit"]), false),
            ("concept outside the family", d -> (first_assumption(d)["concept"] = "productivity_growth"; first_assumption(d)["unit"] = "%pt (annualized growth rate) または level index"), false),
            ("unit that does not match the concept", d -> (first_assumption(d)["unit"] = "bp"), false),
            ("direction that does not match the magnitude", d -> (first_assumption(d)["direction"] = "up"), false),
        ]
        mktempdir() do dir
            for (label, mutate!, schema_detects) in mutations
                d = deepcopy(base)
                mutate!(d)
                error = _jfb_error(() -> japan_fiscal_scenario_set_from_dict(d))
                @test error isa ArgumentError
                error isa ArgumentError || @info "accepted" label
                @test isempty(jf_schema_errors(_JFB_SET_SCHEMA, d)) == !schema_detects
                # The validation command reports the same document as invalid input.
                path = _jfb_write_json(joinpath(dir, "set.json"), d)
                code, out, err = _jfb_main(["japan-fiscal", "validate-scenario-set", "--scenario-set", path])
                @test code == 2
                @test isempty(out)
                @test occursin("invalid scenario set", err)
            end
            # A key that appears twice is rejected (JSON parsers disagree on which value wins).
            text = read(_JFB_SET_PATH, String)
            duplicated = replace(text, "\"set_id\": \"jf-synthetic-example\"," => "\"set_id\": \"jf-synthetic-example\",\n  \"set_id\": \"jf-other\","; count = 1)
            @test duplicated != text
            error = _jfb_error(() -> read_japan_fiscal_scenario_set(duplicated))
            @test error isa ArgumentError && occursin("set_id", error.msg)
            @test _jfb_error(() -> read_japan_fiscal_scenario_set("[]")) isa ArgumentError
            @test _jfb_error(() -> read_japan_fiscal_scenario_set("{not json")) isa ArgumentError
        end
    end

    # ---- validate-scenario-set ---------------------------------------------------------------
    @testset "validate-scenario-set: the report a PAP pin copies" begin
        code, out, err = _jfb_main(["japan-fiscal", "validate-scenario-set", "--scenario-set", _JFB_SET_PATH])
        @test code == 0
        @test isempty(err)
        report = _jfb_plain(out)
        @test isempty(jf_schema_errors(_JFB_REPORT_SCHEMA, report))
        # Canonical JSON on stdout (one line).
        @test out == String(canonical_json_bytes(report)) * "\n"
        @test report["document_sha256"] == "sha256:" * bytes2hex(DME.SHA.sha256(read(_JFB_SET_PATH)))
        @test report["assumption_source"] == "fixture"
        cells = Dict(c["case_id"] => c for c in report["cells"])
        @test cells["f2-spending-only.sim.h20"]["rejection_code"] == "missing_required_assumption"
        @test cells["f2-spending-only.sim.h20"]["concepts"] == ["tax"]
        @test cells["f2-consolidation.new-keynesian.h20"]["rejection_code"] == "not_adopted"
        @test cells["f3-repression.capex-credit-cycle.h20"]["rejection_code"] == "not_adopted"
        @test count(c -> c["artifact_kind"] == "result", report["cells"]) == 5
        @test [c["case_id"] for c in report["cells"]] ==
              [japan_fiscal_scenario_set_case_id(c) for c in read_japan_fiscal_scenario_set(read(_JFB_SET_PATH)).cells]

        # Invalid input: exit 2.
        @test _jfb_main(["japan-fiscal", "validate-scenario-set"])[1] == 2
        @test _jfb_main(["japan-fiscal", "validate-scenario-set", "--scenario-set", joinpath(_JFB_DIR, "no-such-file.json")])[1] == 2
        @test _jfb_main(["japan-fiscal", "validate-scenario-set", "--scenario-set", _JFB_SET_PATH, "--fre-artifact", "x"])[1] == 2
        @test _jfb_main(["japan-fiscal", "frobnicate"])[1] == 2
        code, out, _ = _jfb_main(["japan-fiscal", "--help"])
        @test code == 0 && occursin("validate-scenario-set", out)
        @test occursin("japan-fiscal", _jfb_main(["--help"])[2])
    end

    # ---- FRE acceptance reader ---------------------------------------------------------------
    @testset "FRE acceptance reader: identity, determination and version gate" begin
        expected = Dict(
            "primary-fy2103" => (:primary, "FINANCIAL_REPRESSION", Date(2103, 8, 31)),
            "primary-fy2104" => (:primary, "FISCAL_STRESS", Date(2104, 8, 31)),
            "unavailable-fy2103" => (:unavailable, nothing, Date(2103, 8, 31)),
        )
        for (name, (determination, primary, as_of)) in expected
            variant = _jfb_fre_variant(name)
            bytes = read(_jfb_fre_path(name))
            @test bytes2hex(DME.SHA.sha256(bytes)) == variant["sha256"]
            doc = DME.json_read_strict(bytes)
            @test japan_fiscal_fre_semantic_digest(doc["snapshot"]) == variant["semantic_digest"]
            ctx = japan_fiscal_fre_context_from_acceptance(doc)
            @test ctx.snapshot_id ==
                  JAPAN_FISCAL_FRE_SNAPSHOT_ID_PREFIX * variant["semantic_digest"]
            @test occursin(r"^fre-snapshot:sha256:[0-9a-f]{64}$", ctx.snapshot_id)
            @test ctx.regime_determination === determination
            @test ctx.primary_regime == primary
            @test ctx.as_of == as_of
            @test ctx.vintage_basis == doc["snapshot"]["vintage_basis"]
            @test ctx.dominant_drivers == String[]
            # Archetypes FRE did not evaluate are absent, never 0.
            for s in doc["snapshot"]["regime"]["scores"]
                @test haskey(ctx.regime_affinity, s["archetype"]) == (s["affinity"] !== nothing)
            end
        end

        # The digest follows Python's json.dumps(sort_keys=True, ensure_ascii=False,
        # separators=(",", ":")); the reference digest was computed with CPython.
        snapshot = Dict{String, Any}(
            "b" => Any[1, 2.5, nothing, true, false, -304000.0, 123456789012],
            "a" => "日本\"\\\n\t\u01\u1f/ ",
            "c" => Dict{String, Any}(
                "z" => 1e-7,
                "y" => 1e16,
                "x" => -0.0,
                "w" => 0.1,
                "v" => 1e22,
                "u" => 0.0001,
                "t" => 5e-324,
            ),
        )
        @test japan_fiscal_fre_semantic_digest(snapshot) ==
              "a496de2ba5944272f4f3a8dde1a9e33d27164206f3865c8856cbc0b952eee646"
        python_repr = [
            1e-5 => "1e-05",
            1.5e-5 => "1.5e-05",
            1e15 => "1000000000000000.0",
            1e16 => "1e+16",
            0.0001 => "0.0001",
            123456.0 => "123456.0",
            1.5e300 => "1.5e+300",
            5e-324 => "5e-324",
            0.1 + 0.2 => "0.30000000000000004",
            -304000.0 => "-304000.0",
            1e22 => "1e+22",
            9999999999999998.0 => "9999999999999998.0",
            -0.0 => "-0.0",
            1.7976931348623157e308 => "1.7976931348623157e+308",
            0.00012345 => "0.00012345",
            100.0 => "100.0",
        ]
        for (x, s) in python_repr
            @test DME._jf_python_float_repr(x) == s
        end

        base = DME.json_read_strict(read(_jfb_fre_path("primary-fy2103")))
        rejected = [
            ("artifact version", d -> (d["artifact_schema_version"] = "2.0.0"), "artifact_schema_version"),
            ("snapshot schema", d -> (d["snapshot"]["versions"]["schema_version"] = "1.5.0"), "schema_version"),
            ("not reproducible", d -> (d["double_run"]["reproducible"] = false), "reproducible"),
            ("digests differ", d -> (d["double_run"]["semantic_digests"][2] = "0"^64), "digest"),
            ("one run", d -> (d["double_run"]["runs"] = 1), "runs"),
            ("snapshot tampered", d -> (d["snapshot"]["regime"]["confidence"] = 0.5), "semantic_digest"),
            ("snapshot missing", d -> delete!(d, "snapshot"), "snapshot"),
        ]
        for (label, mutate!, fragment) in rejected
            d = deepcopy(base)
            mutate!(d)
            error = _jfb_error(() -> japan_fiscal_fre_context_from_acceptance(d))
            @test error isa ArgumentError && occursin(fragment, error.msg)
            error isa ArgumentError || @info "accepted" label
        end
    end

    # ---- run: local bundle -----------------------------------------------------------------
    @testset "run: the bundle, the manifest and the guardrails" begin
        mktempdir() do dir
            out = joinpath(dir, "out")
            code, stdout, stderr = _jfb_main([
                "japan-fiscal",
                "run",
                "--fre-artifact",
                _jfb_fre_path("primary-fy2103"),
                "--scenario-set",
                _JFB_SET_PATH,
                "--out",
                out,
                "--run-id",
                "jf-local-1",
            ])
            @test code == 0
            stderr == "" || @info "stderr" stderr
            @test occursin("missing_required_assumption: 1", stdout)
            @test occursin("not_adopted: 2", stdout)
            handoff_dir = joinpath(out, "japan-fiscal", "handoff")

            # The consumer-side load passes, including every negative artifact.
            bundle = load_japan_fiscal_handoff(handoff_dir)
            @test Set(keys(bundle.negative_errors)) ==
                  Set(String.(JAPAN_FISCAL_HANDOFF_NEGATIVE_KINDS))
            @test length(bundle.artifacts) == 8
            index = bundle.index

            files = _jfb_bundle_files(handoff_dir)
            for (rel, bytes) in files
                d = _jfb_plain(bytes)
                errs = if startswith(rel, "artifacts/")
                    jf_schema_errors(_JFB_RESULT_SCHEMA, d)
                elseif startswith(rel, "scenarios/")
                    jf_schema_errors(_JFB_SCENARIO_SCHEMA, d)
                elseif rel == "index.json"
                    jf_schema_errors(_JFB_HANDOFF_SCHEMA, d)
                else
                    String[]
                end
                isempty(errs) || @info "schema violation" rel errs
                @test isempty(errs)
                # No URI and no host path anywhere in the bundle.
                text = String(copy(bytes))
                @test !occursin("://", text)
                @test !occursin(dir, text)
                @test !occursin(realpath(dir), text)
            end

            # The run manifest lists every bundle file, index.json last, and records the
            # inputs by digest without a host path.
            manifest_text = read(joinpath(out, "japan-fiscal", "run-manifest.json"), String)
            manifest = _jfb_plain(manifest_text)
            @test isempty(jf_schema_errors(_JFB_MANIFEST_SCHEMA, manifest))
            @test manifest["status"] == "succeeded" && manifest["exit_code"] == 0
            @test manifest["command"]["name"] == "japan-fiscal"
            @test manifest["command"]["model"] === nothing
            paths = [a["path"] for a in manifest["artifacts"]]
            @test Set(paths) == Set("japan-fiscal/handoff/$rel" for rel in keys(files))
            @test last(paths) == "japan-fiscal/handoff/index.json"
            @test all(a -> a["schema"] == JAPAN_FISCAL_HANDOFF_SCHEMA_VERSION, manifest["artifacts"])
            arguments = manifest["command"]["arguments"]
            @test arguments["fre-artifact"] == Dict(
                "source" => "filesystem",
                "location" => nothing,
                "sha256" => "sha256:" * _jfb_fre_variant("primary-fy2103")["sha256"],
                "bytes" => filesize(_jfb_fre_path("primary-fy2103")),
            )
            @test arguments["scenario-set"]["sha256"] ==
                  "sha256:" * bytes2hex(DME.SHA.sha256(read(_JFB_SET_PATH)))
            @test !occursin(dir, manifest_text)
            @test index["generated_at"] == manifest["started_at"]

            # snapshot_id: fre-snapshot:sha256:<FRE semantic_digest>.
            snapshot_id =
                JAPAN_FISCAL_FRE_SNAPSHOT_ID_PREFIX *
                _jfb_fre_variant("primary-fy2103")["semantic_digest"]
            for s in index["scenarios"]
                scenario = _jfb_plain(files["scenarios/$(s["scenario_id"]).json"])
                @test scenario["fre_context"]["snapshot_id"] == snapshot_id
                @test s["fre_regime_determination"] == "primary"
            end

            # A missing required assumption is a rejection (not 0) and the run still exited 0.
            missing_ = _jfb_plain(files["artifacts/f2-spending-only.sim.h20.json"])
            @test missing_["artifact_kind"] == "rejection"
            @test missing_["rejection_code"] == "missing_required_assumption"
            @test missing_["concepts"] == ["tax"]
            # No series and no applied input: the missing tax is not run as 0.
            @test !haskey(missing_, "applied_inputs") && !haskey(missing_, "model_implied")
            case = only(c for c in index["cases"] if c["case_id"] == "f2-spending-only.sim.h20")
            @test "missing_required_assumption" in case["tags"]
            @test "not_representable" in
                  only(c for c in index["cases"] if c["case_id"] == "f2-consolidation.new-keynesian.h20")["tags"]

            # The validator's report predicts every artifact and its assumption_set_hash.
            report = _jfb_plain(
                _jfb_main(["japan-fiscal", "validate-scenario-set", "--scenario-set", _JFB_SET_PATH])[2],
            )
            hashes = Dict(s["scenario_id"] => s["assumption_set_hash"] for s in report["scenarios"])
            for cell in report["cells"]
                artifact = _jfb_plain(files["artifacts/$(cell["case_id"]).json"])
                @test artifact["assumption_set_hash"] == hashes[cell["scenario_id"]]
                @test artifact["artifact_kind"] == cell["artifact_kind"]
                @test get(artifact, "rejection_code", nothing) == cell["rejection_code"]
            end
            for s in index["scenarios"]
                @test s["assumption_set_hash"] == hashes[s["scenario_id"]]
            end

            # A second run never overwrites the bundle: invalid input, nothing changes.
            code, _, err = _jfb_main([
                "japan-fiscal",
                "run",
                "--fre-artifact",
                _jfb_fre_path("primary-fy2103"),
                "--scenario-set",
                _JFB_SET_PATH,
                "--out",
                out,
            ])
            @test code == 2
            @test occursin("already exists", err)
            @test _jfb_bundle_files(handoff_dir) == files
        end
    end

    @testset "run: changing only the FRE context changes no result (ADR 0025 decision 12)" begin
        mktempdir() do dir
            runs = Dict{String, Dict{String, Vector{UInt8}}}()
            for name in ("primary-fy2103", "primary-fy2104", "unavailable-fy2103")
                out = joinpath(dir, name)
                code, _, _ = _jfb_main([
                    "japan-fiscal",
                    "run",
                    "--fre-artifact",
                    _jfb_fre_path(name),
                    "--scenario-set",
                    _JFB_SET_PATH,
                    "--out",
                    out,
                ])
                @test code == 0
                runs[name] = _jfb_bundle_files(joinpath(out, "japan-fiscal", "handoff"))
            end
            reference = runs["primary-fy2103"]
            artifact_paths = sort([p for p in keys(reference) if startswith(p, "artifacts/")])
            @test length(artifact_paths) == 8
            for name in ("primary-fy2104", "unavailable-fy2103"), path in artifact_paths
                a, b = _jfb_plain(reference[path]), _jfb_plain(runs[name][path])
                @test Set(keys(a)) == Set(keys(b))
                for key in keys(a)
                    key in _JFB_FRE_DEPENDENT_KEYS && continue
                    same = _jfb_bytes(a[key]) == _jfb_bytes(b[key])
                    same || @info "FRE-dependent field" name path key
                    @test same
                end
                @test a["fre_context_identity"] != b["fre_context_identity"]
            end
            # The unavailable snapshot is carried as unavailable, never as a regime.
            index = _jfb_plain(runs["unavailable-fy2103"]["index.json"])
            @test all(s -> s["fre_regime_determination"] == "unavailable", index["scenarios"])
            @test all(c -> "fre_unavailable" in c["tags"], index["cases"])
        end
    end

    @testset "run: a set whose cells are all rejections is still published (exit 0)" begin
        mktempdir() do dir
            d = _jfb_read(_JFB_SET_PATH)
            filter!(s -> s["scenario_id"] in ("f2-consolidation", "f2-spending-only"), d["scenarios"])
            d["cells"] = Any[
                Dict("scenario_id" => "f2-consolidation", "model" => "new_keynesian", "horizon" => 20),
                Dict("scenario_id" => "f2-spending-only", "model" => "sim", "horizon" => 20),
            ]
            set_path = _jfb_write_json(joinpath(dir, "set.json"), d)
            out = joinpath(dir, "out")
            code, stdout, _ = _jfb_main([
                "japan-fiscal",
                "run",
                "--fre-artifact",
                _jfb_fre_path("unavailable-fy2103"),
                "--scenario-set",
                set_path,
                "--out",
                out,
            ])
            @test code == 0
            @test occursin("results: 0", stdout)
            bundle = load_japan_fiscal_handoff(joinpath(out, "japan-fiscal", "handoff"))
            @test length(bundle.artifacts) == 2
            # No result to derive negative artifacts from: the bundle carries none.
            @test isempty(bundle.index["negative_artifacts"])
            manifest = _jfb_read(joinpath(out, "japan-fiscal", "run-manifest.json"))
            @test isempty(jf_schema_errors(_JFB_MANIFEST_SCHEMA, manifest))
            @test manifest["status"] == "succeeded"
        end
    end

    @testset "run: invalid input is exit code 2 and writes nothing" begin
        mktempdir() do dir
            fre = _jfb_fre_path("primary-fy2103")
            run_args(extra...) = ["japan-fiscal", "run", "--out", joinpath(dir, "out"), extra...]
            unsupported = DME.json_read_strict(read(fre))
            unsupported["artifact_schema_version"] = "9.0.0"
            unsupported_path = _jfb_write_json(joinpath(dir, "unsupported.json"), unsupported)
            cases = [
                run_args("--scenario-set", _JFB_SET_PATH),
                run_args("--fre-artifact", fre),
                run_args("--fre-artifact", joinpath(dir, "absent.json"), "--scenario-set", _JFB_SET_PATH),
                run_args("--fre-artifact", unsupported_path, "--scenario-set", _JFB_SET_PATH),
                # The documents swapped: each is rejected as the other kind.
                run_args("--fre-artifact", _JFB_SET_PATH, "--scenario-set", fre),
                run_args("--fre-artifact", fre, "--scenario-set", _JFB_SET_PATH, "--artifact-sink", "s3://Bad_Bucket"),
                run_args("--fre-artifact", fre, "--scenario-set", _JFB_SET_PATH, "--model", "sim"),
            ]
            for args in cases
                code, _, err = _jfb_main(args)
                @test code == 2
                code == 2 || @info "exit code" args code err
            end
            @test !ispath(joinpath(dir, "out"))
        end
    end

    # ---- input store and artifact sink -----------------------------------------------------
    @testset "input store and sink: signed GETs, publication and run id reuse" begin
        objects = Dict(
            "pap-fiscal-inputs/dme/fre/primary-fy2103.json" => read(_jfb_fre_path("primary-fy2103")),
            "pap-fiscal-inputs/dme/sets/example.json" => read(_JFB_SET_PATH),
        )
        fake = _jfb_fake_s3(objects)
        env = merge(_JFB_S3_ENV, Dict("DME_RUN_ID" => "jf-run-1"))
        store_args(out) = [
            "japan-fiscal",
            "run",
            "--fre-artifact",
            "fre/primary-fy2103.json",
            "--scenario-set",
            "sets/example.json",
            "--out",
            out,
        ]
        mktempdir() do dir
            out = joinpath(dir, "first")
            code, stdout, stderr = _jfb_main(store_args(out); env, transport = fake.transport)
            @test code == 0
            stderr == "" || @info "stderr" stderr
            gets = [c for c in fake.calls if c.method == "GET"]
            @test [(c.bucket, c.key) for c in gets] ==
                  [("pap-fiscal-inputs", "dme/fre/primary-fy2103.json"), ("pap-fiscal-inputs", "dme/sets/example.json")]
            for c in gets
                @test c.headers["x-amz-content-sha256"] == DME._DME_EMPTY_PAYLOAD_SHA256
                @test startswith(c.headers["authorization"], "AWS4-HMAC-SHA256 Credential=AKIAJFBTESTKEY/")
                @test startswith(c.url, "http://127.0.0.1:9999/pap-fiscal-inputs/")
            end

            puts = [c for c in fake.calls if c.method == "PUT"]
            manifest = _jfb_plain(read(joinpath(out, "japan-fiscal", "run-manifest.json")))
            prefix = "dme/runs/jf-run-1"
            @test [c.key for c in puts] == [
                ["$prefix/$(a["path"])" for a in manifest["artifacts"]]
                "$prefix/japan-fiscal/run-manifest.json"
            ]
            @test all(c -> c.bucket == "pap-fiscal-artifacts", puts)
            @test all(c -> c.headers["if-none-match"] == "*", puts)
            # The sink mirrors the local bundle byte for byte.
            for a in manifest["artifacts"]
                @test fake.objects["pap-fiscal-artifacts/$prefix/$(a["path"])"] ==
                      read(joinpath(out, a["path"]))
            end
            @test isempty(jf_schema_errors(_JFB_MANIFEST_SCHEMA, manifest))
            @test manifest["publication"] == Dict(
                "sink" => "s3",
                "location" => "s3://pap-fiscal-artifacts/$prefix/",
            )
            @test manifest["command"]["arguments"]["fre-artifact"]["source"] == "s3"
            @test manifest["command"]["arguments"]["fre-artifact"]["location"] ==
                  "s3://pap-fiscal-inputs/dme/fre/primary-fy2103.json"
            @test manifest["command"]["arguments"]["scenario-set"]["location"] ==
                  "s3://pap-fiscal-inputs/dme/sets/example.json"
            @test occursin("published: s3://pap-fiscal-artifacts/$prefix/", stdout)
            for secret in ("jfb-test-secret", "AKIAJFBTESTKEY")
                @test !occursin(secret, read(joinpath(out, "japan-fiscal", "run-manifest.json"), String))
            end

            # The same run id again: refused (exit 4), nothing overwritten.
            snapshot = deepcopy(fake.objects)
            code, _, err = _jfb_main(store_args(joinpath(dir, "second")); env, transport = fake.transport)
            @test code == 4
            @test occursin("refusing to overwrite", err)
            @test fake.objects == snapshot

            # The validator reads from the store too.
            code, report_text, _ = _jfb_main(
                ["japan-fiscal", "validate-scenario-set", "--scenario-set", "sets/example.json"];
                env,
                transport = fake.transport,
            )
            @test code == 0
            @test _jfb_plain(report_text)["document_sha256"] ==
                  "sha256:" * bytes2hex(DME.SHA.sha256(read(_JFB_SET_PATH)))
        end

        mktempdir() do dir
            # A missing object or a key outside the store root is invalid input (exit 2) and
            # nothing is published; an access error is an I/O error (exit 4).
            for (fre_key, expected) in (
                ("fre/absent.json", 2),
                ("/fre/primary-fy2103.json", 2),
                ("../fre/primary-fy2103.json", 2),
                ("s3://other/fre.json", 2),
                ("fre/forbidden.json", 4),
            )
                fake = _jfb_fake_s3(copy(objects); status_for = Dict("dme/fre/forbidden.json" => 403))
                args = store_args(joinpath(dir, "out-$(expected)-$(length(fake.calls))-$(hash(fre_key))"))
                args[4] = fre_key
                code, _, err = _jfb_main(args; env = merge(_JFB_S3_ENV, Dict("DME_RUN_ID" => "jf-run-x")), transport = fake.transport)
                @test code == expected
                code == expected || @info "exit code" fre_key code err
                @test !any(c -> c.method == "PUT", fake.calls)
            end
            # A malformed input store is invalid input before any request.
            fake = _jfb_fake_s3(copy(objects))
            code, _, _ = _jfb_main(
                store_args(joinpath(dir, "bad-store"));
                env = merge(_JFB_S3_ENV, Dict("DME_INPUT_STORE" => "gs://bucket")),
                transport = fake.transport,
            )
            @test code == 2
            @test isempty(fake.calls)
        end
    end
end

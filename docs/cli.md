# DME CLI and artifact-output contract

`dme` is the stable, non-interactive command boundary for an orchestrator. The
orchestrator selects a DME command and an output directory; it does not invoke a
repository example, provide Julia source code, or need to know Julia expressions.

The launcher is [`bin/dme`](../bin/dme). A package installation or container image
must place this launcher on `PATH` as `dme`; local development may invoke it with
`julia --project=. bin/dme`, but production jobs should invoke the installed
`dme` command directly.

## Commands and exit codes

```text
dme simulate solow [options] --out <dir> [--run-id <id>] [--artifact-sink <uri>]
dme quality-export --out <dir> [--run-id <id>] [--artifact-sink <uri>]
dme japan-fiscal run --fre-artifact <path|key> --scenario-set <path|key>
                     [--input-store <uri>] --out <dir> [--run-id <id>] [--artifact-sink <uri>]
dme japan-fiscal validate-scenario-set --scenario-set <path|key> [--input-store <uri>]
```

The currently supported simulation model is `solow`. It calls the existing public
`SolowModel` and `simulate` APIs; its equations are not reimplemented in the CLI.
`dme quality-export` creates the existing `julia-quality-export/v1` placeholder
using `QualityExport` and `save_quality_export`; it does not run tests.
`dme japan-fiscal` runs a Japan fiscal scenario set against a fiscal-regime-engine
acceptance artifact (below).

| Exit code | Meaning | Operator output |
|---:|---|---|
| `0` | Command completed; its artifact and run manifest were saved (and published, when a sink is configured). | Summary, artifact path, run id and manifest path on stdout. |
| `1` | Unexpected CLI failure. | Error summary on stderr. |
| `2` | Invalid command or input, including an invalid `--run-id` or artifact-sink configuration. Nothing is written. | Error summary on stderr. |
| `3` | Model execution failed. A failed run manifest is still written (and published). | Error summary on stderr. |
| `4` | Artifact directory, write, or artifact-sink publication failed, including a reused run id. | Error summary on stderr. |

The CLI never reads stdin or prompts for input. `dme --help` and command-specific
`--help` output are successful (`0`).

## Solow simulation

```bash
dme simulate solow --periods 120 --initial-capital 1.0 --out /var/lib/dme/artifacts
```

Options are `--periods`, `--initial-capital`, `--alpha`, `--savings-rate`,
`--depreciation-rate`, `--population-growth`, and `--technology-growth`. All have
documented defaults in `dme simulate solow --help`. Invalid values are input errors
(`2`).

The command atomically writes:

```text
<out>/simulation/solow/simulation.json
```

The JSON artifact has schema identifier `dme-simulation/v1` and contains:

- `model`: stable model id (`solow`), display name, and effective parameters;
- `run`: `baseline` scenario, requested period count, and initial capital;
- `variables`: the `k`, `y`, `c`, and `inv` time series;
- `generated_at`: UTC generation timestamp.

The destination filename is stable and is atomically replaced on a retry. Immutable
per-run retention is provided by the artifact sink (below), which never overwrites a
published run; alternatively an orchestrator can supply a distinct run-scoped `<out>`.

## Quality export

```bash
dme quality-export --out /var/lib/dme/artifacts
```

This atomically writes:

```text
<out>/quality/quality-export.json
```

It is the existing canonical `julia-quality-export/v1` format. The command only
records the reserved quality tools as `skipped`; use the quality-capture workflow
when measurements are required. Its `commit` is `DME_SOURCE_COMMIT` when set (the
batch image sets it, since the image has no git checkout), else the checkout's HEAD.

## Japan fiscal scenario

Added by [#316](https://github.com/Yuki-Watanabe7/DME/issues/316) and
[#317](https://github.com/Yuki-Watanabe7/DME/issues/317). The decisions are
[ADR 0030](adr/0030-japan-fiscal-batch-command.md).

```bash
dme japan-fiscal validate-scenario-set --scenario-set sets/example.json
dme japan-fiscal run --fre-artifact fre/artifact.json --scenario-set sets/example.json \
    --out /var/lib/dme/artifacts
```

**Inputs.**

- `--fre-artifact` is a fiscal-regime-engine current acceptance artifact. DME accepts
  `artifact_schema_version` `1.0.0` with snapshot schema `1.6.0`, `1.7.0` or `1.8.0`; any
  other version is invalid input (`2`). DME reads only the fields it needs for the
  observed context. It recomputes the snapshot's `semantic_digest` and refuses an
  artifact whose double run did not reproduce. The context's `snapshot_id` is
  `fre-snapshot:sha256:<semantic_digest>`. FRE scores are observed context only and
  never become a magnitude.
- `--scenario-set` is a `japan-fiscal-scenario-set/1.0.0` document
  ([schema](../schemas/japan-fiscal-scenario-set-v1.schema.json)). It holds the
  scenarios with their explicit assumptions, the `assumption_source`, and the cells
  (scenario, model, horizon; at most 100 cells, horizon 1–200). Unknown or duplicated
  keys are rejected.
- Without an input store, both are local paths. With `--input-store
  s3://<bucket>[/<prefix>]` (or `DME_INPUT_STORE`), both are keys relative to that root,
  read with a signed GET; `DME_INPUT_STORE_ENDPOINT` selects an S3-compatible server.
  Inputs larger than 16 MiB are refused.

**`validate-scenario-set`** prints one line of canonical JSON on stdout
(`japan-fiscal-scenario-set-report/1.0.0`,
[schema](../schemas/japan-fiscal-scenario-set-report-v1.schema.json)): the document's
`document_sha256`, each scenario's `assumption_set_hash` (the value `run` writes), and
for each cell its `case_id` and whether it will be a result or a rejection, with the
rejection code. It runs no model and writes nothing. An invalid document exits `2`
with the reason on stderr and nothing on stdout.

**`run`** runs every cell and writes:

```text
<out>/japan-fiscal/handoff/index.json          # japan-fiscal-scenario-handoff/1.0.0
<out>/japan-fiscal/handoff/{contracts,scenarios,artifacts,negative}/*.json
<out>/japan-fiscal/run-manifest.json
```

- A cell the model cannot represent (`not_adopted`), a cell without a required
  assumption (`missing_required_assumption`; the missing value is never taken as
  `0`), and a cell whose assumption has no conversion (`conversion_not_implemented`)
  are rejection artifacts in the bundle. The run still exits `0`.
- A model failure exits `3`.
- `<out>/japan-fiscal` must not exist; otherwise the run is refused (`2`).
- Before publication the bundle is reloaded the way a consumer loads it.
- The bundle contains no URI and no host path.
- The run manifest lists every bundle file, `index.json` last. Its `command.arguments`
  record each input as `{source, location, sha256, bytes}`: `location` is the
  `s3://` object for the input store and `null` for a local file.
- With a sink, the bundle is published to
  `<prefix>/runs/<run-id>/japan-fiscal/handoff/…` and the manifest to
  `<prefix>/runs/<run-id>/japan-fiscal/run-manifest.json`.

| Exit code | `dme japan-fiscal run` |
|---:|---|
| `0` | The bundle and manifest were written (and published), whether the cells are results or rejections. |
| `2` | Invalid input: a missing file or object, an unsupported FRE version, an FRE artifact that is not reproducible or whose snapshot does not match its digest, a scenario set that violates its schema, or an existing `<out>/japan-fiscal`. No manifest is written. |
| `3` | A model failed. A failed manifest is written (and published). |
| `4` | Writing the bundle, publishing it, or reading the input store failed (including a reused run id). |

## Run bundle: run manifest, run identity and artifact sink

Added by [#252](https://github.com/Yuki-Watanabe7/DME/issues/252) without changing the
paths above. The decision and the rejected alternatives are
[ADR 0026](adr/0026-batch-artifact-retention-and-image-publication.md).

**Run manifest.** After its artifact, each command writes `run-manifest.json` into the
same directory (`<out>/simulation/solow/run-manifest.json`,
`<out>/quality/run-manifest.json`, `<out>/japan-fiscal/run-manifest.json`). It is the last file of the run bundle and follows
[`schemas/dme-run-manifest-v1.schema.json`](../schemas/dme-run-manifest-v1.schema.json)
(`dme-run-manifest/v1`):

| Field | Content |
|---|---|
| `run_id`, `run_id_source` | Run identity and where it came from (below). |
| `status`, `exit_code`, `failure` | `succeeded` / `failed`, the CLI exit code, and for a failure only its category (`model_error`, `artifact_io_error`, `unexpected_error`). Error text stays on stderr. |
| `started_at`, `finished_at` | UTC timestamps. |
| `command` | Command name, model, and the effective option values (defaults included). `--out`, `--run-id`, `--artifact-sink` and `--input-store` are not recorded; `japan-fiscal` records its inputs by digest. |
| `source` | Repository, source commit (`DME_SOURCE_COMMIT` in the image, else `git rev-parse HEAD`), DME and Julia versions. |
| `image` | `DME_IMAGE_VERSION` and, on ECS, the image digest from the task metadata. |
| `execution` | `local` or `ecs`; on ECS the task ARN, cluster, task definition family/revision, container name, log group and log stream. |
| `publication` | `filesystem`, or `s3` with the run's `s3://…/runs/<run-id>/` location. |
| `artifacts` | Each artifact's path relative to `<out>`, schema, SHA-256 and size. Empty for a failed run. |

The manifest never contains a host path, a credential, or free-text error output.

**Run identity.** The first of these is used: `--run-id <id>`, `DME_RUN_ID`, the ECS task
id (from `ECS_CONTAINER_METADATA_URI_V4`), or a generated
`local-<UTC timestamp>-<suffix>`. An id must match `^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$`.

**Artifact sink.** `--artifact-sink s3://<bucket>[/<prefix>]` (or `DME_ARTIFACT_SINK`)
publishes the finished local bundle to `<prefix>/runs/<run-id>/<path relative to out>`:
the artifacts first, then the manifest, each with `If-None-Match: *`, so S3 refuses to
overwrite an existing object. Consequences:

- a run prefix is **published** only when its `run-manifest.json` exists; a prefix
  without one is incomplete (a sink failure or a stopped task) and is not canonical;
- a run id is single-use: reusing one exits `4` and leaves the published run unchanged;
- a failed command (`3`) publishes its failed manifest and keeps its exit code;
- without a sink the behavior is the filesystem contract above.

The sink needs `AWS_REGION` (or `AWS_DEFAULT_REGION`), and credentials from
`AWS_ACCESS_KEY_ID`/`AWS_SECRET_ACCESS_KEY`[/`AWS_SESSION_TOKEN`] or, on ECS, the task
role (`AWS_CONTAINER_CREDENTIALS_RELATIVE_URI`). `DME_ARTIFACT_SINK_ENDPOINT`
(`http(s)://host[:port]`) points it at an S3-compatible server for local verification.
The deployment contract is in [the batch container guide](deployment/batch_container.md).

## Output-directory resolution

For every command, directory selection follows this precedence:

1. `--out <dir>`
2. `DME_ARTIFACT_OUTDIR`
3. `./artifacts` relative to the process working directory

The default is suitable for standalone use. Deployments should pass `--out` or set
`DME_ARTIFACT_OUTDIR` to a mounted path such as `/var/lib/dme/artifacts`; no CLI
output path is fixed relative to the repository.

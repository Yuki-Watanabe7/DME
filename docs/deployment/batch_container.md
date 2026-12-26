# ECS RunTask-compatible batch container

The repository-root [`Dockerfile`](../../Dockerfile) packages DME as a
non-interactive compute Job. It deliberately does not run an HTTP server or
embed external-service credentials. Runtime data access should be configured by
the platform and should prefer the approved `economic-data-provider` data path.

This guide is the DME side of the short-lived Job boundary with
personal-analytics-platform (PAP, roadmap PAP #37): DME owns the image recipe, the CLI and exit
codes, the artifact semantics and the publish evidence; PAP owns ECR, the task
definition, IAM, network, logs and the admission of a digest (PAP ADR 0015 and
ADR 0017). The decisions behind this guide are
[ADR 0026](../adr/0026-batch-artifact-retention-and-image-publication.md).

## Image contract

| Concern | Implementation |
|---|---|
| Base image (PAP ADR 0017 Julia profile, §4 step 2) | `public.ecr.aws/amazonlinux/amazonlinux:2023-minimal` plus the official Julia `1.13.1` glibc tarball, verified with reviewed SHA-256 checksums. Build and runtime inherit the same Julia base. Julia matches CI and every `Manifest.toml`; the verifier rejects a mismatch. See [the measured comparison](batch_image_comparison.md) and ADR 0026 revision 3. |
| OS updates (A5) | Both the Julia base and runtime stage run `microdnf upgrade` against AL2023's own repositories on a freshly pulled base. A rebuild is the fix path for an OS finding. |
| Julia and package reproducibility | The root `Project.toml` plus tracked `Manifest.toml` are copied before `Pkg.instantiate()`. |
| No startup dependency resolution | Packages are installed and precompiled at build time with `JULIA_CPU_TARGET=sysimage`, matching all CPU targets of the official Julia system image; `JULIA_PKG_PRECOMPILE_AUTO=0` at runtime. The verifier requires shipped caches to load with generic CPU features without writing the depot (ADR 0026 revision 4). |
| Process identity | UID/GID `10001` (`dme`), never root. |
| Read-only code | `/opt/dme` (project and source) and `/opt/julia-depot` are owned by root; the runtime user cannot modify them even when the root filesystem is writable. |
| Writable paths | See [Writable paths](#writable-paths): the artifact volume, plus `/tmp` for runs that make HTTP calls. |
| Job command | The exec-form `ENTRYPOINT ["dme"]` runs the stable CLI from [the CLI contract](../cli.md). stdin is never read. |
| Termination and status | `dme` (Julia) is PID 1 with `STOPSIGNAL SIGTERM`, and its exit status is the task exit status. See [Stopping a task](#stopping-a-task). |
| Artifacts and logs | Artifacts use `DME_ARTIFACT_OUTDIR` (default `/var/lib/dme/artifacts`, declared as a `VOLUME`); operator summaries and errors stay on stdout/stderr. |
| Provenance (A1, A8) | OCI labels `org.opencontainers.image.source`, `.revision` (source commit) and `.version` come from the build arguments `DME_SOURCE_COMMIT` and `DME_IMAGE_VERSION`, which the image also exports as environment variables for the run manifest. |
| Platform (A2) | Published for `linux/amd64`. |

No source bind mount is required. The final image contains only the project
source, the resolved Julia depot and the `dme` launcher; `.dockerignore` keeps
tests, docs, examples, `.git` and credentials out of the build context.

## Julia version

Julia `1.13.1` is pinned to the same patch everywhere: the `setup-julia` step of
every workflow, the Dockerfile's download paths and checksums, and the `julia_version` of
`Manifest.toml`, `test/Manifest.toml` and `docs/Manifest.toml`.
The rationale is recorded in
[ADR 0026, revision 1](../adr/0026-batch-artifact-retention-and-image-publication.md#改訂).

- **Exact tarball and checksum.** Julia is not selected through a moving minor
  tag or an unversioned download. A Julia patch update, including fixes to its
  bundled libraries, changes the download paths/checksums, CI, every Manifest
  and the Debian comparison recipe together through review. OS updates still
  come from `microdnf upgrade` on every build (A5).
- **A3 (runtime support of at least 180 days at build time).** Julia publishes no
  end-of-support date for non-LTS releases, so the judgement uses its release
  history: 1.13 is the current stable release (1.13.0 on 2026-09-10, 1.13.1 on
  2026-09-26), no 1.14 pre-release exists, minor releases have come 11–12 months
  apart, and the previous minor kept receiving patches for about four months
  after the next one (1.11.8 and 1.11.9 followed 1.12.0). 1.13 is therefore
  expected to receive patches beyond 2027-03-30, 180 days after 2026-10-01. Judge A3
  again when Julia 1.14.0 is released: from then on, 1.13 is expected to receive
  patches only for a few months, and the next change moves to 1.14.
- **Bundled libraries.** ECR basic scanning does not see Julia or the libraries it
  ships. The publish evidence records their versions per digest; for Julia 1.13.1:

  | Library | Julia 1.12.6 | Julia 1.13.1 |
  |---|---|---|
  | `OpenSSL_jll` | 3.5.4+0 | 3.5.6+0 |
  | `LibCURL_jll` | 8.15.0+0 | 8.18.0+1 |
  | `LibGit2_jll` | 1.9.0+0 | 1.9.1+0 |
  | `LibSSH2_jll` | 1.11.3+1 | 1.11.104+0 |
  | `Zlib_jll` | 1.3.1+2 | 1.3.1+2 |

## Portable package caches

The first real PAP task stopped before entering the CLI: Julia tried to create
`/opt/julia-depot/compiled/v1.13/DME/*.ji.pidfile` on the read-only root filesystem
([PAP failure](https://github.com/Yuki-Watanabe7/personal-analytics-platform/actions/runs/37200078980),
[read-only diagnostic](https://github.com/Yuki-Watanabe7/personal-analytics-platform/actions/runs/37208693599)).
The old image loaded on its build host, but forcing a generic CPU reproduced the
same cache regeneration failure locally. Its build had no portable CPU target;
same-host container verification did not cover CPU differences on Fargate.

The AWS log confirms attempted cache regeneration, but does not record why the
cache was rejected or the Fargate host's CPU features. CPU incompatibility is the
locally reproduced explanation, not a measured identity of the AWS CPU.
The unchanged [inspection evidence](evidence/pap41/startup-inspection.json) and
[local cache rejection log](evidence/pap41/local-cpu-cache-rejection.txt) retain
that distinction.

Both recipes now set `JULIA_CPU_TARGET=sysimage` before build-time package loading
and at runtime. Julia 1.13 replaces `sysimage` with the official system image's
CPU target list, so package caches include its portable baseline and optimized
variants. A package image cannot be less specific than its loaded system image;
setting only `generic` can still inherit the build host's selected system-image
features. This setting controls native code written to disk caches, while the
in-memory JIT can still use the host's CPU features
([Julia environment variables](https://docs.julialang.org/en/v1/manual/environment-variables/#JULIA_CPU_TARGET)).
Setting the variable only on an old image does not rebuild its native caches:
publish a new immutable image, then review its admission in PAP.

`JULIA_PKG_PRECOMPILE_AUTO=0` controls automatic package-manager precompilation;
it does not prevent `using DME` from regenerating an unusable cache. Verification
therefore also runs `simulate solow`, `quality-export` and `japan-fiscal run` with `--cpu-target=generic`
and `--compiled-modules=strict`, which requires existing precompiled files
([Julia command-line switches](https://docs.julialang.org/en/v1/manual/command-line-interface/#Command-line-switches-for-Julia)).
The checks retain read-only root/depot and PAP's 0.5 vCPU / 2 GiB budget.
The fix preserves the read-only depot and existing task volumes and permissions.
These image checks do not replace real Fargate/S3/rerun acceptance in PAP.
The correction was merged in PR #303, then published and accepted by PAP #41.
The [completed handoff](batch_image_comparison.md#corrected-production-image-and-completed-pap-handoff-2026-10-05-jst)
preserves the corrected production digest and real-runtime evidence separately
from the first failed image.

## Writable paths

| Path | Needed by | On ECS |
|---|---|---|
| `/var/lib/dme/artifacts` (or the `--out` / `DME_ARTIFACT_OUTDIR` path) | every command | a task volume at this path, writable by UID 10001 |
| `/tmp` | runs that make HTTP calls: the artifact sink, the input store (`dme japan-fiscal run`), the ECS task metadata, and the task-role credentials. On the first request of each process, Julia's HTTP client (Downloads.jl / NetworkOptions) writes its bundled SSH known-hosts list to a temp file; without a writable `/tmp` the request fails with `SystemError: mktemp: Read-only file system` (unchanged in Julia 1.13.1). | a scratch task volume at `/tmp` (Fargate has no tmpfs) |

Nothing else is written. A filesystem-only run (no sink, outside ECS) works with
`readonlyRootFilesystem` and only the artifact volume; on ECS always provide both,
otherwise the metadata read fails with a `dme: warning:` line and the sink fails
with exit code `4`.

## Run bundle and artifact retention

Fargate's ephemeral storage disappears with the task, so a Job run publishes its
artifacts to S3. The full CLI behavior is in
[the CLI contract](../cli.md#run-bundle-run-manifest-run-identity-and-artifact-sink);
in short:

1. The command writes its artifact under `--out` (atomic rename), then
   `run-manifest.json` next to it
   ([`dme-run-manifest/v1`](../../schemas/dme-run-manifest-v1.schema.json)).
2. With `DME_ARTIFACT_SINK=s3://<bucket>/<prefix>`, the bundle is copied to
   `s3://<bucket>/<prefix>/runs/<run-id>/<same relative paths>`, artifacts first
   and the manifest last, each `PUT` with `If-None-Match: *`.
3. On ECS the run id is the task id, so the S3 prefix, the task ARN and the log
   stream (`<prefix>/<container>/<task-id>`) share one identifier; the manifest
   also records the task ARN, the task definition revision, the image digest and
   the source commit.

| Situation | Exit code | What the sink holds |
|---|---:|---|
| success | `0` | artifacts + manifest (`status: succeeded`): **published** |
| model failure | `3` | a failed manifest (failure category only, no artifacts) |
| invalid input | `2` | nothing (the run never started) |
| sink failure after a successful command | `4` | objects without a manifest: **incomplete**, not canonical |
| run id reused (static `DME_RUN_ID`, delivery retry with `--run-id`) | `4` | the earlier run, unchanged (`412 Precondition Failed`) |
| task stopped (SIGTERM, or SIGKILL after `stopTimeout`) | `143` / `137` | no manifest: incomplete |
| manual rerun or overlapping scheduled task | per run | a separate `runs/<task-id>/` prefix per task |

A consumer lists `runs/`, reads each `run-manifest.json`, and uses only runs whose
manifest exists and says `succeeded`; `artifacts[].sha256` verifies each object.
There is no mutable "latest" object.

### Inputs from an input store (`dme japan-fiscal run`)

`dme japan-fiscal run` reads two documents produced outside DME: an FRE acceptance
artifact and a scenario set ([ADR 0030](../adr/0030-japan-fiscal-batch-command.md)).
On ECS, set `DME_INPUT_STORE=s3://<bucket>[/<prefix>]` and pass the two documents as
keys relative to it (`--fre-artifact fre/<…>.json --scenario-set sets/<…>.json`).

- The task role needs `s3:GetObject` on the input keys. Without `s3:ListBucket`, S3
  answers 403 for a missing key and the run exits `4` instead of `2`.
- Inputs are read before the run starts. An invalid or missing input exits `2` with no
  manifest. An input-store read failure exits `4`, also with no manifest.
- The run manifest records each input's `s3://` object, SHA-256 and size.
- The handoff bundle is published under `runs/<run-id>/japan-fiscal/`; its index is
  `runs/<run-id>/japan-fiscal/handoff/index.json`.

`scripts/verify_japan_fiscal_sink.sh` checks this path with the host's Julia against
the same throwaway S3-compatible server as step 9 below. It checks reading from the
input store, publication, loading the bundle fetched back from the server, refusing a
reused run id (`4`), and refusing a missing key (`2`).

## Stopping a task

DME has no graceful-shutdown work: a stopped run is simply incomplete. Julia
handles SIGTERM itself.

- **Julia 1.13.1 (current image).** In 17 timed trials on 2026-10-01 (native
  `linux/arm64`, `simulate solow --periods 5000000`, the signal landing from 0.3
  seconds after start through the computation and the 367 MB artifact write), every
  run exited `143` after SIGTERM: within 0.4–0.8 seconds in 15 trials, and after
  3.5–4.4 seconds in the two signalled late in the artifact write. None needed
  SIGKILL.
- **Julia 1.12.6 (earlier image).** The process usually exited `143` within about a
  second, but when the signal landed while Julia's own exit path was blocked it did
  not exit until SIGKILL (`137`): once in ten trials (during the large artifact
  write) and once in a verification run under heavy CPU load. A signal during the
  first half second of startup ended it with `139`.

Seventeen trials do not rule the blocked exit path out, so treat `137` as a normal
stop. In every case no run manifest is written and a final artifact file is never
partial (artifacts are written to `*.tmp` and renamed), so a stop never corrupts a
run bundle. ECS sends SIGKILL after the task definition's `stopTimeout`; because
nothing needs to finish, a short value such as 10 seconds is safe.

## Build and run locally

```bash
scripts/verify_batch_container.sh --image dme-batch:local --version 0.1.0+local
```

The verifier pulls the vendor base and passes its resolved digest into the OCI
base labels. A direct `docker build` must also pass `DME_BASE_REFERENCE` and
`DME_BASE_DIGEST`; verification and publication require a resolved base digest.

Use `--platform linux/amd64` for the published architecture. Every PAP task
definition declares `X86_64`; do not deploy an image built for the local host
architecture.

On Apple Silicon, Docker Desktop runs `linux/amd64` containers under Rosetta,
where Julia crashes with a segmentation fault in its GC safepoint while it runs
with its default interactive thread (observed with both 1.12.6 and 1.13.1, for
example in `Pkg.instantiate` during the build). With `JULIA_NUM_THREADS=1,0` the
same step succeeds. Build and verify natively there (`--platform linux/arm64`);
the unmodified `linux/amd64` image is verified by the publish workflow on a native
runner before it is pushed.

```bash
mkdir -p ./artifacts-from-container
chmod 0777 ./artifacts-from-container  # local Docker only; on ECS the volume maps to UID 10001
docker run --rm --read-only \
  --mount type=bind,src="$PWD/artifacts-from-container",dst=/var/lib/dme/artifacts \
  dme-batch:local simulate solow --periods 120
```

This writes `simulation/solow/simulation.json` and
`simulation/solow/run-manifest.json` under `./artifacts-from-container`.

## Verification

```bash
scripts/verify_batch_container.sh                      # build this checkout and verify
scripts/verify_batch_container.sh --platform linux/amd64
scripts/verify_batch_container.sh --image <ref> --existing --revision <sha> --version <v>
```

The script needs Docker and `jq`. It checks, in order: (1) the build or the named
image; (2) the numeric non-root user, exec-form entrypoint, SIGTERM stop signal,
declared artifact volume, OCI labels, architecture, and that no credential-like
variable is in the image environment; (3) the expected OS (AL2023 by default,
or the Debian baseline with `--base-os debian13`), Julia matching `Manifest.toml`, no pending
vendor update after a fresh build, glibc version, and a certificate-verified
Downloads.jl HTTPS request with read-only root plus `/tmp` scratch; (4) UID/GID 10001, a
read-only project and depot for that user, and `/bin/sh`, `chown` and `chmod` for
PAP's volume-prep init container; (5) no tests, docs, examples, `.git` or `.env`
in the image; (6) `--help`, `simulate solow --help` and `japan-fiscal --help` with
stdin closed; (7) `simulate solow --periods 120`, `quality-export` and
`japan-fiscal run` with a read-only root and only the artifact volume, first on
the host CPU and then with a generic CPU target and strict shipped-cache loading,
both within 0.5 vCPU / 2 GiB, with no stderr output (so no runtime precompilation),
and run manifests that match the
artifact bytes, record the source commit and image version, and contain no
filesystem path. `japan-fiscal` reads the synthetic fixtures under
`test/fixtures/japan_fiscal/` (an FRE acceptance artifact and the example scenario
set), mounted read-only at `/inputs` because the image has no tests:
`validate-scenario-set` prints one report line and writes nothing, the run manifest
lists every bundle file with `index.json` last and records both inputs by digest,
and the bundle's cases, artifact kinds and rejection codes equal the report's;
(8) exit codes: `2` for an unsupported model, a missing scenario set, and an
existing `japan-fiscal` output (left unchanged), and `4` for an unwritable artifact
volume; (9) the
artifact sink against a throwaway S3-compatible server
(`versity/versitygw:v1.8.0`): publication order, byte-for-byte equality with the
local bundle, and refusal to overwrite on a reused run id; (10) a task stop in
the middle of a run, as ECS performs it (SIGTERM, then SIGKILL after 10 seconds):
exit `143` or `137`, no run manifest, and no partial final artifact.

`--existing` verifies an image without building it (the publish workflow runs it
on the digest pulled back from ECR); `--skip-sink` skips step 9.
`--dockerfile` selects a committed recipe. Both candidates use the same ten
steps; comparison runs never use `--skip-sink`. See the
[Issue #296 comparison record](batch_image_comparison.md) for measurements and
remaining ECR work.

## Publication

[`.github/workflows/publish-batch-image.yml`](../../.github/workflows/publish-batch-image.yml)
publishes to the ECR repository PAP creates in
[PAP #41](https://github.com/Yuki-Watanabe7/personal-analytics-platform/issues/41):

1. **Trigger**: `workflow_dispatch` on `main`, with `source_commit` equal to the
   main HEAD and `image_recipe` defaulting to `production-al2023`.
   `comparison-debian` and `comparison-al2023` select evaluation recipes and
   publish `<source commit>-comparison-debian` or
   `<source commit>-comparison-al2023`. These tags do not replace the production
   tag or select a production base. `scripts/select_batch_image_recipe.sh` maps
   production/AL2023 comparison to `Dockerfile`, Debian comparison to
   `experiments/issue296/Dockerfile.debian`, and keeps their tag/purpose separate.
   Nothing else publishes; `latest` is never pushed.
2. **Tests**: `Pkg.test()` (tests, Aqua.jl, JuliaFormatter) must pass first.
3. **Build and verify**: pull the base again, build `linux/amd64`, run the
   verification script.
4. **Push**: assume PAP's push role with GitHub OIDC (no stored AWS key), push the
   immutable tag `<source commit>`, and read back the digest. A repeated dispatch
   for the same commit and recipe does not push; it re-verifies the existing digest.
5. **ECR-pulled smoke**: remove the local image, pull `<repository>@<digest>`, and
   run the verification script on it, including the sink and SIGTERM steps.
6. **Scan and evidence**: wait for the `COMPLETE` ECR basic scan of that digest,
   decide with [`scripts/image_scan_decision.jq`](../../scripts/image_scan_decision.jq),
   write `image-publication.json` (uploaded as a 90-day workflow artifact) and the
   workflow summary. The run fails when the digest is not admissible.

`image-publication.json` records the A8 fields: source commit, tag, digest,
image reference, manifest media type, platform, OCI labels, each base reference
with its resolved digest from the image's OCI base labels (also on repeat
dispatch), publication purpose (`production` or `comparison`), OS release,
glibc, the installed OS packages of the pulled digest (`os_packages`: name,
version and architecture; rpm versions are `VERSION-RELEASE` as in AL2023
advisories, so a later advisory can be checked without pulling the image again;
an unreadable or empty inventory fails the step without evidence),
uncompressed Docker size (`image_size_bytes`), compressed ECR size
(`ecr_image_size_bytes`) and the conservative repository image-size sum
(`ecr_repository_image_bytes_upper_bound`, shared layers may be counted more than
once), Julia version with the versions of its
bundled OpenSSL, libcurl, libgit2, libssh2 and zlib (which ECR basic scanning
cannot see), build time, workflow run, scan status, completion/feed timestamps
and counts, every HIGH or
CRITICAL finding (CVE, package, version), and the `deployment_status`:

| `deployment_status` | Meaning |
|---|---|
| `approved` | `COMPLETE` scan with no HIGH or CRITICAL finding (A7). For `publication_purpose: comparison`, this is a scan result; a reviewed base-selection decision and production publication are still required. |
| `pending` | The scan did not complete within 10 minutes; re-run the dispatch for the same commit to re-evaluate without pushing. |
| `blocked` | Any other scan status, or a HIGH/CRITICAL finding. Follow PAP ADR 0017 §4: rebuild when the selected vendor release has a fix; otherwise compare another supported base or record an approved, expiring exception per finding (§5). The workflow never applies an exception. |

### Repository variables and the OIDC subject

| Variable | Value |
|---|---|
| `PAP_AWS_REGION` | the ECR region, e.g. `ap-northeast-1` |
| `PAP_ECR_REPOSITORY_URL` | `<account>.dkr.ecr.<region>.amazonaws.com/<repository>` |
| `PAP_ECR_PUSH_ROLE_ARN` | `arn:aws:iam::<account>:role/<push role>` |

The workflow checks that the repository URL and role ARN name the same account
and region. DME's OIDC subject configuration is the default (`use_default: true`),
so the publish job's subject is **`repo:Yuki-Watanabe7/DME:ref:refs/heads/main`**.
The job deliberately has no GitHub `environment`, which would change the subject
to `repo:Yuki-Watanabe7/DME:environment:<name>`.

DME is a public repository, so its run logs and artifacts are public too
([ADR 0028](../adr/0028-public-repository-scope.md)). The account ID is not a
credential, and these variables stay non-secret. It is not repeated in the open
without need, though.

- **Logs.** The first step registers the account ID with `::add-mask::`, so later
  steps print it as `***`. Only the first step's header still shows the job `env`.
- **Artifact.** `image-publication.json` keeps the full image reference for the
  PAP handoff. It expires after 90 days.
- **Committed evidence.** Before you commit a downloaded evidence file under
  `docs/deployment/evidence/`, replace the account ID with `<pap-account-id>`.
  Change nothing else. `test/test_public_repository_hygiene.jl` fails on any
  ARN-form or ECR-form account ID in a tracked file. The one exception is AWS's
  documentation example, `123456789012`.

## Handoff to PAP #41

What the DME Job needs from PAP, derived from the contract above. PAP decides
names, retention periods and placement.

| PAP resource | Requirement from DME |
|---|---|
| ECR repository | immutable tags, scan on push; a lifecycle exemption for the pinned source-commit tag (ADR 0017 A1) |
| ECR push role | trust `repo:Yuki-Watanabe7/DME:ref:refs/heads/main` (audience `sts.amazonaws.com`); `ecr:GetAuthorizationToken` on `*`; on the repository: `ecr:BatchCheckLayerAvailability`, `ecr:InitiateLayerUpload`, `ecr:UploadLayerPart`, `ecr:CompleteLayerUpload`, `ecr:PutImage` (push), `ecr:BatchGetImage`, `ecr:GetDownloadUrlForLayer` (pull-back smoke), `ecr:DescribeImages`, `ecr:DescribeImageScanFindings` (digest and scan evidence) |
| S3 artifact sink | a bucket and prefix, handed to the task as `DME_ARTIFACT_SINK=s3://<bucket>/<prefix>`; a lifecycle rule on `<prefix>/runs/` if runs expire. The bucket is canonical data and outlives compute teardown. |
| Task role | `s3:PutObject` on `arn:aws:s3:::<bucket>/<prefix>/runs/*` only. DME never reads, lists or deletes. |
| Task definition | image by digest; `user` `10001:10001`; `readonlyRootFilesystem: true`; volumes at `/var/lib/dme/artifacts` and `/tmp` writable by UID 10001; environment `DME_ARTIFACT_SINK` and `AWS_REGION`; command, for example `["simulate", "solow", "--periods", "120"]` or `["quality-export"]` (the entrypoint is `dme`, and `--out` defaults to the artifact volume); a short `stopTimeout` such as 10 seconds ([Stopping a task](#stopping-a-task)); no secrets (neither command needs one) |
| Acceptance | per run: `aws s3api get-object` of `<prefix>/runs/<task-id>/…/run-manifest.json`; check `status`, `artifacts[].sha256`, and that `execution.ecs.task_arn`, `image.digest` and `source.commit` match `describe-tasks` and the image tag |

The stable CLI exit codes keep their meaning (`0` success, `2` input, `3` model,
`4` artifact or sink, `1` unexpected; `143`/`137` stopped); PAP maps them for
reporting only.

The initial handoff is complete as of 2026-10-05 JST. PAP #173 adopted DME source
`b5bb7dfd6a4c6ffcb3235ac9658a1ade7c4026a3`, digest
`sha256:f5c496b0d0086bf40683537d6a7fafb36c7d47f4178c83563ccb8949209e76ef`,
in `pap-prod-dme-sim:2`. Both representative CLI commands succeeded in Fargate;
PAP verified retained S3 bundles and isolated reruns, reused-ID refusal without
overwriting, and zero running tasks afterward. See the
[comparison and completion record](batch_image_comparison.md) for the unchanged
publication, execution and admission JSON. The task definition remains non-root
with read-only root and the same two writable volumes.

PAP's 2026-10-25 rescan found HIGH findings with AL2023 fixes in that digest
(DME #307). It was replaced by a rebuild of source
`515b6ae3fd4d217625e1c4a4d87db9df04b68af7` at digest
`sha256:7903f8b58e394c3d03ed1281b10fac1f712fb259ca0e76d52b2ad2b2875b9b62`.
[Publication 41598686075](https://github.com/Yuki-Watanabe7/DME/actions/runs/41598686075)
passed tests and all ten steps before push and after the exact ECR pull. Its
COMPLETE scan has no findings, and there are no exceptions. Its
[unchanged publication JSON](evidence/issue307/native-ecr-al2023-production.json)
records the fixed package versions in `os_packages`. The values were handed off in
[PAP #179](https://github.com/Yuki-Watanabe7/personal-analytics-platform/issues/179#issuecomment-6598892309).
PAP repins, applies and confirms admission there. Until then, RunTask stays
refused for the old digest. The record is in
[ADR 0026 revision 5](../adr/0026-batch-artifact-retention-and-image-publication.md).

Later main commits were published the same way for PAP. PAP's 2026-12-21 rescan
found a HIGH finding with an AL2023 fix (`shadow-utils`, ALAS2023-2026-3631) in
the digest then pinned, `sha256:1de414c1e55d4e191625694a833320108969deb30a7b91b39ddfd208b566088a`
from source `73f97c2d` (DME #319). It was replaced by a rebuild of source
`32555a028d19ece91824e1f22262ff0d9cf8ba81` at digest
`sha256:b3267171e9971a0c6031b3f901dc3a130ecccf348b4a5ec7e29d1fbf4ed596d4`.
[Publication 51873342869](https://github.com/Yuki-Watanabe7/DME/actions/runs/51873342869)
passed tests and all ten steps, now including `dme japan-fiscal`, before push and
after the exact ECR pull. Its COMPLETE scan has no findings, and there are no
exceptions. Its [unchanged publication JSON](evidence/issue319/native-ecr-al2023-production.json)
records `shadow-utils` `4.9-12.amzn2023.0.5` in `os_packages`. The values were
handed off in [DME #319](https://github.com/Yuki-Watanabe7/DME/issues/319#issuecomment-8081197719).
PAP repins, applies and rescans. Until then, RunTask stays refused for the old
digest. The record is in
[ADR 0026 revision 6](../adr/0026-batch-artifact-retention-and-image-publication.md).

## Representative resource profile

Measured on 2026-09-30 with the Julia 1.12.6 image built from this Dockerfile on
Docker Desktop's Linux ARM64 runtime (8 vCPU, 7.75 GiB). The Julia 1.13.1 image
built on the same runtime on 2026-10-01 is 3.29 GB uncompressed; the other rows
were not re-measured. They are sizing inputs, not guarantees: the published
`linux/amd64` image, Fargate CPU allocation, image pull time and volume latency
differ. PAP #41 should confirm them on the task size it chooses.

| Metric | Measurement |
|---|---|
| `dme simulate solow --periods 120` | 4.9 s wall clock including Julia startup; peak memory 591.8 MiB (container cgroup `memory.peak`) |
| `dme quality-export` | 4.1 s; peak memory 549.5 MiB |
| Image size | 3.34 GB uncompressed; about 0.72 GB gzip-compressed. The Julia depot layer is 1.27 GB uncompressed (artifacts 740 MB, compiled caches 388 MB, of which DME itself 19 MB). |
| Cold start / precompile | The historical local measurement had none at runtime. Packages and DME are precompiled at build time; the current step 7 additionally requires generic-CPU strict-cache loading, after the first Fargate task exposed the same-host verification gap. |

**ECR storage.** Fresh-base builds do not use build cache. The historical
compressed estimate above is not a measurement of the native AL2023 publication.
PAP #41 now owns a 3 GB retained-image operating envelope and lifecycle rules;
this is not an ECR quota. Each publication records compressed registry bytes
separately from Docker size so PAP can check the envelope before runtime adoption.
The repository sum is an upper bound because shared layers can be counted again;
[DME's measured comparison](batch_image_comparison.md) preserves the first native
artifacts without inventing missing compressed sizes.

**Historical preliminary vulnerability picture.** A Trivy 0.74.0 scan of the OS packages of this
image (Debian 13.7, after the upgrade step) on 2026-09-30 reported 12 distinct HIGH
CVEs (no CRITICAL), none with a fixed package in trixie, in `util-linux` and its
libraries, `curl`/`libcurl4t64`, `ncurses`, `systemd` libraries, `libacl1` and
`perl-base`. Trivy and ECR use different feeds, so this is not the admission
result. The actual 2026-10-04 ECR findings and native amd64 comparison are in
[the comparison record](batch_image_comparison.md); the earlier Trivy table is
not used for admission.

## Known limitations

- PAP #41 has created ECR and its push role. The first Debian production image
  had CRITICAL 2 / HIGH 4 and remains blocked in the comparison record. After
  DME #302 merged, [production publication 37193760806](https://github.com/Yuki-Watanabe7/DME/actions/runs/37193760806)
  published the AL2023 image from `94eadc900f10c420ea415d78ce2f8ecf277a7b2b`
  at digest `sha256:244b3ecc32ad291585f1de1e417a9e1408f136473de2eea18de5b84487c8dffc`:
  all ten checks passed before/after ECR pull, and its COMPLETE OS scan had
  CRITICAL 0 / HIGH 0. PAP adopted it, but the first Fargate simulation then
  exposed the CPU-cache issue above. The corrected source `b5bb7dfd6a4c6ffcb3235ac9658a1ade7c4026a3`
  was subsequently [published and accepted](batch_image_comparison.md) at digest
  `sha256:f5c496b0d0086bf40683537d6a7fafb36c7d47f4178c83563ccb8949209e76ef`.
  Its COMPLETE OS scan has HIGH/CRITICAL 0, with no exceptions. The old digest
  and comparison tags remain historical records rather than adoption inputs.
- PAP #41's real Fargate, retained S3 and rerun acceptance is complete for the
  two representative commands. This does not establish AWS execution of every
  DME model or optional live-provider path. Future runs and image updates must
  continue to pass PAP's admission and operating limits; follow-up is PAP #42.
- The replacement image from DME #319 is due for rescan by
  2027-01-25T01:15:30Z (30 days after its scan). Its rebuild is due 90 days after
  its ECR push (completed at 2026-12-26T01:15:07Z in the workflow log), around
  2027-03-26. PAP admission fixes the exact time from the push. At publication
  the repository's compressed upper bound was 2,911,304,242 bytes against PAP's
  3,000,000,000-byte operating envelope. Check current capacity before any
  additional publication. The earlier deadlines of the DME #307 image are
  historical.
- Julia patch releases, including fixes to its bundled libraries, are not picked
  up by a rebuild; they need a change that moves CI, the Dockerfile and every
  `Manifest.toml` together. A3 is to be judged again when Julia 1.14.0 is released
  ([Julia version](#julia-version)).
- The `linux/amd64` image has not been verified locally for Julia 1.13.1: Apple
  Silicon runs it under Rosetta, where Julia crashes (see
  [Build and run locally](#build-and-run-locally)). The native `linux/arm64` image
  passed every verification step, and the publish workflow verifies the
  `linux/amd64` image on a native runner before pushing it.

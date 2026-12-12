#!/usr/bin/env bash
# Verify `dme japan-fiscal run` against a real S3-compatible server (Issue #316, ADR 0030).
#
#   scripts/verify_japan_fiscal_sink.sh
#
# Starts a throwaway versitygw (the server scripts/verify_batch_container.sh uses for
# step 9), uploads the synthetic FRE acceptance artifact and scenario set with curl's
# own SigV4 signer (an independent client standing in for PAP), and runs the command
# with this checkout's Julia on the host:
#
#   1. inputs are read from the input store by key (signed GET);
#   2. the handoff bundle and run-manifest.json are published under
#      <prefix>/runs/<run-id>/, the manifest last, byte-identical to the local bundle;
#   3. the bundle fetched back from the server loads with load_japan_fiscal_handoff
#      (all negative artifacts rejected);
#   4. the same run id again exits 4 and leaves every published object unchanged;
#   5. a key that does not exist in the store exits 2 and publishes nothing.
#
# Needs docker, curl (with --aws-sigv4), jq and julia on PATH. No AWS account.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixtures="$repo_root/test/fixtures/japan_fiscal"
# Pinned so that the check never changes behavior between runs.
sink_image="versity/versitygw:v1.8.0"
# Throwaway credentials for the throwaway local server; not secrets.
access_key="dmeverifyaccess"
secret_key="dmeverifysecretkey"
region="us-east-1"

work_dir="$(mktemp -d)"
suffix="$$-$RANDOM"
container="dme-verify-jf-s3-$suffix"
cleanup() {
    docker rm -f -v "$container" >/dev/null 2>&1 || true
    rm -rf "$work_dir" 2>/dev/null || true
}
trap cleanup EXIT

step() { printf '\n=== %s\n' "$1"; }
fail() { echo "FAIL: $*" >&2; exit 1; }

step "start $sink_image"
docker run -d --name "$container" -p 127.0.0.1::7070 --mount type=volume,dst=/data \
    -e "ROOT_ACCESS_KEY=$access_key" -e "ROOT_SECRET_KEY=$secret_key" \
    "$sink_image" --quiet posix /data >/dev/null
docker exec "$container" mkdir -p /data/dme-inputs /data/dme-verify
port="$(docker port "$container" 7070/tcp | head -1 | sed 's/.*://')"
endpoint="http://127.0.0.1:$port"
for ((attempt = 0; attempt < 50; attempt++)); do
    curl -s -o /dev/null "$endpoint" && break
    sleep 0.2
done

put_input() { # <local file> <key under s3://dme-inputs/>
    curl -sS -f -X PUT --data-binary "@$1" -H "Content-Type: application/json" \
        --user "$access_key:$secret_key" --aws-sigv4 "aws:amz:$region:s3" \
        "$endpoint/dme-inputs/$2" >/dev/null
}
put_input "$fixtures/fre_acceptance/primary-fy2103/artifact.json" pap/fre/primary-fy2103.json
put_input "$fixtures/scenario_set/example.json" pap/sets/example.json

export AWS_REGION="$region" AWS_ACCESS_KEY_ID="$access_key" AWS_SECRET_ACCESS_KEY="$secret_key"
export DME_INPUT_STORE=s3://dme-inputs/pap DME_INPUT_STORE_ENDPOINT="$endpoint"
export DME_ARTIFACT_SINK=s3://dme-verify/acceptance DME_ARTIFACT_SINK_ENDPOINT="$endpoint"
run_id="verify-jf-$suffix"
dme() { julia --project="$repo_root" -e 'using DME; exit(dme_main(ARGS))' -- "$@" </dev/null; }

step "1-2. run from the input store and publish to the sink"
dme japan-fiscal run --fre-artifact fre/primary-fy2103.json --scenario-set sets/example.json \
    --out "$work_dir/first" --run-id "$run_id"
object_root="/data/dme-verify/acceptance/runs/$run_id"
manifest="$work_dir/first/japan-fiscal/run-manifest.json"
count=0
while IFS= read -r path; do
    docker exec "$container" cat "$object_root/$path" >"$work_dir/published"
    cmp -s "$work_dir/published" "$work_dir/first/$path" ||
        fail "published $path differs from the local bundle"
    count=$((count + 1))
done < <(jq -r '.artifacts[].path, "japan-fiscal/run-manifest.json"' "$manifest")
jq -e --arg location "s3://dme-verify/acceptance/runs/$run_id/" \
    '.publication == {"sink": "s3", "location": $location} and .status == "succeeded"
     and .command.arguments["fre-artifact"].location == "s3://dme-inputs/pap/fre/primary-fy2103.json"
     and .command.arguments["scenario-set"].location == "s3://dme-inputs/pap/sets/example.json"' \
    "$manifest" >/dev/null || fail "run manifest publication or input fields"
echo "published $count objects to s3://dme-verify/acceptance/runs/$run_id/"

step "3. the bundle fetched back from the server loads fail closed"
docker cp "$container:$object_root/japan-fiscal/handoff" "$work_dir/fetched" >/dev/null
julia --project="$repo_root" -e '
    using DME
    bundle = load_japan_fiscal_handoff(ARGS[1])
    length(bundle.negative_errors) == length(JAPAN_FISCAL_HANDOFF_NEGATIVE_KINDS) ||
        error("not every negative artifact was rejected")
    println("loaded ", length(bundle.artifacts), " artifacts; ",
            length(bundle.negative_errors), " negative artifacts rejected")
' "$work_dir/fetched"

step "4. a reused run id is refused without overwriting"
before="$(docker exec "$container" sh -c "find $object_root -type f -exec sha256sum {} + | sort")"
set +e
dme japan-fiscal run --fre-artifact fre/primary-fy2103.json --scenario-set sets/example.json \
    --out "$work_dir/second" --run-id "$run_id" >/dev/null 2>&1
status=$?
set -e
[ "$status" -eq 4 ] || fail "a reused run id exited $status, expected 4"
after="$(docker exec "$container" sh -c "find $object_root -type f -exec sha256sum {} + | sort")"
[ "$before" = "$after" ] || fail "a reused run id changed published objects"
echo "exit 4; published objects unchanged"

step "5. a missing input key is invalid input and publishes nothing"
set +e
dme japan-fiscal run --fre-artifact fre/absent.json --scenario-set sets/example.json \
    --out "$work_dir/third" --run-id "$run_id-missing" >/dev/null 2>&1
status=$?
set -e
[ "$status" -eq 2 ] || fail "a missing input key exited $status, expected 2"
docker exec "$container" test ! -e "/data/dme-verify/acceptance/runs/$run_id-missing" ||
    fail "a run with a missing input published objects"
echo "exit 2; nothing published"

printf '\nOK: japan-fiscal input store and artifact sink verified against %s\n' "$sink_image"

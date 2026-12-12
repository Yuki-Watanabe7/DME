"""Generate the synthetic FRE current acceptance artifacts used by the DME tests (Issue #316).

The artifacts are produced by fiscal-regime-engine's own code: `run_current_acceptance()`
runs against an EDP that is mocked with `httpx.MockTransport` and serves FRE's synthetic
`fixtures/jp/baseline` bundle (fictional fiscal years FY2100-FY2104). No network access
and no real statistics are involved. `semantic_digest` and every other digest in the
artifacts are therefore computed by FRE, which is what the DME reader is checked against.

Run it with a Python environment that has FRE's dependencies, pointing `--fre-root` at a
clean export of the FRE commit to record (not a working tree with local changes):

    git -C <fre-checkout> archive <commit> | tar -x -C <fre-export>
    <fre-checkout>/.venv/bin/python -I generate_from_fre.py \\
        --fre-root <fre-export> --fre-commit <commit> --out <this directory>

The script writes `<variant>/artifact.json` (FRE's own writer, unchanged bytes) and
`MANIFEST.json` (the FRE commit and the digests FRE reported).
"""

from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import sys
import tempfile
from pathlib import Path


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--fre-root", required=True, type=Path)
    parser.add_argument("--fre-commit", required=True)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()

    fre_root = args.fre_root.resolve()
    sys.path.insert(0, str(fre_root / "src"))

    import httpx

    from fiscal_regime.cli.acceptance import run_current_acceptance
    from fiscal_regime.cli.acceptance_artifact import write_current_acceptance_artifacts
    from fiscal_regime.config.loader import load_threshold_config
    from fiscal_regime.contract import SCHEMA_VERSION
    from fiscal_regime.domain.observations import Frequency, SeriesId
    from fiscal_regime.providers.edp import EconomicDataProviderClient
    from fiscal_regime.providers.series_contracts import contract_for

    bundle = json.loads((fre_root / "fixtures/jp/baseline/observations.json").read_text("utf-8"))
    config = load_threshold_config(fre_root / "config/thresholds.yaml")

    frequency_wire = {
        Frequency.FISCAL_YEAR: "annual",
        Frequency.ANNUAL: "annual",
        Frequency.QUARTERLY: "quarterly",
        Frequency.MONTHLY: "monthly",
        Frequency.DAILY: "daily",
    }
    unit_wire = {"jpy_trillion": "JPY Trillion", "ratio": "Ratio"}
    capability = {
        "capability": "none",
        "as_released_supported": False,
        "latest_vintage_supported": True,
        "release_date_availability": "source_published",
        "vintage_history_start": None,
    }
    # Clearly synthetic EDP identity: the mock is not a deployed EDP build.
    health = {
        "status": "ok",
        "api_version": "v1",
        "application_version": "synthetic-fixture",
        "contract_version": "synthetic-fixture",
        "schema_version": "synthetic-fixture",
        "read_only_auth_enabled": False,
    }

    def series_wire(series_id: SeriesId, observations: list[dict]) -> dict:
        contract = contract_for(series_id)
        points = [
            {
                "label": o["observation_date"],
                "value": o["value"],
                "release_date": o["available_as_of"],
                "provenance": {
                    "observation_date": o["observation_date"],
                    "release_date": o["available_as_of"],
                    "available_as_of": o["available_as_of"],
                    "release_date_basis": "source_published",
                    "vintage_seq": o["vintage_seq"],
                    "quality_status": "ok",
                },
            }
            for o in observations
        ]
        return {
            "id": series_id.value,
            "source_id": "SYNTHETIC",
            "name": contract.display_name_ja,
            "unit": unit_wire[contract.accepted_units[0].value],
            "frequency": frequency_wire[contract.frequency],
            "currency": "JPY",
            "semantics_version": "1.1.0",
            "perimeter": contract.perimeter.model_dump(mode="json"),
            "lineage": {"agency": contract.agency.value},
            "vintage_capability": capability,
            "points": points,
        }

    def catalog(series: list[SeriesId], served: set[SeriesId]) -> dict:
        items = []
        for series_id in series:
            contract = contract_for(series_id)
            items.append(
                {
                    "series_id": series_id.value,
                    "title": contract.display_name_ja,
                    "country": "JP",
                    "unit": unit_wire[contract.accepted_units[0].value],
                    "frequency": frequency_wire[contract.frequency],
                    "availability": "available" if series_id in served else "pending",
                    "perimeter": contract.perimeter.model_dump(mode="json"),
                    "lineage": {"agency": contract.agency.value},
                    "vintage_capability": capability,
                    "semantics_version": "1.1.0",
                }
            )
        return {"items": items, "pagination": {"total": len(items), "next_cursor": None}}

    def client(cutoff: str, served_ids: set[str] | None) -> EconomicDataProviderClient:
        by_series: dict[SeriesId, list[dict]] = {}
        for o in bundle["observations"]:
            if o["available_as_of"] > cutoff:
                continue
            if served_ids is not None and o["series_id"] not in served_ids:
                continue
            by_series.setdefault(SeriesId(o["series_id"]), []).append(o)
        all_series = sorted({SeriesId(o["series_id"]) for o in bundle["observations"]}, key=str)
        catalog_body = catalog(all_series, set(by_series))

        def handler(request: httpx.Request) -> httpx.Response:
            path = request.url.path
            if path == "/health":
                return httpx.Response(200, json=health, headers={"ETag": '"synthetic-health"'})
            if path == "/v1/catalog/fiscal-series":
                return httpx.Response(200, json=catalog_body, headers={"ETag": '"synthetic-catalog"'})
            for series_id, observations in by_series.items():
                if path == f"/v1/series/{series_id.value}":
                    return httpx.Response(
                        200,
                        json=series_wire(series_id, observations),
                        headers={"ETag": f'"synthetic-{series_id.value}"'},
                    )
            return httpx.Response(501, text="pending")

        return EconomicDataProviderClient(
            base_url="http://edp.synthetic.invalid",
            transport=httpx.MockTransport(handler),
        )

    # variant => (available_as_of cutoff, served series or None for all)
    variants = {
        "primary-fy2103": ("2103-08-31", None),
        "primary-fy2104": ("2104-08-31", None),
        "unavailable-fy2103": ("2103-08-31", {"jp.macro.nominal_gdp", "jp.gov.revenue"}),
    }
    out = args.out.resolve()
    manifest: dict = {
        "description": (
            "Synthetic FRE current acceptance artifacts generated by generate_from_fre.py. "
            "FRE's run_current_acceptance() read a mocked EDP serving FRE's synthetic "
            "fixtures/jp/baseline bundle (fictional FY2100-FY2104); no real statistics."
        ),
        "fre_repository": "Yuki-Watanabe7/fiscal-regime-engine",
        "fre_commit": args.fre_commit,
        "fre_snapshot_schema_version": SCHEMA_VERSION,
        "source_bundle": "fixtures/jp/baseline/observations.json",
        "variants": [],
    }
    for name, (cutoff, served) in variants.items():
        artifact = run_current_acceptance(
            provider=client(cutoff, served), config=config, code_commit=args.fre_commit, repeat=2
        )
        with tempfile.TemporaryDirectory() as tmp:
            write_current_acceptance_artifacts(Path(tmp), artifact)
            target = out / name / "artifact.json"
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(Path(tmp) / "artifact.json", target)
        regime = artifact.snapshot.regime
        manifest["variants"].append(
            {
                "name": name,
                "path": f"{name}/artifact.json",
                "available_as_of_cutoff": cutoff,
                "served_series": sorted(served) if served is not None else "all",
                "sha256": hashlib.sha256(target.read_bytes()).hexdigest(),
                "semantic_digest": artifact.semantic_digest,
                "regime_digest": artifact.regime_digest,
                "input_digest": artifact.manifest.input_digest,
                "resolved_as_of": artifact.manifest.resolved_as_of.isoformat(),
                "regime_status": regime.status.value,
                "regime_primary": regime.primary.value if regime.primary else None,
                "regime_is_ambiguous": regime.is_ambiguous,
            }
        )
    (out / "MANIFEST.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

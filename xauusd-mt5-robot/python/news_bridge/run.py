#!/usr/bin/env python3
"""News bridge entrypoint — dual-source calendar → news_events.json for Mac MT5.

Fail-closed contract:
- At least one source OK → status=ok + merged high-impact USD/XAU events
- Both sources fail → status=unknown (EA blocks new trades), unless a prior
  status=ok file exists — then retain its events and refresh heartbeat_utc
  (rate-limit / scrape outage soft-hold; still not sample data)
- Always refreshes heartbeat_utc when the bridge process can write
"""

from __future__ import annotations

import argparse
import json
import sys
import time
from pathlib import Path
from typing import Any

from .fetch_ff import fetch_high_impact_usd_safe as fetch_ff_safe
from .fetch_ff import parse_ff_json
from .fetch_investing import fetch_high_impact_usd_safe as fetch_inv_safe
from .fetch_investing import parse_investing_html
from .normalize import merge_events, normalize_event
from .write_json import iso_z, sample_payload, utc_now, write_news_json


def retain_last_good(out: Path, payload: dict[str, Any]) -> dict[str, Any]:
    """If scrapers failed, keep prior ok calendar + fresh heartbeat for NewsGate."""
    if payload.get("status") == "ok" or not out.is_file():
        return payload
    try:
        prev = json.loads(out.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return payload
    if prev.get("status") != "ok" or not isinstance(prev.get("events"), list):
        return payload
    now = utc_now()
    kept = dict(prev)
    kept["generated_at_utc"] = iso_z(now)
    kept["heartbeat_utc"] = iso_z(now)
    kept["status"] = "ok"
    kept["degraded"] = True
    kept["warning"] = "last_good_retained_sources_failed"
    if payload.get("sources_failed"):
        kept["sources_failed"] = payload["sources_failed"]
    if payload.get("error"):
        kept["error"] = payload["error"]
    return kept


def _normalize_batch(raw_rows: list[dict[str, Any]], source: str) -> list[dict[str, Any]]:
    out: list[dict[str, Any]] = []
    for row in raw_rows:
        # Ensure source tag for normalize
        if "source" not in row:
            row = {**row, "source": source}
        ev = normalize_event(row, source)
        if ev:
            out.append(ev)
    return out


def build_payload(*, use_sample_if_empty: bool = False) -> dict[str, Any]:
    now = utc_now()
    ff_rows, ff_err = fetch_ff_safe()
    inv_rows, inv_err = fetch_inv_safe()

    sources_ok: list[str] = []
    sources_failed: dict[str, str] = {}
    batches: list[list[dict[str, Any]]] = []

    if ff_rows is not None:
        sources_ok.append("forexfactory")
        batches.append(_normalize_batch(ff_rows, "forexfactory"))
    else:
        sources_failed["forexfactory"] = ff_err or "unknown error"

    if inv_rows is not None:
        sources_ok.append("investing")
        batches.append(_normalize_batch(inv_rows, "investing"))
    else:
        sources_failed["investing"] = inv_err or "unknown error"

    events = merge_events(batches)

    if sources_ok:
        payload: dict[str, Any] = {
            "generated_at_utc": iso_z(now),
            "heartbeat_utc": iso_z(now),
            "status": "ok",
            "events": events,
            "sources_ok": sources_ok,
        }
        if sources_failed:
            payload["sources_failed"] = sources_failed
        return payload

    if use_sample_if_empty:
        sample = sample_payload(now)
        sample["warning"] = "sample_fallback_both_sources_failed"
        sample["sources_failed"] = sources_failed
        return sample

    return {
        "generated_at_utc": iso_z(now),
        "heartbeat_utc": iso_z(now),
        "status": "unknown",
        "events": [],
        "error": "both calendar sources failed",
        "sources_failed": sources_failed,
    }


def build_payload_from_fixtures(ff_json_path: Path, inv_html_path: Path) -> dict[str, Any]:
    """Offline/dev path using fixtures (no network)."""
    import json

    now = utc_now()
    ff_raw = parse_ff_json(json.loads(ff_json_path.read_text(encoding="utf-8")))
    # filter high USD like live fetch
    ff_raw = [
        e
        for e in ff_raw
        if e.get("impact") == "high"
        and (
            str(e.get("currency", "")).upper() in {"USD", "XAU"}
            or "gold" in str(e.get("title", "")).lower()
        )
    ]
    inv_raw = [
        e
        for e in parse_investing_html(inv_html_path.read_text(encoding="utf-8"))
        if e.get("impact") == "high"
        and (
            str(e.get("currency", "")).upper() in {"USD", "XAU"}
            or "gold" in str(e.get("title", "")).lower()
        )
    ]
    events = merge_events(
        [
            _normalize_batch(ff_raw, "forexfactory"),
            _normalize_batch(inv_raw, "investing"),
        ]
    )
    return {
        "generated_at_utc": iso_z(now),
        "heartbeat_utc": iso_z(now),
        "status": "ok",
        "events": events,
        "sources_ok": ["forexfactory", "investing"],
        "note": "built_from_fixtures",
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="XAUUSD MT5 news bridge (Phase 2)")
    parser.add_argument(
        "--out",
        type=Path,
        default=Path(__file__).resolve().parents[2] / "data" / "news_events.json",
        help="Output JSON path (copy/symlink into MT5 Common/Files)",
    )
    parser.add_argument("--once", action="store_true", help="Write once and exit")
    parser.add_argument("--interval", type=int, default=180, help="Loop seconds (default 180)")
    parser.add_argument(
        "--sample",
        action="store_true",
        help="If both scrapers fail, write sample ok JSON (wiring only; not for trading)",
    )
    parser.add_argument(
        "--fixtures",
        action="store_true",
        help="Build from packaged fixtures (no network)",
    )
    args = parser.parse_args(argv)

    def tick() -> None:
        if args.fixtures:
            root = Path(__file__).resolve().parent / "fixtures"
            payload = build_payload_from_fixtures(
                root / "ff_thisweek_sample.json",
                root / "investing_widget_sample.html",
            )
        else:
            payload = build_payload(use_sample_if_empty=args.sample)
            if not args.sample:
                payload = retain_last_good(args.out, payload)
        path = write_news_json(args.out, payload)
        n = len(payload.get("events", []))
        deg = " degraded=last_good" if payload.get("degraded") else ""
        print(
            f"wrote {path} status={payload.get('status')} events={n} "
            f"ok={payload.get('sources_ok')} failed={list((payload.get('sources_failed') or {}).keys())}{deg}"
        )

    if args.once:
        tick()
        return 0

    print(f"news bridge loop every {args.interval}s → {args.out}")
    while True:
        tick()
        time.sleep(max(30, args.interval))


if __name__ == "__main__":
    sys.exit(main())

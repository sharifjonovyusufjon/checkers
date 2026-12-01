#!/usr/bin/env python3
"""News bridge entrypoint — writes sample/merged news_events.json for Mac MT5.

Phase 0: no live scrape. Writes scaffold sample with status=ok so the EA
can be attached safely. When real fetch is empty/broken, prefer status
that keeps the EA fail-closed rather than inventing events.
"""

from __future__ import annotations

import argparse
import sys
import time
from pathlib import Path

from . import fetch_ff, fetch_investing
from .normalize import merge_events, normalize_event
from .write_json import iso_z, sample_payload, utc_now, write_news_json


def build_payload(use_sample_if_empty: bool = True) -> dict:
    now = utc_now()
    raw_ff = fetch_ff.fetch_high_impact_usd()
    raw_inv = fetch_investing.fetch_high_impact_usd()

    events = merge_events(
        [
            [e for e in (normalize_event(r, "forexfactory") for r in raw_ff) if e],
            [e for e in (normalize_event(r, "investing") for r in raw_inv) if e],
        ]
    )

    if events:
        return {
            "generated_at_utc": iso_z(now),
            "heartbeat_utc": iso_z(now),
            "status": "ok",
            "events": events,
        }

    if use_sample_if_empty:
        # Scaffold convenience for local Mac wiring tests.
        return sample_payload(now)

    # Honest fail-closed signal for production bridge once scrapers exist.
    return {
        "generated_at_utc": iso_z(now),
        "heartbeat_utc": iso_z(now),
        "status": "unknown",
        "events": [],
        "error": "no calendar sources available",
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="XAUUSD MT5 news bridge (scaffold)")
    parser.add_argument(
        "--out",
        type=Path,
        default=Path(__file__).resolve().parents[2] / "data" / "news_events.json",
        help="Output JSON path (copy/symlink into MT5 Common/Files)",
    )
    parser.add_argument("--once", action="store_true", help="Write once and exit")
    parser.add_argument("--interval", type=int, default=180, help="Loop seconds (default 180)")
    parser.add_argument(
        "--no-sample",
        action="store_true",
        help="If scrapers empty, write status=unknown (fail-closed) instead of sample",
    )
    args = parser.parse_args(argv)

    def tick() -> None:
        payload = build_payload(use_sample_if_empty=not args.no_sample)
        path = write_news_json(args.out, payload)
        print(f"wrote {path} status={payload.get('status')} events={len(payload.get('events', []))}")

    if args.once:
        tick()
        return 0

    print(f"news bridge loop every {args.interval}s → {args.out}")
    while True:
        tick()
        time.sleep(max(30, args.interval))


if __name__ == "__main__":
    sys.exit(main())

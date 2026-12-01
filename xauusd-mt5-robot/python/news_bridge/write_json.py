"""Write news_events.json for the MQL5 NewsGate (no secrets)."""

from __future__ import annotations

import json
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any


def utc_now() -> datetime:
    return datetime.now(timezone.utc)


def iso_z(dt: datetime) -> str:
    return dt.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def sample_payload(now: datetime | None = None) -> dict[str, Any]:
    """Safe sample high-impact USD event far in the future (not for live scrape)."""
    now = now or utc_now()
    # Place sample event 7 days ahead so default blackout does not block forever.
    event_time = now + timedelta(days=7)
    return {
        "generated_at_utc": iso_z(now),
        "heartbeat_utc": iso_z(now),
        "status": "ok",
        "events": [
            {
                "id": "sample-usd-nfp-scaffold",
                "time_utc": iso_z(event_time.replace(hour=12, minute=30, second=0, microsecond=0)),
                "currency": "USD",
                "impact": "high",
                "title": "Sample Non-Farm Payrolls (scaffold)",
                "sources": ["scaffold"],
            }
        ],
    }


def write_news_json(path: Path, payload: dict[str, Any] | None = None) -> Path:
    path = path.resolve()
    path.parent.mkdir(parents=True, exist_ok=True)
    data = payload if payload is not None else sample_payload()
    path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
    return path

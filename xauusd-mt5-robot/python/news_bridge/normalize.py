"""Normalize + dedupe calendar events into the shared JSON schema."""

from __future__ import annotations

import re
from typing import Any


def _slug(text: str) -> str:
    return re.sub(r"[^a-z0-9]+", "", (text or "").lower())


def normalize_event(raw: dict[str, Any], source: str) -> dict[str, Any] | None:
    """Map a raw calendar row to the EA schema. Returns None if drop."""
    impact = str(raw.get("impact", "")).strip().lower()
    if impact not in {"high", "medium", "low"}:
        return None

    currency = str(raw.get("currency", "")).upper()
    title = str(raw.get("title", "")).strip()
    time_utc = str(raw.get("time_utc", "")).strip()
    if not time_utc or not title:
        return None

    goldish = "gold" in title.lower()
    if currency not in {"USD", "XAU"} and not goldish:
        return None

    # Phase 2 default: keep high-impact only for blackout gate.
    if impact != "high":
        return None

    eid = raw.get("id") or f"{source}-{currency}-{time_utc}-{title}"
    return {
        "id": str(eid),
        "time_utc": time_utc,
        "currency": currency or "USD",
        "impact": impact,
        "title": title,
        "sources": [source],
    }


def dedupe_key(ev: dict[str, Any]) -> str:
    """Fuzzy key so FF + Investing copies of the same release merge."""
    # Minute-level time + currency + slug title
    t = str(ev.get("time_utc", ""))[:16]
    return f"{ev.get('currency','')}|{t}|{_slug(str(ev.get('title','')))[:48]}"


def merge_events(batches: list[list[dict[str, Any]]]) -> list[dict[str, Any]]:
    """Dedupe by fuzzy key; union sources."""
    seen: dict[str, dict[str, Any]] = {}
    for batch in batches:
        for ev in batch:
            key = dedupe_key(ev)
            if not key or key.startswith("|"):
                continue
            if key in seen:
                sources = list(
                    dict.fromkeys(seen[key].get("sources", []) + ev.get("sources", []))
                )
                seen[key]["sources"] = sources
                # Prefer longer title
                if len(str(ev.get("title", ""))) > len(str(seen[key].get("title", ""))):
                    seen[key]["title"] = ev["title"]
            else:
                seen[key] = dict(ev)
    # Stable sort by time
    return sorted(seen.values(), key=lambda e: str(e.get("time_utc", "")))

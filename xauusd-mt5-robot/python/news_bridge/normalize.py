"""Normalize calendar events into the shared JSON schema (stub)."""

from __future__ import annotations

from typing import Any


def normalize_event(raw: dict[str, Any], source: str) -> dict[str, Any] | None:
    """Map a raw calendar row to the EA schema. Returns None if drop.

    Phase 2: real field mapping + dedupe keys.
    """
    impact = str(raw.get("impact", "")).strip().lower()
    if impact not in {"high", "medium", "low"}:
        return None
    currency = str(raw.get("currency", "")).upper()
    if currency not in {"USD", "XAU"} and "gold" not in str(raw.get("title", "")).lower():
        # Scaffold filter: USD / gold-related only
        if currency != "USD":
            return None

    time_utc = raw.get("time_utc")
    title = raw.get("title")
    if not time_utc or not title:
        return None

    eid = raw.get("id") or f"{source}-{currency}-{time_utc}-{title}"
    return {
        "id": str(eid),
        "time_utc": str(time_utc),
        "currency": currency or "USD",
        "impact": impact,
        "title": str(title),
        "sources": [source],
    }


def merge_events(batches: list[list[dict[str, Any]]]) -> list[dict[str, Any]]:
    """Dedupe by id; stub merge for dual-source Phase 2."""
    seen: dict[str, dict[str, Any]] = {}
    for batch in batches:
        for ev in batch:
            eid = ev.get("id")
            if not eid:
                continue
            if eid in seen:
                sources = list(dict.fromkeys(seen[eid].get("sources", []) + ev.get("sources", [])))
                seen[eid]["sources"] = sources
            else:
                seen[eid] = ev
    return list(seen.values())

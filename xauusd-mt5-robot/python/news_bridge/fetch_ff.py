"""Forex Factory calendar fetch stub — no network scrape in Phase 0."""

from __future__ import annotations

from typing import Any


def fetch_high_impact_usd() -> list[dict[str, Any]]:
    """Return empty list until resilient parser is implemented.

    Phase 2: poll FF calendar, filter High + USD/gold, emit raw rows.
    Fail soft: caller may fall back to Investing or mark status unknown.
    """
    return []

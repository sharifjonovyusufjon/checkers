"""Forex Factory calendar fetch — JSON primary, HTML fallback."""

from __future__ import annotations

import json
from datetime import datetime, timezone
from typing import Any
from zoneinfo import ZoneInfo

from .http_util import FetchError, request_with_retries

# Unofficial weekly JSON mirror commonly used by calendar tools (no auth).
FF_JSON_URLS = [
    "https://nfs.faireconomy.media/ff_calendar_thisweek.json",
]

# Direct FF page often Cloudflare-blocked; kept as secondary attempt.
FF_HTML_URLS = [
    "https://www.forexfactory.com/calendar",
]


def _to_utc_iso(dt: datetime) -> str:
    return dt.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _parse_ff_date(value: str) -> datetime | None:
    """Parse FF JSON date like 2026-12-04T08:30:00-05:00 → aware UTC."""
    if not value:
        return None
    try:
        # fromisoformat handles offsets; strip Z if present
        raw = value.replace("Z", "+00:00")
        dt = datetime.fromisoformat(raw)
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt.astimezone(timezone.utc)
    except ValueError:
        return None


def _impact_norm(raw: str) -> str:
    v = (raw or "").strip().lower()
    if v in {"high", "red"}:
        return "high"
    if v in {"medium", "orange"}:
        return "medium"
    if v in {"low", "yellow", "gray", "grey"}:
        return "low"
    return v


def _country_to_currency(country: str) -> str:
    c = (country or "").strip().upper()
    if c in {"USD", "USA", "US"}:
        return "USD"
    if c in {"XAU", "GOLD"}:
        return "XAU"
    return c


def parse_ff_json(payload: Any) -> list[dict[str, Any]]:
    if not isinstance(payload, list):
        raise FetchError("FF JSON root is not a list")
    out: list[dict[str, Any]] = []
    for row in payload:
        if not isinstance(row, dict):
            continue
        currency = _country_to_currency(str(row.get("country", "")))
        title = str(row.get("title", "")).strip()
        impact = _impact_norm(str(row.get("impact", "")))
        dt = _parse_ff_date(str(row.get("date", "")))
        if not title or dt is None:
            continue
        out.append(
            {
                "id": f"ff-{currency}-{_to_utc_iso(dt)}-{title}",
                "time_utc": _to_utc_iso(dt),
                "currency": currency,
                "impact": impact,
                "title": title,
                "source": "forexfactory",
            }
        )
    return out


def parse_ff_html(html: str) -> list[dict[str, Any]]:
    """Best-effort HTML calendar parse (structure may break)."""
    try:
        from bs4 import BeautifulSoup
    except ImportError as exc:  # pragma: no cover
        raise FetchError("beautifulsoup4 required for FF HTML parse") from exc

    soup = BeautifulSoup(html, "lxml")
    rows = soup.select("tr.calendar__row") or soup.select("tr[data-eventid]")
    out: list[dict[str, Any]] = []
    current_day: datetime | None = None
    # FF times are often America/New_York on the public calendar.
    ny = ZoneInfo("America/New_York")

    for tr in rows:
        classes = " ".join(tr.get("class", []))
        day_cell = tr.select_one(".calendar__date, td.date")
        if day_cell and day_cell.get_text(strip=True):
            # leave day tracking soft — without a reliable year parser skip day-only rows
            pass

        impact_el = tr.select_one(".calendar__impact span, td.impact span")
        impact = "low"
        if impact_el is not None:
            title_attr = (impact_el.get("title") or impact_el.get("class") or "")
            if isinstance(title_attr, list):
                title_attr = " ".join(title_attr)
            impact = _impact_norm(str(title_attr))
            if "icon--ff-impact-red" in str(impact_el):
                impact = "high"
            elif "icon--ff-impact-ora" in str(impact_el):
                impact = "medium"

        cur_el = tr.select_one(".calendar__currency, td.currency")
        currency = _country_to_currency(cur_el.get_text(strip=True) if cur_el else "")
        title_el = tr.select_one(".calendar__event-title, td.event")
        title = title_el.get_text(" ", strip=True) if title_el else ""
        time_el = tr.select_one(".calendar__time, td.time")
        time_txt = time_el.get_text(strip=True) if time_el else ""

        if not title or not currency or not time_txt or time_txt.lower() in {"all day", "day"}:
            continue

        # Without reliable date context, skip HTML rows (JSON path is primary).
        # Keep parser for when data-event-datetime attributes exist.
        ts = tr.get("data-timestamp") or tr.get("data-eventid")
        dt_attr = tr.get("data-event-datetime")
        dt: datetime | None = None
        if dt_attr:
            dt = _parse_ff_date(dt_attr.replace(" ", "T"))
        elif ts and str(ts).isdigit():
            dt = datetime.fromtimestamp(int(ts), tz=timezone.utc)
        if dt is None:
            continue

        out.append(
            {
                "id": f"ff-{currency}-{_to_utc_iso(dt)}-{title}",
                "time_utc": _to_utc_iso(dt),
                "currency": currency,
                "impact": impact,
                "title": title,
                "source": "forexfactory",
            }
        )
        _ = (classes, current_day, ny)  # silence unused in soft path
    return out


def fetch_high_impact_usd(*, retries: int = 3) -> list[dict[str, Any]]:
    """Return high-impact USD/XAU/gold-related raw events (UTC). Raises if all paths fail."""
    errors: list[str] = []

    for url in FF_JSON_URLS:
        try:
            resp = request_with_retries("GET", url, retries=retries)
            data = json.loads(resp.text)
            events = parse_ff_json(data)
            filtered = _filter_relevant(events)
            if filtered is not None:
                return filtered
            errors.append(f"{url}: parsed 0 relevant events")
        except Exception as exc:  # noqa: BLE001
            errors.append(f"{url}: {exc}")

    for url in FF_HTML_URLS:
        try:
            resp = request_with_retries("GET", url, retries=retries)
            events = parse_ff_html(resp.text)
            filtered = _filter_relevant(events)
            if filtered is not None:
                return filtered
            errors.append(f"{url}: parsed 0 relevant events")
        except Exception as exc:  # noqa: BLE001
            errors.append(f"{url}: {exc}")

    raise FetchError("Forex Factory fetch failed: " + " | ".join(errors))


def _filter_relevant(events: list[dict[str, Any]]) -> list[dict[str, Any]] | None:
    out = []
    for ev in events:
        if ev.get("impact") != "high":
            continue
        cur = str(ev.get("currency", "")).upper()
        title = str(ev.get("title", "")).lower()
        if cur in {"USD", "XAU"} or "gold" in title:
            out.append(ev)
    # Empty week of high-impact USD is valid success (not a fetch failure).
    return out


def fetch_high_impact_usd_safe() -> tuple[list[dict[str, Any]] | None, str | None]:
    """Soft wrapper: (events, error). events is None on hard failure."""
    try:
        return fetch_high_impact_usd(), None
    except Exception as exc:  # noqa: BLE001
        return None, str(exc)

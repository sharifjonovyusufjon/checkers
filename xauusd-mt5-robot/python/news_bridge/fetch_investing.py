"""Investing.com economic calendar fetch — multi-endpoint + HTML parse."""

from __future__ import annotations

import json
import re
from datetime import datetime, timedelta, timezone
from typing import Any
from urllib.parse import urlencode

import requests

from .http_util import DEFAULT_HEADERS, FetchError, request_with_retries

# USA=5 on Investing country list; importance 3 = high.
INVESTING_POST_URL = (
    "https://www.investing.com/economic-calendar/Service/getCalendarFilteredData"
)
INVESTING_WIDGET_URLS = [
    # Widget/iframe style calendars (often less blocked than main site).
    "https://sslecal2.investing.com/?"
    + urlencode(
        {
            "columns": "exc_flags,exc_currency,exc_importance,exc_actual,exc_forecast,exc_previous",
            "features": "datepicker,timezone",
            "countries": "5",
            "importance": "3",
            "calType": "week",
            "timeZone": "55",  # UTC in Investing's timezone map (verify on Mac)
            "lang": "1",
        }
    ),
    "https://ec.forexprostools.com/?"
    + urlencode(
        {
            "columns": "exc_flags,exc_currency,exc_importance,exc_actual,exc_forecast,exc_previous",
            "features": "datepicker,timezone",
            "countries": "5",
            "importance": "3",
            "calType": "week",
            "timeZone": "55",
            "lang": "1",
        }
    ),
]


def _to_utc_iso(dt: datetime) -> str:
    return dt.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _parse_datetime_utc(value: str) -> datetime | None:
    value = (value or "").strip()
    if not value:
        return None
    for fmt in (
        "%Y-%m-%d %H:%M:%S",
        "%Y-%m-%dT%H:%M:%S",
        "%Y-%m-%dT%H:%M:%SZ",
        "%Y/%m/%d %H:%M:%S",
    ):
        try:
            dt = datetime.strptime(value.replace("Z", ""), fmt.replace("Z", ""))
            return dt.replace(tzinfo=timezone.utc)
        except ValueError:
            continue
    try:
        dt = datetime.fromisoformat(value.replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt.astimezone(timezone.utc)
    except ValueError:
        return None


def _bull_count(sentiment_html: str) -> int:
    return len(re.findall(r"grayFullBullishIcon|bullIcon|sentimentBull", sentiment_html))


def parse_investing_html(html: str) -> list[dict[str, Any]]:
    """Parse Investing/forexprostools calendar widget rows."""
    try:
        from bs4 import BeautifulSoup
    except ImportError as exc:  # pragma: no cover
        raise FetchError("beautifulsoup4 required for Investing HTML parse") from exc

    soup = BeautifulSoup(html, "lxml")
    rows = soup.select("tr[id^=eventRowId_], tr.js-event-item, tr[event_timestamp]")
    out: list[dict[str, Any]] = []

    for tr in rows:
        title_el = tr.select_one("td.event, td.left.event, .event a, td[class*=event]")
        title = title_el.get_text(" ", strip=True) if title_el else ""
        if not title:
            continue

        cur_el = tr.select_one("td.flagCur, td.country, span[title], td.flag")
        currency = ""
        if cur_el:
            currency = (cur_el.get("title") or cur_el.get_text(" ", strip=True) or "").upper()
            currency = re.sub(r"[^A-Z]", "", currency)[:3]
        if not currency:
            # sometimes: <td class="flagCur">USD</td>
            flag = tr.select_one("td.flagCur")
            if flag:
                currency = re.sub(r"[^A-Z]", "", flag.get_text(" ", strip=True).upper())[:3]

        sent = tr.select_one("td.sentiment, td.attr-imp")
        bulls = _bull_count(str(sent)) if sent else 0
        # Also count nested icons
        if sent:
            bulls = max(bulls, len(sent.select("i.grayFullBullishIcon, i[class*=Bull]")))
        impact = "high" if bulls >= 3 else ("medium" if bulls == 2 else "low")

        dt: datetime | None = None
        attr = tr.get("data-event-datetime")
        if attr:
            dt = _parse_datetime_utc(str(attr))
        if dt is None:
            ts = tr.get("event_timestamp")
            if ts and str(ts).isdigit():
                dt = datetime.fromtimestamp(int(ts), tz=timezone.utc)
            elif ts:
                dt = _parse_datetime_utc(str(ts))
        if dt is None:
            continue

        out.append(
            {
                "id": f"inv-{currency or 'USD'}-{_to_utc_iso(dt)}-{title}",
                "time_utc": _to_utc_iso(dt),
                "currency": currency or "USD",
                "impact": impact,
                "title": title,
                "source": "investing",
            }
        )
    return out


def _filter_relevant(events: list[dict[str, Any]]) -> list[dict[str, Any]]:
    out = []
    for ev in events:
        if ev.get("impact") != "high":
            continue
        cur = str(ev.get("currency", "")).upper()
        title = str(ev.get("title", "")).lower()
        if cur in {"USD", "XAU"} or "gold" in title:
            out.append(ev)
    return out


def _fetch_via_post(session: requests.Session, retries: int) -> list[dict[str, Any]]:
    now = datetime.now(timezone.utc)
    form = {
        "country[]": ["5"],
        "importance[]": ["3"],
        "dateFrom": (now - timedelta(days=1)).strftime("%Y-%m-%d"),
        "dateTo": (now + timedelta(days=7)).strftime("%Y-%m-%d"),
        "timeZone": "55",
        "timeFilter": "timeRemain",
        "currentTab": "custom",
        "limit_from": "0",
    }
    headers = {
        **DEFAULT_HEADERS,
        "X-Requested-With": "XMLHttpRequest",
        "Referer": "https://www.investing.com/economic-calendar/",
        "Origin": "https://www.investing.com",
        "Content-Type": "application/x-www-form-urlencoded; charset=UTF-8",
    }
    # Warm-up cookie jar (may 403; ignore).
    try:
        session.get(
            "https://www.investing.com/economic-calendar/",
            headers=DEFAULT_HEADERS,
            timeout=20,
        )
    except Exception:  # noqa: BLE001
        pass

    resp = request_with_retries(
        "POST",
        INVESTING_POST_URL,
        retries=retries,
        session=session,
        headers=headers,
        data=form,
    )
    raw = resp.text
    html = raw
    try:
        payload = json.loads(raw)
        if isinstance(payload, dict) and "data" in payload:
            html = str(payload["data"])
    except json.JSONDecodeError:
        pass
    return _filter_relevant(parse_investing_html(html))


def _fetch_via_widget(session: requests.Session, retries: int) -> list[dict[str, Any]]:
    errors: list[str] = []
    for url in INVESTING_WIDGET_URLS:
        try:
            resp = request_with_retries("GET", url, retries=retries, session=session)
            events = _filter_relevant(parse_investing_html(resp.text))
            return events
        except Exception as exc:  # noqa: BLE001
            errors.append(f"{url}: {exc}")
    raise FetchError("Investing widget fetch failed: " + " | ".join(errors))


def fetch_high_impact_usd(*, retries: int = 3) -> list[dict[str, Any]]:
    """Fetch high-impact USD/XAU events. Raises FetchError if all strategies fail."""
    session = requests.Session()
    errors: list[str] = []

    try:
        return _fetch_via_post(session, retries)
    except Exception as exc:  # noqa: BLE001
        errors.append(f"post: {exc}")

    try:
        return _fetch_via_widget(session, retries)
    except Exception as exc:  # noqa: BLE001
        errors.append(f"widget: {exc}")

    raise FetchError("Investing.com fetch failed: " + " | ".join(errors))


def fetch_high_impact_usd_safe() -> tuple[list[dict[str, Any]] | None, str | None]:
    try:
        return fetch_high_impact_usd(), None
    except Exception as exc:  # noqa: BLE001
        return None, str(exc)


def parse_investing_html_file(path: str) -> list[dict[str, Any]]:
    """Fixture helper."""
    with open(path, encoding="utf-8") as f:
        return parse_investing_html(f.read())

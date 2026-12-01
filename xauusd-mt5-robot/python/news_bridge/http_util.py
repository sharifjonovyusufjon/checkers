"""HTTP helpers with retries (no credentials)."""

from __future__ import annotations

import time
from typing import Any

import requests

DEFAULT_HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
        "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
    ),
    "Accept": "text/html,application/json;q=0.9,*/*;q=0.8",
    "Accept-Language": "en-US,en;q=0.9",
}


class FetchError(Exception):
    """Raised when all retries fail."""


def request_with_retries(
    method: str,
    url: str,
    *,
    retries: int = 3,
    backoff: float = 1.5,
    timeout: float = 25.0,
    session: requests.Session | None = None,
    **kwargs: Any,
) -> requests.Response:
    sess = session or requests.Session()
    headers = dict(DEFAULT_HEADERS)
    headers.update(kwargs.pop("headers", {}) or {})
    last_err: Exception | None = None
    for attempt in range(1, retries + 1):
        try:
            resp = sess.request(method, url, headers=headers, timeout=timeout, **kwargs)
            if resp.status_code >= 500 or resp.status_code == 429:
                raise FetchError(f"HTTP {resp.status_code} for {url}")
            if resp.status_code >= 400:
                # 403/404 etc — still raise so caller can try fallback URL
                raise FetchError(f"HTTP {resp.status_code} for {url}")
            return resp
        except Exception as exc:  # noqa: BLE001 — intentional soft fail + retry
            last_err = exc
            if attempt < retries:
                time.sleep(backoff * attempt)
    raise FetchError(str(last_err) if last_err else f"request failed: {url}")

from __future__ import annotations

import hashlib
import logging
import re
import secrets
import string
import threading
import time
from collections import defaultdict, deque
from typing import Optional

logger = logging.getLogger("watchcards.security")

UID_ALPHABET = string.ascii_letters + string.digits  # a-zA-Z0-9 (62 chars)
UID_RE = re.compile(r"^[a-zA-Z0-9]{7}$")
EXTRACT_UID_RE = re.compile(r"/w/([a-zA-Z0-9]+)(?:[/?#]|$)")
HEX_COLOR_RE = re.compile(r"^#(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{6})$")
CONTROL_CHARS_RE = re.compile(r"[\x00-\x1f\x7f]+")


def _is_trivial_uid(candidate: str) -> bool:
    if len(set(candidate)) <= 2:
        return True
    ords = [ord(ch) for ch in candidate]
    diffs = [ords[i + 1] - ords[i] for i in range(len(ords) - 1)]
    # Reject monotonic +/-1 runs of length >= 4
    run = 1
    for i in range(1, len(diffs)):
        if diffs[i] in (1, -1) and diffs[i] == diffs[i - 1]:
            run += 1
            if run >= 3:
                return True
        else:
            run = 1
    return False


def generate_uid(length: int = 7) -> str:
    """Cryptographically strong random case-sensitive UID from a-zA-Z0-9."""
    for _ in range(50):
        candidate = "".join(secrets.choice(UID_ALPHABET) for _ in range(length))
        if not _is_trivial_uid(candidate):
            return candidate
    return "".join(secrets.choice(UID_ALPHABET) for _ in range(length))


def is_valid_uid(value: str, length: int = 7) -> bool:
    if length == 7:
        return bool(UID_RE.fullmatch(value))
    return bool(re.fullmatch(rf"^[a-zA-Z0-9]{{{length}}}$", value))


def extract_uid_from_input(raw: str, length: int = 7) -> str:
    """Accept either a bare 7-char UID or a full /w/<uid> URL without altering case."""
    cleaned = raw.strip()
    m = EXTRACT_UID_RE.search(cleaned)
    if m:
        cleaned = m.group(1)
    if not is_valid_uid(cleaned, length=length):
        return ""
    return cleaned


def generate_opaque_id(nbytes: int = 12) -> str:
    return secrets.token_urlsafe(nbytes)


def generate_confirm_code() -> str:
    """6-digit one-time confirmation code shown only on the paired watch."""
    return f"{secrets.randbelow(1_000_000):06d}"


def hash_confirm_code(code: str, salt: str) -> str:
    normalized = code.strip()
    return hashlib.sha256(f"{salt}:{normalized}".encode("utf-8")).hexdigest()


def verify_confirm_code(code: str, salt: str, expected_hash: Optional[str]) -> bool:
    if not expected_hash:
        return False
    actual = hash_confirm_code(code, salt)
    return secrets.compare_digest(actual, expected_hash)


def mask_card_value(raw: str) -> str:
    """Mask card number/payload as XXX***YYY; short values never disclose full text."""
    s = raw.strip()
    length = len(s)
    if length <= 4:
        return "***"
    if length <= 6:
        return f"{s[0]}***{s[-1]}"
    return f"{s[:3]}***{s[-3:]}"


def sanitize_text(value: str, max_len: int = 48) -> str:
    cleaned = CONTROL_CHARS_RE.sub("", value or "")
    cleaned = re.sub(r"\s+", " ", cleaned).strip()
    return cleaned[:max_len]


def sanitize_color(color_hex: Optional[str], fallback: str) -> str:
    if not color_hex:
        return fallback
    candidate = color_hex.strip()
    return candidate if HEX_COLOR_RE.fullmatch(candidate) else fallback


def hash_for_log(value: str) -> str:
    """Short non-reversible hash for safe operational logging without PII."""
    if not value:
        return "-"
    return hashlib.sha256(value.encode("utf-8")).hexdigest()[:10]


class InMemoryRateLimiter:
    """Thread-safe sliding-window rate limiter keyed by bucket + IP/UID."""

    def __init__(self) -> None:
        self._hits: dict[str, deque[float]] = defaultdict(deque)
        self._lock = threading.Lock()
        self._last_gc = time.monotonic()

    def check(self, key: str, limit: int, window_seconds: int = 60) -> tuple[bool, int]:
        if limit <= 0:
            return True, 0
        now = time.monotonic()
        cutoff = now - window_seconds
        with self._lock:
            q = self._hits[key]
            while q and q[0] <= cutoff:
                q.popleft()
            if len(q) >= limit:
                retry_after = max(1, int(window_seconds - (now - q[0])))
                return False, retry_after
            q.append(now)

            # Occasional cleanup of idle keys
            if now - self._last_gc > 120:
                stale_keys = [k for k, dq in self._hits.items() if not dq or dq[-1] <= cutoff]
                for k in stale_keys:
                    del self._hits[k]
                self._last_gc = now
        return True, 0

    def reset(self) -> None:
        with self._lock:
            self._hits.clear()

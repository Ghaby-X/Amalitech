"""Steady synthetic traffic for the TechStream web tier.

Runs every minute (EventBridge Scheduler) and sends requests to /api/orders
for about 50 seconds at REQUESTS_PER_SECOND, so the Golden Signals always
have traffic to measure - and the error rate has a denominator.

Environment: TARGET_URL, REQUESTS_PER_SECOND (default 5), DURATION_SECONDS (default 50)
"""

from __future__ import annotations

import json
import os
import time
import urllib.error
import urllib.request
from collections import Counter
from concurrent.futures import ThreadPoolExecutor

URL = os.environ["TARGET_URL"]
RPS = float(os.environ.get("REQUESTS_PER_SECOND", "5"))
DURATION = float(os.environ.get("DURATION_SECONDS", "50"))


def hit(_):
    try:
        with urllib.request.urlopen(URL, timeout=5) as r:
            return r.status
    except urllib.error.HTTPError as e:
        return e.code
    except Exception:  # timeouts, resets
        return "error"


def handler(_event, _context):
    statuses: Counter = Counter()
    end = time.time() + DURATION
    with ThreadPoolExecutor(max_workers=10) as pool:
        while time.time() < end:
            tick = time.time()
            statuses.update(pool.map(hit, range(int(RPS))))
            time.sleep(max(0.0, 1 - (time.time() - tick)))
    summary = {"url": URL, "requests": sum(statuses.values()), "statuses": {str(k): v for k, v in statuses.items()}}
    print(json.dumps(summary))
    return summary

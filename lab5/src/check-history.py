#!/usr/bin/env python3
"""Looks for secret-looking text in Temporal CLI output before it is shown or saved.

Temporal payloads can be base64, which scripts/redact.sh cannot see into, so every base64 payload
is decoded here first. Matched text is never printed: only pattern names, counts and event ids.

Usage (reads stdin: `temporal workflow show -o json`, `describe`, `query` or any other text):
  ... | python3 -I lab5/src/check-history.py           counts; exit 0 if clean, 3 if not
  ... | python3 -I lab5/src/check-history.py --decode  if clean, the JSON with payloads decoded to
                                                       readable text; if not, nothing, exit 3
The values of GEMINI_API_KEY and GITHUB_PERSONAL_ACCESS_TOKEN are read from the environment and
searched for literally.
"""
import base64
import binascii
import json
import os
import re
import sys

PATTERNS = {
    "jwt": r"eyJ[A-Za-z0-9_-]{20,}",
    "xat_": r"xat_",
    "AIza": r"AIza",
    "github_pat_": r"github_pat_",
    "sk-": r"(?<![A-Za-z0-9])sk-[A-Za-z0-9_-]{16,}",
    "KUBE_TOKEN": r"KUBE_TOKEN",
    "syt_": r"syt_",
    "private-key": r"BEGIN [^\n]{0,40}PRIVATE KEY",
    "codespace-host": r"app\.github\.dev",
}
for name in ("GEMINI_API_KEY", "GITHUB_PERSONAL_ACCESS_TOKEN"):
    value = os.environ.get(name, "")
    if len(value) >= 8:
        PATTERNS["value of " + name] = re.escape(value)

B64 = re.compile(r"[A-Za-z0-9+/_-]{24,}={0,2}")


def b64text(s):
    try:
        raw = base64.b64decode(s + "=" * (-len(s) % 4), altchars=b"-_" if ("-" in s or "_" in s) else None,
                               validate=True)
        return raw.decode("utf-8")
    except (binascii.Error, ValueError):
        return None


def texts(node, depth=0):
    """Every string to search in a document: each key and value as it is (not as dumped JSON, where
    a newline is the two characters backslash and n), and, to a small depth, what a base64 run in
    a string decodes to and what a string that is itself JSON holds. A payload's data is searched
    only decoded: the base64 of any JSON object starts like a token."""
    if isinstance(node, dict):
        payload = "data" in node and "metadata" in node and isinstance(node["data"], str)
        decoded = b64text(node["data"]) if payload else None
        for key, value in node.items():
            yield key
            yield from texts(decoded if key == "data" and decoded is not None else value, depth)
    elif isinstance(node, list):
        for value in node:
            yield from texts(value, depth)
    elif isinstance(node, str):
        # Escapes left in a string (JSON or a query answer printed as text) are line breaks.
        yield node.replace("\\n", "\n").replace("\\r", "\n").replace("\\t", "\t")
        if depth >= 4:
            return
        for run in B64.findall(node):
            inner = b64text(run)
            if inner:
                yield from texts(inner, depth + 1)
        if node.lstrip()[:1] in ("{", "["):
            try:
                yield from texts(json.loads(node), depth + 1)
            except ValueError:
                pass


def decode_payloads(node, stats):
    """Replaces every payload {metadata, data} by its decoded value, in place of the base64."""
    if isinstance(node, dict):
        if "data" in node and "metadata" in node and isinstance(node["data"], str):
            text = b64text(node["data"])
            stats["payloads"] += 1
            if text is None:
                stats["undecodable"] += 1
                return node
            try:
                return decode_payloads(json.loads(text), stats)
            except ValueError:
                return text
        return {k: decode_payloads(v, stats) for k, v in node.items()}
    if isinstance(node, list):
        return [decode_payloads(v, stats) for v in node]
    return node


def counts(node):
    found = list(texts(node))
    return {name: sum(len(re.findall(p, t)) for t in found) for name, p in PATTERNS.items()}


def main():
    raw = sys.stdin.read()
    stats = {"payloads": 0, "undecodable": 0}
    try:
        doc = json.loads(raw)
    except ValueError:
        doc = None
    if doc is None:
        decoded = None
        total = counts(raw)
        events = []
    else:
        decoded = decode_payloads(doc, stats)
        total = counts(doc)
        events = doc.get("events", []) if isinstance(doc, dict) else []
    hits = sum(total.values())
    # An undecodable payload cannot be checked, so it does not count as clean.
    clean = hits == 0 and stats["undecodable"] == 0
    if "--decode" in sys.argv[1:]:
        if clean and decoded is not None:
            print(json.dumps(decoded, indent=1, ensure_ascii=False))
            return 0
        print("not printed: matches=%d undecodable=%d json=%s" % (hits, stats["undecodable"], doc is not None),
              file=sys.stderr)
        return 3
    print("input bytes=%d json=%s events=%d payloads=%d undecodable=%d"
          % (len(raw), doc is not None, len(events), stats["payloads"], stats["undecodable"]))
    print("matches: " + ", ".join("%s=%d" % kv for kv in total.items()) + "; total=%d" % hits)
    for event in events:
        found = {k: v for k, v in counts(event).items() if v}
        if found:
            print("event %s %s: %s" % (event.get("eventId"), event.get("eventType"), ", ".join(sorted(found))))
    return 0 if clean else 3


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Checks the L5.3 table of lab5/README.md against Temporal's own pattern pages (tester's script).

For every row: the pattern names must be entries of https://docs.temporal.io/design-patterns/, and
the words of the "why" must stand on that pattern's own page (the listed key phrases, whitespace
and markup removed). It also checks that no DRAFT mark is left, that the confirmation is stated, and that every task of 23 December
has a row. A copy of lab5/evidence/08-l5.3-check.py, which checked the draft.
Usage: python3 -I lab5/src/l5.3-check.py lab5/README.md     Exit: 0 when nothing is missing.
"""
import html, re, sys, urllib.request

BASE = "https://docs.temporal.io/design-patterns/"
def get(url):
    r = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (lab check)"})
    return urllib.request.urlopen(r, timeout=30).read().decode()
def flat(t):
    return re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]*>", " ", re.sub(r"(?s)<(script|style)[^>]*>.*?</\1>", " ", t))))

# pattern -> page, phrases of that page the "why" rests on
PAGES = {
    "Polling External Services": ("polling", ["do not support callbacks", "periodically checking external systems"]),
    "Event Accumulator": ("event-accumulator", ["deduplicates", "sliding inactivity"]),
    "Continue-As-New": ("continue-as-new", ["unbounded history growth", "fresh"]),
    "Entity Workflow": ("entity-workflow", ["one Workflow per entity", "Signals"]),
    "Updatable Timer": ("updatable-timer", ["Extend, shorten, or cancel timers", "sends a Signal to extend the deadline"]),
    "Approval": ("approval", ["blocks until an external decision is made", "typically results in rejection or escalation", "Approval with escalation"]),
    "Child Workflows": ("child-workflows", ["own Workflow ID, event history", "isolate failure domains"]),
    "Downstream Rate Limiting": ("downstream-rate-limiting", ["dedicated Task Queue", "caps how many Activities start per second"]),
}
TASKS = {"1 failed builds": "failed builds", "1 alerts": "alerts", "1 costs": "costs", "1 certificates about to expire": "certificates about to expire",
         "2 review": "review", "2 someone's reply": "someone's reply", "2 then act on it": "then act on it",
         "3 daily check for new vulnerabilities": "Daily check for new vulnerabilities that can affect my services",
         "4 prepare hot vulnerability fixes": "Prepare hot vulnerability fixes", "4 never apply without approval": "never apply one without my approval"}
bad = 0
def check(ok, what):
    global bad
    bad += not ok
    print("ok     " if ok else "MISSING", what)

section = open(sys.argv[1]).read().split("\n## L5.3", 1)[1]
rows = [[c.strip() for c in l.strip("|").split("|")] for l in section.splitlines() if l.startswith("|")][2:]
print("== the confirmation")
check("DRAFT" not in section, "no DRAFT mark in the section")
# the sentence may be wrapped inside the quoted note, so join its lines first
check("Andriy confirmed the table without changes" in " ".join(re.sub(r"(?m)^> ?", "", section).split()), "[Andriy confirmed the table without changes]")
print(f"== tasks given on 23 December, in the first column ({len(rows)} rows)")
first = " ".join(r[0] for r in rows)
for k, v in TASKS.items(): check(v in first, f"{k}: [{v}]")
print("== pattern names on", BASE)
index = flat(get(BASE))
used = []
for r in rows:
    names = [n for n in PAGES if n in r[1]]
    check(bool(names), f"row [{r[0][:45]}...] -> {names}")
    left = re.sub(r"\(its variant with escalation\)|, with |, |\s", "", re.sub("|".join(map(re.escape, names)) or "$^", "", r[1]))
    check(left == "", f"   no other name in the cell (left over: [{left}])")
    used += names
for n in PAGES: check(n in index and n in used, f"[{n}] is in the list and in the table")
print("== phrases the 'why' rests on, on each pattern's own page")
for n, (slug, phrases) in PAGES.items():
    page = flat(get(BASE + slug + ".md"))
    for p in phrases: check(p in page, f"{BASE}{slug}: [{p}]")
print("== words that would claim more than is built")
for w in ("assumption", "I built", "implemented"): print(f"       [{w}]: {section.count(w)} times")
check("Nothing here implements the vulnerability" in section, "[Nothing here implements the vulnerability check or the approval]")
print(f"RESULT: {bad} missing"); sys.exit(bad > 0)

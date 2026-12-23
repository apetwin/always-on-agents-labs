# Needs Andriy

Only the lead writes this file. Entries here do not stop the factory unless they say so.

## Open

### L3.5 — comparison with your own memory tool (optional)
- needed: a few sentences on a memory tool you already use, compared with x-ray, for the L3.5 section of `lab3/README.md`
- why: only Andriy can write this. Nothing else waits for it, and lab 3 is not required for the certificate
- then: nothing to run; edit the section, or leave the placeholder

### L5.3 — your own workflows (required for the certificate)
- needed: edit the table in section L5.3 of `lab5/README.md`: replace the assumed tasks with your own, keep or change the pattern for each, and remove the DRAFT line
- why: the task asks which workflows fit your tasks. Every row is an assumption taken from this repository, and the choice is yours
- then: nothing to run; commit the edit, or give your tasks in the session and the factory updates the table

### L5.1 — Claude for the lecturer's demo (optional)
- needed: a decision. The demo's chart uses `claude-haiku-5-5` through Workload Identity Federation. That needs an existing Anthropic Console organization where you are admin, and Claude API calls are billed to it. The four ids go into `.work/secrets/alwayson-identity/ids.env` as `ANTHROPIC_RULE`, `ANTHROPIC_ORG`, `ANTHROPIC_ACCOUNT`, `ANTHROPIC_WORKSPACE`
- why: without it the demo runs on `gemini-3.8-flash` through the chart's own setting, and the report says so. Rule 7 forbids a new sign-up, so the factory does not make one. Nothing waits for this
- then: `/factory L5.1` to repeat the demo on Claude, or nothing

### L5.1 — the lecturer's demo report (optional)
- needed: the report, or a link to it, if you have it from the course platform. It is not in the abox or alwayson repositories
- why: L5.1 compares our run with it. Without it the comparison uses what the branch itself describes, and the report says so
- then: `/factory L5.1`

### L5.2 and L4.4 (MAX) — may Docker's data move to /tmp?
- needed: a yes or a no. abox's `scripts/docker-tmp.sh` uses sudo, stops and restarts Docker, and moves its data to `/tmp`, which has over 100 GB free. The cluster is then lost whenever the Codespace stops
- why: with the lab 5 cluster up about 6 GB are free on `/` (measured on 2026-12-23), so building an image for L4.4 may not fit. The required items do not need this
- then: answer in the session, or run `/factory L5.2` with your answer

## Closed

### L2.1 — confirm the scope of the GitHub token
- needed: a look at the settings of `GITHUB_PERSONAL_ACCESS_TOKEN` on GitHub: it should be fine-grained and read-only
- answer: Andriy checked on 2026-12-22: the token is fine-grained, with read-only access to public repositories. Rule 6 in `CLAUDE.md` is met

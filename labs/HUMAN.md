# Needs Andriy

Only the lead writes this file. Entries here do not stop the factory unless they say so.

## Open

### L3.5 — comparison with your own memory tool (optional)
- needed: a few sentences on a memory tool you already use, compared with x-ray, for the L3.5 section of `lab3/README.md`
- why: only Andriy can write this. Nothing else waits for it, and lab 3 is not required for the certificate
- then: nothing to run; edit the section, or leave the placeholder

### L5.3 — confirm the workflow choice (required for the certificate)
- needed: read the table in section L5.3 of `lab5/README.md` and confirm it or change it. The tasks are yours, given on 2026-12-23; the lab factory chose the patterns
- why: the task asks which workflows fit your tasks, so the final choice is yours. The section stays marked DRAFT until you confirm
- then: say "L5.3 is fine" in the session, or edit the table and remove the DRAFT note

### L1.1 — read the lab 1 note (not required for the certificate)
- needed: read `lab1/README.md`, correct what you see differently, and change the end of its first line from "no" to "yes"
- why: the note was written by the lab factory from public sources, and it says so until you have read it. The course's own reading list was not available to the factory
- then: nothing to run; commit the edit, or say what to change in the session

### L5.1 — Claude for the lecturer's demo (optional)
- needed: a decision. The demo's chart uses `claude-haiku-5-5` through Workload Identity Federation. That needs an existing Anthropic Console organization where you are admin, and Claude API calls are billed to it. The four ids go into `.work/secrets/alwayson-identity/ids.env` as `ANTHROPIC_RULE`, `ANTHROPIC_ORG`, `ANTHROPIC_ACCOUNT`, `ANTHROPIC_WORKSPACE`
- why: without it the demo runs on `gemini-3.8-flash` through the chart's own setting, and the report says so. Rule 7 forbids a new sign-up, so the factory does not make one. Nothing waits for this
- then: `/factory L5.1` to repeat the demo on Claude, or nothing

### L5.1 — the lecturer's demo report (optional)
- needed: the report, or a link to it, if you have it from the course platform. It is not in the abox or alwayson repositories
- why: L5.1 compares our run with it. Without it the comparison uses what the branch itself describes, and the report says so
- then: `/factory L5.1`

## Closed

### L2.1 — confirm the scope of the GitHub token
- needed: a look at the settings of `GITHUB_PERSONAL_ACCESS_TOKEN` on GitHub: it should be fine-grained and read-only
- answer: Andriy checked on 2026-12-22: the token is fine-grained, with read-only access to public repositories. Rule 6 in `CLAUDE.md` is met

### L5.2 and L4.4 (MAX) — may Docker's data move to /tmp?
- answer: not needed any more. The plan for both items works without the move, so nothing is changed

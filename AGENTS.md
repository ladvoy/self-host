# AGENTS.md — self-host

This repo is the MIT compose bundle (L1 `architecture.md`: docker-compose "up in 10 minutes"). It is **plain compose**, not Spec Kit and not OpenSpec. Do not run `specify init` here.

Shared project truth (L1): `git@github.com:ladvoy/project-specs.git` (branch `main`).

## Session rules

1. The fitness check is "the core came up": brain `/healthz` reports `db=ok`, web-ui `/signin` returns 200, `.secrets/project.env` exists and authenticates `GET /v1/projects/{slug}`.
2. Build contexts are sibling checkouts: `../brain`, `../butler-bot`, `../web-ui`. Do not vendor their source into this repo.
3. Brain, butler-bot, and web-ui stay AGPL-3.0. Only this bundle (compose, scripts, README) is MIT.
4. Do not change the brain token API to pre-seed tokens. Bootstrap is `POST /v1/projects` once; the plaintext tokens live only in gitignored `.secrets/project.env`.
5. Butler is profile `telegram`. It must not be required for the core to be healthy.
6. Local commits are fine. Push only after the owner's explicit «ок».

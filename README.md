# self-host

MIT bundle that runs a Ladvoy family instance: ParadeDB, [brain](https://github.com/ladvoy/brain), [web-ui](https://github.com/ladvoy/web-ui), and optionally [butler-bot](https://github.com/ladvoy/butler-bot).

The compose files and scripts in this repo are MIT. The three services they build stay under their own licenses (AGPL-3.0).

## What "up" means

Clone the four repos as siblings:

```
ladvoy/
  brain/
  butler-bot/
  web-ui/
  self-host/    ← you are here
```

Then:

```bash
cd self-host
# Windows:
powershell -File scripts/up.ps1
# Linux / macOS:
./scripts/up.sh
```

The script copies `.env.example` to `.env` when `.env` is missing, starts the database, runs goose migrations, starts the brain, creates one project (`PROJECT_SLUG`, default `home`), and saves the one-time tokens to `.secrets/project.env`. It then starts the admin UI and builds the butler image.

Open `http://127.0.0.1:3000/signin`. The project starts empty: sign-in needs a principal you create in the brain. Postgres is not published to the host.

With the images already on the machine this is the "up in 10 minutes" path. The first run also pulls ParadeDB, Go, and Node and builds three images, which takes longer.

## Telegram

Butler does not start unless `TELEGRAM_BOT_TOKEN` in `.env` is non-empty. The image is still built, so a missing token cannot take the admin UI down. Set the token (and, if you want, `OPERATOR_TELEGRAM_USER_ID` and `MODEL_ROUTE_<PRINCIPAL>`) and run the script again.

## Checks and backup

```bash
powershell -File scripts/smoke.ps1
powershell -File scripts/backup.ps1
```

`smoke` checks brain `/healthz` (`db=ok`), `GET /v1/projects/{slug}` with the saved admin token, and web-ui `/signin` = 200. `backup` writes `backups/brain-<utc>.sql`. Both `backups/` and `.secrets/` are gitignored.

## Reset

Tokens are shown once. If you delete the database volume and keep `.secrets/project.env`, the UI will hold tokens the new database does not know.

```bash
docker compose --profile ui --profile telegram down -v
rm -rf .secrets/project.env
```

Then run `scripts/up` again.

## Ports

| Host variable | Default | Container |
|---|---|---|
| `BRAIN_PUBLISH_PORT` | 8080 | brain `:8080` |
| `WEB_PUBLISH_PORT` | 3000 | web `:3000` |

Change them in `.env` when the default is already taken. `POSTGRES_PASSWORD` is copied raw into the database URL: do not use `@`, `:`, `/`, `#`, or spaces.

## License

MIT — see [LICENSE](LICENSE).

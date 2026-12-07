# Deployment: Fly.io + Supabase Cloud + Tigris

The web app runs on Fly.io at **https://ebook-shelf.fly.dev**. Its database,
auth and REST API are a Supabase Cloud project (Free plan, East US). Uploaded
book files go to a Tigris bucket.

No secret values are stored in this repo. They live in Fly secrets, in the
Supabase dashboard, and locally in `deploy/.env.local` (gitignored).

## Resources created

| Resource | Where | What it is | Cost |
|---|---|---|---|
| Fly app `ebook-shelf` | Fly.io, personal org, region `iad` | One `shared-cpu-1x` 1 GB machine running the `production-stage` image from `Dockerfile`. It stops when idle and starts on the next request | ≈ $6/month if it never stops; less when idle |
| Tigris bucket `ebook-shelf-books` | Fly.io extension (Tigris) | S3-compatible storage for uploaded books. CORS allows only `https://ebook-shelf.fly.dev` | Free up to 5 GB |
| Supabase project | supabase.com, Free plan, East US | Postgres, Auth and PostgREST. Schema from `docker/volumes/db/init/schema.sql` plus `docker/volumes/db/migrations/*.sql` | $0. Pauses after 7 days without activity |

### Fly secrets (names only)

- `SUPABASE_URL`, `SUPABASE_PUBLIC_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_ADMIN_KEY`
- `API_BASE_URL`
- `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY`, `S3_BUCKET_NAME`
- `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_ENDPOINT_URL_S3`, `AWS_REGION`, `BUCKET_NAME`: added by `fly storage create`. The app doesn't read these.

Non-secret settings (S3 endpoint, quotas, `SELF_HOSTED`) are under `[env]` in
`fly.toml`.

### Files added for the deploy

- `fly.toml`: Fly app config.
- `deploy/migrate.sh`: applies the schema and migrations to `$DATABASE_URL`. It
  records each one in `readest_meta.migrations`, so re-running it is safe.
- `.github/workflows/fly-deploy.yml`: deploys on every push to `main`.
- `DEPLOY.md`: this file.

No application code was changed.

## Redeploy

### From GitHub (automatic)

Every push to `main` on the fork `jojo0410/ereader` runs
`.github/workflows/fly-deploy.yml`. You can also run it by hand from the Actions
tab, or with `gh workflow run fly-deploy.yml --repo jojo0410/ereader`. The build runs on
GitHub's x86 runners. The workflow has two jobs: `test` (format check, lint,
web unit tests) and `deploy`, which runs only if `test` passes. A failing test
stops the deploy and leaves the running app as it was. One-time setup:

```sh
fly tokens create deploy --app ebook-shelf                  # copy the token it prints
gh secret set FLY_API_TOKEN --repo jojo0410/ereader         # paste it when prompted
```

Re-run the latest deploy without new code:

```sh
gh run rerun --repo jojo0410/ereader $(gh run list --repo jojo0410/ereader --workflow fly-deploy.yml --limit 1 --json databaseId --jq '.[0].databaseId')
```

### From a Mac

The build needs about 12 GB of Docker memory (Docker Desktop → Settings →
Resources), and the git submodules must be initialized:

```sh
git submodule update --init packages/foliate-js packages/simplecc-wasm
# flyctl looks for Docker at /var/run/docker.sock; Docker Desktop's socket is here instead
DOCKER_HOST=unix://$HOME/.docker/run/docker.sock fly deploy --local-only
```

On Apple Silicon the image is built for x86 under emulation, so this is slower
than a native build.

### Database migrations

Run this after pulling code that adds files to `docker/volumes/db/migrations/`:

```sh
set -a; . deploy/.env.local; set +a   # provides DATABASE_URL
deploy/migrate.sh
```

### Change a secret

```sh
fly secrets set --app ebook-shelf NAME=value   # restarts the machine
```

## Check the deploy

```sh
curl -sI https://ebook-shelf.fly.dev/ | head -1     # expect HTTP/2 200
fly status --app ebook-shelf                        # expect 1 machine, checks passing
fly logs --app ebook-shelf
```

To confirm the app can reach the database, sign in on the site and add a book,
or call the sync API with a signed-in user's access token:

```sh
curl -s -H "Authorization: Bearer <access token>" "https://ebook-shelf.fly.dev/api/sync?since=0"
# expect HTTP 200 with {"books":[...],"configs":[],"notes":[]...}; without a token, HTTP 403
```

The first deploy (2026-12-02, GitHub Actions run 46940705262) passed both
checks. Migrations applied: 38 entries in `readest_meta.migrations` (the base
schema plus 001–036, where 025 has two files).

## Disabled GitHub Actions workflows

The fork inherited upstream workflows that need secrets or accounts it doesn't
have. Disabling a workflow is a setting on GitHub, not a change to the file, so
it isn't recorded in git and doesn't cause conflicts when merging upstream.

Disabled on 2026-12-05:

| Workflow | Why it's off |
|---|---|
| `nightly.yml` | Builds signed desktop and Android apps and uploads them to Cloudflare R2. Needs signing and R2 secrets the fork doesn't have; it failed on all 3 scheduled runs before it was disabled |
| `android-e2e.yml` | Nightly Android emulator tests of an app this fork doesn't ship |
| `nix-build.yml` | Builds the Linux desktop package with Nix on every push to `main` |
| `nix-deps-check.yml` | Checks the Nix dependency hashes on PRs that change `pnpm-lock.yaml`. It can fail on dependency changes made for this fork, because the Nix hash must be updated by hand |

Still active: `fly-deploy.yml` (the deploy), `pull-request.yml` (PR checks),
`codeql.yml`, `pr-gate.yml`, `scorecard.yml`.

Four more upstream workflows (`release.yml`, `try-appimage.yml`,
`upload-to-r2.yml`, `nix-update-inputs.yml`) don't appear in GitHub's workflow
list and have never run on the fork. The first three run only on a published
release or a manual click; `nix-update-inputs.yml` runs weekly. If one shows up
in the Actions tab, disable it.

After merging upstream changes, check the Actions tab: a renamed or newly added
workflow file starts out enabled.

```sh
gh workflow list --repo jojo0410/ereader --all          # states of all workflows
gh workflow disable nightly.yml --repo jojo0410/ereader # turn one off
gh workflow enable nightly.yml --repo jojo0410/ereader  # turn it back on
```

## Tear down

Deleting these is permanent: all uploaded books and all user data are lost.

```sh
fly storage destroy ebook-shelf-books   # delete the Tigris bucket and its files
fly apps destroy ebook-shelf            # delete the app, its machines and its secrets
```

Then:

- Delete the Supabase project: Supabase dashboard → Project Settings → General
  → Delete project.
- Remove the `FLY_API_TOKEN` repo secret, if you added it.
- Delete `deploy/.env.local`.
- Optionally, switch the Fly account back to the Free plan under Billing.

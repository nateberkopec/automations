# Automations

Private, scheduled personal automations packaged as one Docker image. Each task is an ordinary CLI command that runs the same way locally and in GitHub Actions.

## Star contributed repositories

`star-contributed-repos` finds repositories where the authenticated GitHub user has qualifying commit contributions, then stars any that are not already starred. It is idempotent: GitHub's star endpoint is idempotent and repositories already starred are not requested again.

Dry-run is the default:

```sh
docker build -t automations .
docker run --rm -e GH_TOKEN automations star-contributed-repos
```

To make changes explicitly:

```sh
docker run --rm -e GH_TOKEN automations star-contributed-repos --apply
```

For local use, provide a token without putting it in shell history:

```sh
GH_TOKEN="$(gh auth token)" docker run --rm -e GH_TOKEN automations star-contributed-repos
```

### Discovery limits

Public repository discovery uses GitHub's GraphQL contribution history in one-year windows, from account creation through today. GitHub returns at most 100 repositories per yearly window and does not paginate this connection. The task fails instead of silently returning partial results if a window reaches that limit.

GitHub's contribution collection does not identify private repositories in this token context. Private discovery therefore paginates every private repository accessible to the token and asks GitHub's commits API whether its default branch contains a commit authored by the authenticated login. A private repository is eligible only after that check succeeds. Empty repositories are excluded; authentication, authorization, rate-limit, and repository errors fail the run rather than silently excluding a repository.

The commits API matches commits GitHub associates with the login, including merged commits reachable from the default branch. It does not search unmerged commits that exist only on another branch. Enumerating every branch is not practical or reliably bounded: a single accessible client repository can have thousands of branches. Deleted repositories, inaccessible repositories, commits not associated with the account, and unmerged work only on non-default branches cannot be discovered.

## Scheduling and history

[`.github/workflows/star-contributed-repos.yml`](.github/workflows/star-contributed-repos.yml) runs every Monday at 09:17 UTC. Scheduled runs apply changes. Manually dispatched runs default to dry-run and require explicitly clearing **Do not change stars** to apply.

The Actions page retains status and logs for each run. Every successful run also writes counts and newly starred repository names to the run summary. API, authentication, discovery-limit, and starring failures exit nonzero so the workflow is visibly failed.

### Required secret

Create a repository Actions secret named `AUTOMATIONS_GITHUB_TOKEN`. Do not use the workflow's `GITHUB_TOKEN`: it represents the automation installation rather than your user account and cannot manage your personal stars.

A classic personal access token is currently the practical choice for automatically discovering future repositories. Use:

- `public_repo` if only public repositories should be discovered and starred.
- `repo` if private repositories should also be included. This is broad access; GitHub does not offer a narrower classic scope for private repository stars.

A fine-grained token can be restricted to selected repositories, but then new repositories are not discovered automatically, which conflicts with this task's purpose. Store the token only as the repository secret; never commit it or publish it in an image.

## Bike rain alerts

`rain-alert` replaces the automation from `nateberkopec/bikentfy`. It checks Open-Meteo for precipitation in the next 24 hours and sends the same “Cover the bike!” notification to ntfy.sh when rain is expected. Successful applied runs also ping Dead Man's Snitch if configured. Failed weather, notification, or heartbeat requests fail the task.

[`.github/workflows/rain_alert.yml`](.github/workflows/rain_alert.yml) preserves the daily 07:00 UTC schedule (16:00 JST). Scheduled runs send notifications; manual runs default to dry-run, without notifications or heartbeat pings. Clear **Do not send notifications or ping Dead Man's Snitch** to perform a live run.

### Rain-alert secrets

Set these repository Actions secrets using the existing configuration from bikentfy:

| Secret | Value |
| --- | --- |
| `LATITUDE` | Location latitude |
| `LONGITUDE` | Location longitude |
| `NTFY_TOPIC` | Existing ntfy.sh topic |
| `TIMEZONE` | IANA timezone, such as `Asia/Tokyo` |
| `WEATHER_MODEL` | Open-Meteo model, such as `best_match` |
| `SNITCH_ID` | Optional existing Dead Man's Snitch ID |

All except `SNITCH_ID` are required. GitHub does not allow reading stored secret values back, so recreate them from their original source; do not commit them.

For Tokyo, use `Asia/Tokyo` and choose either `best_match` (Open-Meteo's automatic selection) or `jma_seamless` (Japan Meteorological Agency models). JMA's regional MSM forecast covers Japan at approximately 5 km resolution with hourly precipitation, making `jma_seamless` a suitable choice for this 24-hour rain alert. `jma_msm` explicitly selects only that regional model. See the [forecast documentation](https://open-meteo.com/en/docs) and [JMA model documentation](https://open-meteo.com/en/docs/jma-api). `best_fit` is not a valid model value.

City-level coordinates are sufficient if you do not want to provide a home location; forecasts are grid-based rather than house-specific. Keep coordinates in Actions secrets even when using an approximate location.

Run locally with those variables already exported:

```sh
docker run --rm -e LATITUDE -e LONGITUDE -e NTFY_TOPIC -e TIMEZONE -e WEATHER_MODEL -e SNITCH_ID automations rain-alert
```

Append `--apply` to send notifications and ping the heartbeat.

### Cutover from bikentfy

1. Add the secrets above to this repository and deploy the workflow to its default branch.
2. Run **Rain Alert** manually in dry-run mode, then in apply mode, and confirm success here.
3. Disable the old **Rain Alert** workflow in `nateberkopec/bikentfy`, then archive that repository. Do not leave both schedules active.

This task has no runtime dependency on the old repository. Keep the existing ntfy topic and Snitch ID so subscriptions and monitoring continue unchanged.

## Development

Requires Ruby 3.2 or newer:

```sh
bundle install
bundle exec rake test
```

New tasks should be separate CLI commands with dry-run defaults, tests, useful stdout summaries, and nonzero exits on failure. Give each task its own workflow so its history and schedule remain easy to inspect.

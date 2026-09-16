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

Discovery uses GitHub's GraphQL contribution history in one-year windows, from account creation through today. This keeps request volume low and includes private repositories visible to the token. GitHub only counts commits that qualify as contributions, notably commits associated with the account and made to a repository's default branch (or `gh-pages`). Deleted repositories, commits not linked to the account, and work only on non-default branches are not discoverable this way.

GitHub returns at most 100 repositories per yearly window and does not paginate this connection. The task fails instead of silently returning partial results if a window reaches that limit.

## Scheduling and history

[`.github/workflows/star-contributed-repos.yml`](.github/workflows/star-contributed-repos.yml) runs every Monday at 09:17 UTC. Scheduled runs apply changes. Manually dispatched runs default to dry-run and require explicitly clearing **Do not change stars** to apply.

The Actions page retains status and logs for each run. Every successful run also writes counts and newly starred repository names to the run summary. API, authentication, discovery-limit, and starring failures exit nonzero so the workflow is visibly failed.

### Required secret

Create a repository Actions secret named `AUTOMATIONS_GITHUB_TOKEN`. Do not use the workflow's `GITHUB_TOKEN`: it represents the automation installation rather than your user account and cannot manage your personal stars.

A classic personal access token is currently the practical choice for automatically discovering future repositories. Use:

- `public_repo` if only public repositories should be discovered and starred.
- `repo` if private repositories should also be included. This is broad access; GitHub does not offer a narrower classic scope for private repository stars.

A fine-grained token can be restricted to selected repositories, but then new repositories are not discovered automatically, which conflicts with this task's purpose. Store the token only as the repository secret; never commit it or publish it in an image.

## Development

Requires Ruby 3.2 or newer:

```sh
bundle install
bundle exec rake test
```

New tasks should be separate CLI commands with dry-run defaults, tests, useful stdout summaries, and nonzero exits on failure. Give each task its own workflow so its history and schedule remain easy to inspect.

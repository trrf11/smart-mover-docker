# Smart Mover Docker

## Versioning (required for every change)

- The version lives in one place: the `VERSION` file in the repo root (semver `X.Y.Z`).
  The web UI (`app/main.py`) and the mover script (`scripts/jellyfin_smart_mover.sh`) both read it.
  Never hardcode a version anywhere else.
- Any PR that changes `app/`, `scripts/`, `Dockerfile` or `requirements.txt` must bump it:
  `tools/bump-version.sh patch` (fixes), `minor` (features), `major` (breaking changes).
  The `Version Check` workflow fails the PR otherwise.
- Merging to `main` builds `trrf/smart-mover:latest` and `trrf/smart-mover:X.Y.Z`,
  then creates the `vX.Y.Z` tag and GitHub release automatically. Don't create tags by hand.

## Checks before opening a PR

- `bash -n scripts/*.sh tools/*.sh`
- `pytest tests/`

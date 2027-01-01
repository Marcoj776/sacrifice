# Project Workflow Conventions

- **Full-Auto PR & Squash Merge:** After verifying changes with the Godot `4.8` headless test suite (`tests/run_headless_tests.gd`), open a Pull Request targeting `main` and immediately squash-merge it (`gh pr merge <num> --squash --delete-branch`) so every feature lands as a single, cleanly revertible commit.
- **Instant Deployment:** After squash-merging to `main`, verify that the `Deploy Sacrifice Web Build to Cloud Run` GitHub Actions workflow runs for the new `main` commit (or trigger it immediately with `gh workflow run deploy-cloud-run.yml --ref main`), wait for success, and confirm `https://sacrifice-game.cloud.run/healthz` responds HTTP 200.

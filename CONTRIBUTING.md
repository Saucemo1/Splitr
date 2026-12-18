# Contributing

## Workflow

`main` is protected. Nothing is pushed to it directly.

1. Branch from an up-to-date `main`:
   ```bash
   git switch main && git pull
   git switch -c fix/short-description
   ```
   Prefixes: `feat/`, `fix/`, `chore/`, `docs/`, `refactor/`, `test/`.
2. Make the change, with tests for any logic you touch.
3. Run the checks locally (CI runs the same ones):
   ```bash
   dart format lib test
   flutter analyze
   flutter test
   ```
4. Push and open a pull request. Fill in the template.
5. When CI is green and comments are resolved, **squash-merge**. The branch is deleted automatically.

## Commit messages

Use the [Conventional Commits](https://www.conventionalcommits.org/) style for the PR title, since it becomes the squashed commit:

```
fix: stop charging unassigned items to people
feat: share split as an image
chore: bump dependencies
```

## Standards

- **Zero analyzer issues.** `flutter analyze` must report "No issues found!".
- **Formatted code.** `dart format` with default settings.
- **Tests for logic.** Calculation code in `lib/services/` is pure Dart: cover new behavior and every bug fix in `test/`.
- **No secrets in the repo.** API keys go through `--dart-define`; signing files never get committed. See [SECURITY.md](SECURITY.md).
- **No `print`.** Use `debugPrint` only when the output is useful, and remove debugging output before merging.
- **Flutter version.** Use the version pinned in `.github/workflows/ci.yml` (currently 3.50.3). Upgrade Flutter deliberately, in its own PR.
- **Record user-facing changes** in [CHANGELOG.md](CHANGELOG.md) under "Unreleased".

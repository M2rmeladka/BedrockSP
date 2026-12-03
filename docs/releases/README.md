# Release notes

`CHANGELOG.md` at the repository root is the single source of truth for
changes. The files in this directory are release-specific notes used for the
GitHub Release body, or archived notes kept for historical reference.

For a new release:

1. Add the version to `VERSION`.
2. Add a `## [x.y.z]` section to `CHANGELOG.md`.
3. Add `docs/releases/vx.y.z.md` for the GitHub Release body.
4. Run `make check`, then `make dist`.
5. Tag the commit and run `make release`.

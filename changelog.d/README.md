# changelog.d

Do not edit `CHANGELOG.md` by hand. Write each user-visible change as one fragment file in this folder in the same commit as the change.

## Fragment format

Name each file `<yyyymmdd-hhmmss>-<subject>.md`. Use lowercase ASCII letters, digits, and hyphens in `<subject>` (at most 48 bytes).

```markdown
type: Added

**Short summary.** One or two sentences explaining what changed for the user.
```

- Line 1 must be `type: <type>`, where `<type>` is `Added`, `Changed`, `Deprecated`, `Removed`, `Fixed`, or `Security`.
- Line 2 must be empty.
- Line 3 starts the single entry paragraph with a bold summary, describing the user-visible effect rather than code mechanics.
- Run `odin run tools/lexpkgs -- check` to validate every fragment.

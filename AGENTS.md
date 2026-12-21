# AGENTS.md — LPU ReTouch

## Project identity

- LPU ReTouch is an existing Flutter university client.
- Android is the primary target.
- Low-end device compatibility is a core requirement.
- Architecture, baseline and issue records live in `docs/engineering/`.

## Session startup

- Read `docs/engineering/PROJECT_PROGRESS.md` before implementation.
- Identify the currently requested phase and stay inside its scope.
- Read the relevant engineering documents for that phase.
- Inspect current source before assuming previous findings are still valid.
- Treat the local working tree as authoritative.

## Engineering rules

- Preserve unrelated working functionality.
- Prefer small, independently reversible changes.
- Avoid full-project rewrites, unrelated refactoring and formatting.
- Do not introduce unnecessary dependencies.
- Do not modify university API contracts without verified requirements.
- Do not invent API fields or responses.
- Never display fabricated student information.
- Preserve existing data parsing compatibility.

## Design rules

- Preserve the established LPU orange brand direction.
- Preserve the floating navigation dock.
- Preserve selective neumorphic design.
- Avoid unnecessary borders and hairlines.
- Prefer shared design tokens.
- Do not introduce expensive visual effects without performance verification.

## Performance rules

- Support low-end Android devices.
- Avoid unnecessary widget rebuilding and repaints.
- Avoid animated blur and expensive full-screen effects.
- Profile before claiming performance improvements.
- Compare against the existing performance baseline in `docs/engineering/`.

## Data and privacy rules

- Never expose credentials, tokens or personal records.
- Never commit private student data.
- Never use real university submissions during automated testing.
- Use synthetic fixtures and fake transports.
- Preserve account isolation.

## Verification rules

- Run relevant tests after changes.
- Run `flutter analyze` and `flutter test`.
- Record changes against the existing baseline.
- Do not silently suppress diagnostics.
- Do not regenerate golden files without intentional visual changes and review.
- Update `docs/engineering/PROJECT_PROGRESS.md`, the relevant issue register and the test baseline after completion.
- Produce a concise handoff report.
- Do not automatically proceed to another phase.

## Version control

- Preserve unrelated changes.
- Never automatically use destructive Git operations.
- Do not automatically stage unrelated files.
- Do not push to remote without user authorization.

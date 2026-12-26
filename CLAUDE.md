# Chronus: rules for agents

Read these before any change:

- [README.md](README.md): commands, layout, where user data lives, how a release is packaged.
- [docs/DESIGN.md](docs/DESIGN.md): the source of truth for intended behaviour, with the reason for
  every decision. Read §1–§3, then the sections your change touches. Code comments cite it by
  section (`DESIGN.md §9`).

## Real shop data never goes in

This repo, its issues and its PRs are public. Real shop data never goes into code, comments, tests,
docs, issues, PRs or commit messages:

- operation lists from real cycles, beyond the starter catalog already in
  `lib/src/data/database/starter_catalog.dart`;
- study exports (PDF, XLSX, `.chronus` bundles) and the times in them;
- names of people, or of the company the app is used at. Say "users" or "colleagues".

Make up what a test or an example needs, in the style of the fixture in `test/sample_export.dart`.
`test/live_backup_check.dart` skips unless `CHRONUS_LIVE_COPY` points at a copy of a real app
directory: its output is real data too.

## A change lands whole

One PR carries all of these that apply:

- **Behaviour:** `docs/DESIGN.md` updated to match, with the reason.
- **Strings:** all three ARB files in `lib/src/l10n/` (`app_en.arb`, the template, `app_pt.arb` and
  `app_es.arb`), then `flutter gen-l10n`. No hard-coded strings.
- **Drift tables or Riverpod providers:** the output of build_runner.
- **The schema:** a new `schemaVersion`, its step in `onUpgrade` in
  `lib/src/data/database/database.dart`, and a test of that step in `test/migration_test.dart`.

Generated output is committed on purpose: `*.g.dart` and `lib/src/l10n/generated/`. Never edit a
generated file by hand; rerun the generator.

Most hand-written Dart files aren't `dart format` clean, so `dart format .` buries your change in
unrelated diffs. Format only files you add; in an existing file, match the code around your lines.

## Checks

Commit your work, then run them all before the PR leaves draft. The first three must leave
`git status` clean:

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter gen-l10n
flutter analyze
flutter test
TZ=UTC flutter test             # tests must pass in any time zone, UTC included
```

`test/sample_*.dart`, `test/manual_screens.dart`, `test/readme_screens.dart`,
`test/generate_app_icon.dart` and `test/live_backup_check.dart` are dev tools, not tests; README.md,
*Dev tools*, says how to run them.

### In a Linux cloud session

Everything above works on Linux; `flutter run -d windows`, `flutter build windows` and
`tool/package_windows.ps1` don't. Use the Flutter version README.md names (*Getting started*). From
the repo root:

```bash
V=$(sed -n 's/.*developed against Flutter \([0-9.]*\).*/\1/p' README.md)
mkdir -p ~/sdk && curl -fsSL "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_$V-stable.tar.xz" | tar -xJ --no-same-owner -C ~/sdk
export PATH="$HOME/sdk/flutter/bin:$PATH"
```

If the only `TZ=UTC` failure is `test/export_test.dart`'s "operations sheet carries measured
start/end as real timestamps", your branch predates #13's fix: say so in the PR and leave the test.
CI (from #13) runs only `pub get`, `analyze` and `test` in UTC and America/Sao_Paulo; the codegen
and the clean `git status` above are yours to check.

## Skills

`flutter-desktop-app` for a feature slice, a schema change or a release; `flutter-ui-design` for a
screen. Where a skill and DESIGN.md disagree, DESIGN.md wins.

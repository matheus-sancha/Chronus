# <img src="docs/images/logo.png" alt="" width="40" align="top"> Chronus

Chronus is a Windows app for timing the steps of a job and seeing where the time
goes.

It is for manufacturing engineers, technicians and anyone who runs **time
studies** (*cronoanálise* in Portuguese): you watch a job being done, time each
step, and use the times to find what to improve.

![The Timing screen: a large clock at 2:09.6 on the step "Finish mill — pocket", with Stop, Next operation and Pause buttons, above the list of steps with their expected and measured times](docs/images/timing.png)

**[Download Chronus for Windows](https://github.com/matheus-sancha/Chronus/releases/latest)**
· [how to install it](#download)
· manual in [English](docs/MANUAL-en.md) or [Portuguese](docs/MANUAL-pt.md)

## What you can do with it

### Time the work

List the steps of the job, which Chronus calls **operations**, and time them as
they happen. Press the space bar to finish one and start the next without looking
away from the machine.

- **Several clocks at once.** Each operation has its own, so you can time two
  people, or a machine and the person waiting for it, at the same time.
- **Pause, correct, carry on.** Add an operation halfway through, retime one, or
  type in a time you missed. Typed times are marked as typed.
- **An expected time, if you have one.** The measured time turns amber close to
  it and red past it, each with a sound you can turn off.
- **Notes and photos** on any operation.

The picture above shows this screen partway through a study.

### See where the time goes

You mark each operation as **setup** (getting ready), **productive** (work that
adds value to the product) or **unproductive** (waste, such as waiting or
walking). The report opens with the share of the work that adds value and the
largest waste, then shows what happened when, and what overlapped. Striped bars
are times typed in by hand, not measured.

![The Report screen: 82.0% of the cycle adds value, the largest waste is 50 seconds of waiting, and a timeline shows each operation as a coloured bar](docs/images/report.png)

### Repeat the study to trust the numbers

One measurement can be a lucky or an unlucky one. In a **sampling study** you
time the same job several times; each time is a **test**. Chronus averages them,
shows how much each operation varies, and tells you whether you have measured
enough. Here it asks for three more tests, because one operation, *Deburr edges*,
varies the most.

![The Sampling screen: 6 tests taken, not adequate, 3 more tests needed, with a table of the average and the variation of each operation](docs/images/sampling.png)

### Compare before and after

Put two or more studies of the same project side by side to see whether a change
worked, operation by operation. Here a new fixture, the device that holds the
part, cut loading time by a quarter. The small *n* under each time says how many
measurements are behind it. Operations are matched through the **catalog**, your
own list of operations to reuse in every study.

![The Comparison screen: a Baseline study beside a New fixture study, with the change in each operation as a percentage](docs/images/compare.png)

### Share the result

Export a report or a comparison as a **PDF** to hand to someone, or as an
**Excel** file to work on the numbers.

<img src="docs/images/export.png" alt="The first page of an exported PDF report: the study's details, the main figures, the split between setup, productive and unproductive time, the timeline and the table of operations" width="460">

Every study and name in these pictures is made up.

## Download

Chronus runs on Windows only. There is nothing to install.

1. Open the [latest release](https://github.com/matheus-sancha/Chronus/releases/latest)
   and, under *Assets*, download `chronus-<version>-windows-x64.zip`.
2. Unzip the entire folder anywhere on your PC, for example `C:\Chronus`. Keep
   all the files together: `chronus.exe` needs the ones beside it.
3. Open `chronus.exe`.

The first time, Windows may say **"Windows protected your PC"**. Click **More
info**, then **Run anyway**. It appears because the program is not yet
code-signed, which is how Windows recognises a publisher.

**Your data stays on your PC.** There are no accounts and no sync, and nobody else
can see your studies. That also means nobody else has a copy: use **Settings →
Back up** to save one file with everything, and keep it somewhere else.

**To update**, back up, then unzip the new version over the old one. Your studies
are not in the program folder, so they are kept.

The app speaks English, Portuguese and Spanish. The illustrated manual is in
[English](docs/MANUAL-en.md) and [Portuguese](docs/MANUAL-pt.md); it also comes in
the zip, and **Settings → Manual** opens it.

## For people working on the code

Chronus is a local-first Flutter app: no accounts, no cloud sync, no server.
Timing is **per-operation and concurrent**: each operation is an independent,
pausable timer, so two operators on one assembly (or man + machine) can be
captured at once.

### Status

**Windows v1.0.0.** Phases 1–8 of 9 complete (Foundations, Structure, Core,
Analysis, Export, Windows operation, Sampling Study, cross-study comparison).

Phase 6 (Licensing) is **skipped** — the Windows version is an open download
with no accounts or activation, so there is nothing to gate. Windows operation
([`docs/DESIGN.md`](docs/DESIGN.md) §10) was inserted in its place: build identity, a diagnostics log, an in-app feedback
channel, recovery for runs left timing, automatic database snapshots, remembered
window geometry, and keyboard timing. Sampling studies run in tests, with
statistics, sample-size adequacy and their own exports; studies can be compared
against each other ([`docs/DESIGN.md`](docs/DESIGN.md) §11).

**Phase 9 (Polish) is next** — video attachments, iPad layouts, finalizing
pt/en/es, and the optional backup folder ([`docs/DESIGN.md`](docs/DESIGN.md)
§10.8). It gates the first App Store release, a milestone of its own; the
Windows version does not wait for it ([`docs/DESIGN.md`](docs/DESIGN.md) §8.3).

### Platforms

| Platform | State |
|---|---|
| Windows | Built and distributed to users today |
| iOS | Project scaffolded; needs an Apple Developer account to ship |
| Android / macOS / web | Out of scope by design |

Web is not merely unbuilt: the data layer uses `dart:io` and native SQLite in
ten files, so it would be a port, not a build flag.

### Getting started

```bash
flutter pub get
flutter run -d windows
```

Requires the Flutter SDK matching `environment.sdk` in `pubspec.yaml`
(Dart ^3.12.2; developed against Flutter 3.44.6).

### Common tasks

```bash
flutter analyze
flutter test                                  # 368 tests

dart run build_runner build --delete-conflicting-outputs   # Drift + Riverpod
flutter gen-l10n                                           # ARB -> AppLocalizations
```

Generated output (`*.g.dart` and `lib/src/l10n/generated/`) **is committed on
purpose**, so CI needs no code-generation step.

CI ([`.github/workflows/ci.yml`](.github/workflows/ci.yml)) runs
`flutter analyze` and `flutter test` on every pull request and every push to
`main`, with Flutter pinned to 3.44.6. The tests run twice, with `TZ=UTC` and
`TZ=America/Sao_Paulo`, because exports write local wall-clock times; run them
the same way locally when you touch timestamps:

```bash
TZ=UTC flutter test
TZ=America/Sao_Paulo flutter test
```

The same workflow has a Windows job that only runs when started by hand
(Actions → CI → Run workflow). It runs `flutter build windows --release`, then
`tool/package_windows.ps1`, and uploads the zip users get as an artifact. So
both a release and a check of a dependency change on Windows need no Windows PC.
Once the current version is tagged, the packaging step fails by design until the
version is bumped; the build step still says whether the app builds.

### Packaging a release

A release is a zip users can unzip and run — no installer, no store, no code
signing. `tool/package_windows.ps1` makes it, on GitHub or on a Windows PC. It
bundles the three Visual C++ runtime DLLs, which Flutter links dynamically and
which are *not* part of the build output, so without them the app fails to start
on a PC that has never had Visual Studio installed.

To release a version ([`docs/DESIGN.md`](docs/DESIGN.md) §10.1):

1. Set `kBuildLabel` in `lib/src/app/build_info.dart` to the version
   (`1.0.1`) and `version:` in `pubspec.yaml` to match (`1.0.1+2`); merge that
   to `main`. Settings shows the label, so it is what users report.
2. On GitHub, open Actions → CI → Run workflow and run it on `main`. When it
   finishes, download the artifact `chronus-windows-release-<commit>` from the
   run's page within 14 days. GitHub wraps artifacts in a zip of their own:
   unzip it once to get `chronus-<version>-windows-x64.zip`, the file users get.
   The *Package the zip* step's log shows its SHA-256.
3. Open Releases → Draft a new release. Create the tag `v<version>` with the
   commit from the artifact's name as its target, attach
   `chronus-<version>-windows-x64.zip`, and publish. The workflow never tags or
   publishes by itself.

To build the zip on a Windows PC with Visual Studio instead, replace step 2 with
this, on a clean checkout of the commit:

```powershell
.\tool\package_windows.ps1
```

It builds, then writes `dist\chronus-<version>-windows-x64.zip`. Either way, the
script refuses if the tag `v<version>` already exists.

The previews before 1.0.0 were labelled by date and tagged `previa/<date>`; a
label that is not a version still gets those names.

iOS builds go through [`codemagic.yaml`](codemagic.yaml) on a macOS runner,
since this project is developed on Windows. Three placeholders in that file
need filling once an Apple Developer account exists.

### Where data lives

| | |
|---|---|
| Windows | `%APPDATA%\com.matheussancha\chronus` |
| iOS | App documents directory (so iCloud backs it up) |

Windows deliberately avoids the documents directory: OneDrive's Known Folder
Move redirects it into a sync root, and a sync client uploading a live SQLite
file and its `-wal` sidecar mid-write can corrupt the database. See
[`lib/src/data/app_directory.dart`](lib/src/data/app_directory.dart).

Two safety nets, aimed at two different failures
([`docs/DESIGN.md`](docs/DESIGN.md) §10.5). Settings → Back up writes a
`.chronus` bundle (zipped database + media) that restores on any machine — that
one covers losing the PC, and the user has to ask for it. Separately, a silent
database snapshot is taken once a day at launch and three are kept; those cover
our own bugs and never leave the machine. Both restore from Settings → Data.

### Documentation

| Document | What |
|---|---|
| [`docs/DESIGN.md`](docs/DESIGN.md) | Design spec — every decision with its rationale and the alternatives rejected |
| [`docs/MANUAL-pt.md`](docs/MANUAL-pt.md) · [`-en`](docs/MANUAL-en.md) | User manual, illustrated |
| `docs/MANUAL-*.html` | Self-contained manuals that ship in the zip; Settings → Manual opens them |

Read [`docs/DESIGN.md`](docs/DESIGN.md) before changing behaviour. It records why
things are the way they are, so changes get made with eyes open.

### Layout

```
lib/src/
  app/         routing, theme, shell
  common/      shared widgets and formatting
  data/        Drift database, schema, storage paths
  features/    projects · catalog · templates · studies · analysis
               export · media · backup · diagnostics · settings
               (each: data/ -> application/ -> presentation/)
  l10n/        ARB files (pt-BR, en, es) + generated localizations
```

### Dev tools

Not named `*_test.dart`, so a normal `flutter test` skips them — they assert
nothing, they render.

```bash
flutter test test/sample_export.dart    # PDF/XLSX over a realistic study
flutter test test/sample_gantt.dart     # timeline Gantt to PNGs
flutter test test/manual_screens.dart   # manual screenshots from real widgets
flutter test test/readme_screens.dart   # this README's pictures, from the real app
flutter test test/generate_app_icon.dart # app_icon.ico from the mark
dart run tool/build_manual_html.dart    # manuals -> self-contained HTML
dart run tool/generate_alert_sounds.dart # regenerate assets/sounds/*.wav
```

`readme_screens.dart` writes `docs/images/` and shares its fixture with
`manual_screens.dart`. Its `export.png` is a page of a real PDF export, so
redrawing that one needs `pdftoppm` (poppler); without it, it is left as it is.
The running clock makes `timing.png` differ a little on every run.

The alert sounds are committed, so the generator runs only when they need
changing — it exists so they stay reproducible and licence-free rather than
being mystery binaries.

`test/live_backup_check.dart` round-trips a **copy** of a real app directory
through a `.chronus` bundle; see the header for usage.

### Localization

pt-BR, English and Spanish from day one — no hard-coded strings. Locale drives
number and date formatting (decimal comma vs. point). Add strings to all three
ARB files under `lib/src/l10n/`, then run `flutter gen-l10n`.

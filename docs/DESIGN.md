# Chronus — Design Specification

_Cronoanálise (time-study) application for manufacturing engineers and technicians, for on-the-floor process analysis and comparison._

**Status:** in implementation — Phases 1–8 built (Foundations, Structure, Core, Analysis, Export, Windows operation, Sampling, Cross-study comparison). Phase 6 (Licensing) is **skipped on Windows** (§6); Windows operation (§10) is **complete**. Phases 7 and 8 are specified in §11 and shipped together (§11.11) in the `2026-07-29b` drop. **Windows v1.0.0** (§8.3) carries the redesign: the MS Engineering Labs look (§7.1), the sidebar shell and study tabs (§12.1–§12.4), the Timing tab (§12.5), the Report that leads with its finding (§4) and the other screens (§12.6), with the fixes of 2026-12-25 (#10–#18) that no drop had carried yet. It replaces the `2026-12-26` label, which was never tagged or shipped. **Phase 9 (Polish) remains**, and gates the first App Store release (§8.3), not the Windows version.
**Last updated:** 2026-12-26

This document is the shared-understanding snapshot from the design review. Every decision below was deliberately chosen (alternatives considered and rejected); the "Rationale / alternatives" notes record why so future changes are made with eyes open.

---

## 1. Vision & scope

Chronus lets a manufacturing engineer or technician stand at a machine and, one-handed, time a sequence of operations, classify them by value-added vs. waste, compute standard times via the full cronoanálise chain, and produce credible reports and exports for analysis and record-keeping. Studies can be run once (Time Study) or repeated and aggregated statistically (Sampling Study), and compared against one another and against reference standards.

**Not in scope for v1:** work sampling (random-moment activity sampling), cloud sync, user accounts, audio/voice notes, cross-project comparison, user-defined custom metadata fields, report-layout customization, macOS, Android.

---

## 2. Platforms & technology

| Decision | Choice | Rationale / alternatives |
|---|---|---|
| Target platforms | **iOS first** (priority-one), **Windows** later. No Android, no macOS. | Core value is the on-floor stopwatch (touch, handheld). "PC" = Windows (shop-floor offices are Windows shops). |
| Form factor | **Responsive across phone → tablet → desktop**; one codebase, not a second app. | Live timing is a multi-operation table (concurrent timers, per-row controls, inline edit) — a **wide-layout-first** experience the analyst drives while observing a station on a tablet/laptop, reflowing to stacked cards on a phone. (Supersedes the earlier "one-handed iPhone stopwatch" premise — see §3.5.) |
| Tech stack | **Flutter** (single codebase) | Targets iOS now + Windows later with a production-grade desktop story. Chosen over native Swift (would require rewrites for Windows) and React Native (weaker Windows target). |
| Storage engine | **SQLite via Drift** | Domain is deeply relational; reporting/comparison need aggregation queries. Media stored as **files** in the app directory, referenced by id (never DB blobs). |
| Data safety | Device iCloud/iTunes backup **+ manual `.chronus` backup bundle** (zipped DB + media, re-importable). **No cloud sync in v1.** | Local-first with no accounts means device loss = data loss; the bundle is insurance and the iOS→Windows migration path. Cloud sync would require accounts/servers, deliberately avoided. |

**`.chronus` bundle notes (built ahead of the rest of Phase 6):**
- A ZIP of `manifest.json` + `chronus.sqlite` + `media/`. The manifest carries a **bundle format** version (layout) separately from the **schema** version (rows), because the two move at different rates.
- The database snapshot comes from **`VACUUM INTO`, never a file copy** — it is transactionally consistent without closing the live database, and folds in un-checkpointed WAL content that a raw copy would silently drop.
- **Restore is total, not a merge**, and is applied by copying the bundle's tables into the running database in one transaction (via `ATTACH`) rather than swapping the file under a live connection. No restart, no window where the open handle and the file on disk disagree.
- Validation happens **before** anything is touched, so a rejected bundle always leaves the app exactly as it was. A bundle from a newer schema is refused; an older one is migrated forward on import.
- Columns are copied **explicitly, never `SELECT *`** — a table rebuilt by a migration can have a different column order than a freshly created one, and positional copying would scramble values.

---

## 3. Domain model

### 3.1 Hierarchy

```
Project
 └─ Study (Time Study | Sampling Study)
     ├─ Operation instance (snapshot from Catalog)  ← Time Study: one test
     └─ Observation (Sampling Study only: N tests)
          └─ Operation instance (per test)

Catalog (reusable operation definitions)  ── referenced by hidden id from instances
Template (reusable ordered sequence + default settings)
```

### 3.2 Study types

- **Time Study** — one **test**: one ordered run through the operations, timed live.
- **Sampling Study** — a container of **multiple observations**; each observation is one **test**, a timed run through the same operation set, **reusing the same per-operation timing engine** (§3.5). Aggregated across tests (mean, min, max, range, std dev, coefficient of variation, % deviation vs standard).
- **"Standard vs. actual" is a comparison _view_**, shown whenever operations carry standards — **not** a separate study type.

_Alternative rejected:_ three study modes (direct / standard-vs-actual / sampling). Collapsed to two because standard-vs-actual is a view, and sampling is "run the time study K times and roll it up."

### 3.3 Operation catalog & instances

- A reusable **Catalog** of operation definitions: name, classification, subtype, **optional** standard time.
- Adding a catalog operation to a study **snapshots** its fields into a per-study **instance**, while keeping a **hidden catalog-id link**.
- Snapshot (not live reference) preserves **historical integrity**: revising a standard later must not silently mutate past studies/reports. The hidden id still enables cross-study grouping.

### 3.4 Classification taxonomy

- **Fixed top categories** (reports roll up by these — not editable): **Setup**, **Productive (Value-Added)**, **Unproductive (Waste)**.
- **Built-in waste subtypes = the full 7 wastes:** Waiting, Motion, Transportation, Over-processing, Overproduction, Inventory, Defects.
- **User-addable custom subtypes** — always _within_ one of the fixed categories, so roll-up reporting still works.

### 3.5 Timing

- **Per-operation (snapback) timing.** Each operation is an **independent timer**, started/paused/stopped/reset on its own — _not_ a single continuous cursor. This matches real cronoanálise practice: the clock is not always running, and not every instant belongs to an operation. **Dead time is counted only when explicitly attributed** to an (unproductive) operation.
- **Absolute timestamps, multi-segment.** An operation's measured time is the **sum of one or more timed segments**, each an absolute start/end epoch-millisecond pair (stored in `OperationTimeSegments`). Pause closes a segment; resume opens a new one. Absolute timestamps survive backgrounding/lock, allow post-hoc boundary editing, and avoid tick-drift.
- **Concurrency.** Multiple operations may run **simultaneously** — two operators on one assembly, or man + machine (internal-vs-external time). Therefore **total study time = wall-clock span** (first start → last stop), **never the sum** of operation times (which would double-count overlap). Simultaneous time is a first-class reporting output (Phase 4).
- **Per-operation controls:** ▶ **start** (from zero) · ⏸ **pause** (preserves elapsed; offers to log the interruption as a new _unproductive_ operation) · ⏹ **stop** (complete) · ↺ **reset** (zero & discard, confirmed).
- **Manual override.** The actual time may be **manually entered**, non-destructively: a `manualActualMs` value **shadows** the measured segment-sum (segments retained; clearing the override restores the measured value). Supports transcribing a paper study where nothing was timed live.
- **The operation list _is_ the live workspace** — add / reorder / edit / duplicate / delete operations at any time during the study, including inserting an unplanned operation mid-study (see §8.2: the build-sequence and run steps are merged into one study screen).
- A **timed / not-timed** indicator per operation (plus an in-progress state) tracks study completeness at a glance.
- **Workspace header: three figures, not one.** **Total** (wall-clock span) · **Work content** (Σ operation times) · **Expected** (Σ reference standard). Total is shown but deliberately left **uncompared**: it is a span and Expected is a sum, so their difference is meaningless the moment work overlaps or the run has gaps. Work content exists precisely so the valid sum-vs-sum comparison is on screen and the invalid one is not implied. _Showing Expected beside Total alone was rejected_ — it is the smaller change, and it invites exactly the subtraction this section says is wrong.
- **Expected sums the whole sequence**, not only the operations timed so far, so it stays a **fixed target** during a run instead of growing as work proceeds. The cost is that an operation carrying no benchmark understates it silently, so the tile discloses coverage ("5 of 7 ops") whenever any operation lacks one. _This differs from the aggregate efficiency in §3.6 on purpose_ — that sums only operations having **both** a reference and an observed time, because it answers a different question (how efficient was the work actually measured) asked after the fact rather than during the run.
- _Continuous single-cursor "one big lap button" timing rejected_ — it forces every instant onto some operation and cannot represent concurrency, pauses/interruptions, or discretely re-measured elements. (This reverses the original v1 decision, which had instead rejected snapback; the domain reality is the opposite.)

### 3.6 Reference standard & efficiency

- Each operation may carry an optional **reference standard** — a pre-existing benchmark time stored in the catalog and snapshotted onto the study operation.
- **Efficiency = reference standard ÷ observed time** (≥ 100 % = met or beat the benchmark). Reported per operation and in aggregate (Σ reference ÷ Σ observed over operations that have both).
- _The performance-rating / allowance "standard-time chain" (rating → normal → computed standard) was scrapped_ — it added ceremony without matching how these studies are actually read. Observed-vs-reference and efficiency are the deliverable.

**Pace alerts** — the reference standard is also watched live, not only reported afterwards.

- An operation carrying a standard turns **amber** (signal) as it approaches and **red** (danger) once past it (§7.1), and sounds two cues distinguished by **contour** (rising on approach, falling past) — contour survives a noisy floor and a cheap speaker, where two similar beeps would not. Operations **without** a standard are never coloured and never sound.
- **Warning window = `min(30 s, 10 % of the standard)`.** The 30 s is a **cap, not a floor**, and that is the entire point. _A floor was rejected_: any operation shorter than the constant would then warn at or before its own start, and element-level cronoanálise operations are routinely under 30 s. As a cap the window is always a tenth of the operation, so it can never precede the start, while a two-hour operation still gets a tight "ready to press stop" cue rather than a distant schedule warning. **Do not flip this to a floor** without re-reading this bullet.
- **Alerts are latched** — at most two sounds per operation — and the latch clears **only on reset**, the one control that actually zeroes the clock. Two consequences follow deliberately: resuming a finished overrun is **silent** (the crossing already happened), and the first evaluation after mount records state **without sounding**, so returning from the report or relaunching never replays a crossing that occurred off-screen. At most one sound per frame, "over" outranking "approaching", so the simultaneous crossings this app exists to capture produce one alert rather than a burst.
- **Colour is not latched** and is not mutable — it reflects observed-vs-reference for running *and* finished operations, so a missed or silenced cue still leaves a trace and a finished study can be scanned for overruns at a glance.
- **Sound via `audioplayers` + generated assets**, not `SystemSound.play`. _The platform sound was rejected_: it is one fixed tone that cannot tell the two events apart, the Windows "No Sounds" scheme silences it outright, and it is a documented no-op on iOS. The assets are generated by `tool/generate_alert_sounds.dart` rather than sourced, so they stay reproducible and licence-free.
- Muting is a persisted setting (`AppSettings.alertSoundsEnabled`, schema v4, default **on** so an existing database gains the feature rather than silently opting out).

### 3.7 Templates

- **First-class entity:** an ordered list of catalog-operation references + the default study type. **No measured data, ever.**
- Instantiating a template **snapshots** the sequence into a new study.
- **"Save as template from study"** strips measurements, keeps sequence + settings.
- No built-in starter **templates** — but the **catalog is seeded** (§9, 2026-07-28). The first person to build a real sequence turns it into a template with "save as template from study", which is a better template than any we could guess.

### 3.8 Notes & media

- **Media: photos + short video.** Video lands in Phase 9 (§8.2), so Windows v1.0.0 ships photos only. **Audio/voice notes deferred to v2.**
- Stored as **local files** referenced by id.
- Attach at **operation-instance / study / per-observation** levels.
- Exports **embed photos**; **video is flagged as in-app-only** (cannot embed in PDF/XLSX).

### 3.9 Study header metadata

- **Name** (required), **date/time** (auto, editable), **Analyst** (defaults from settings).
- Optional: **Part/Product, Process/Operation, Machine/Workstation, Line/Cell, Operator, Shift, Work Order Number**.
- **Process Type** — editable **seeded single-select picklist**; seed values: _Machining, Cladding, Welding, Assembly & Testing, Inspection, Bending_.
- Study-level free-form notes.
- Fixed field set for v1 (no user-defined custom fields).

---

## 4. Reporting

**In-app first** (interactive views); export is a separate artifact (§5).

**Time Study**
- **The screen leads with the finding** _(2026-12-26, issue #33)_: the value-added ratio as the page's largest figure, "of the cycle adds value" under it, and under that, in danger, **the largest waste**: the Waste Pareto's top entry, its subtype and its time. Beside it, the category roll-up bar with its legend inline (category, time, share). Then one row of figures (elapsed, work content, simultaneous, unattributed, efficiency) divided by hairlines (§7.1), then the timeline, the Pareto and the operations table.
  - _Why:_ the old screen opened on six equal tiles, so the one number a colleague takes to a meeting sat fifth in a row of figures that explain it. The figures are all still there, with the same numbers; only their order and weight changed.
  - **A study with no waste shows no waste line**, rather than one saying there is none: the headline then says all there is to say. The Pareto is left out the same way.
  - The largest waste is named by **subtype** (Waiting, Motion…), not by operation, because that is what the Pareto ranks; the operation is one row down in the table.
- Summary figures: **elapsed** (wall-clock span), **work content** (Σ operation times — counts overlap twice), **simultaneous** (time with ≥2 operations running), **unattributed** (span covered by no operation), value-added ratio, **efficiency %**. They reconcile: `elapsed = covered + unattributed`.
  - _Simultaneous is swept from the segment intervals, **not** `work − elapsed`_ — that identity holds only when the run has no gaps, and goes negative once gaps exceed overlap.
- Operation breakdown table: observed / reference standard / **efficiency %** (+ note & photo indicators).
- Category roll-up: % Setup vs. Value-Added vs. Waste (by work content).
- **Timeline: a wall-clock Gantt** — one row per operation in **planned-sequence order** (so rows line up with the breakdown table), blocks at their true timestamps. Concurrency reads as vertically aligned bars, unattributed dead time as whitespace, pauses as gaps within a row.
  - Total block width always equals the operation's **reported** time, so chart and table can never disagree: an override longer than measured extends past the evidence, one shorter trims from the end, and an operation with no segments is laid out after the clock ends.
  - Anything **not backed by a measured segment is hatched**, so an overlap involving it reads as unverified rather than observed. Hatching is diagonal lines, not a lighter tint — a tint is indistinguishable from solid in greyscale print.
  - A study with **no live timing at all keeps a relative axis** (`0:00…`) rather than inventing clock readings.
  - _Rejected: order × duration._ Laying operations end-to-end by duration made the strip's width sum to work content under an axis labelled elapsed, and hid concurrency, gaps and pauses entirely.
- Waste Pareto: time by waste subtype, ranked.

**Sampling Study**
- Per-operation statistics across observations: mean, min, max, range, std dev, coefficient of variation.
- **Sample-size adequacy** — given observed variability and chosen confidence/precision, how many observations are needed and whether you're there. (Key cronoanálise deliverable, retained.)
- Reference comparison: mean vs. reference standard + efficiency; variability/consistency flags.

**Cross-study comparison (v1)**
- Operations matched by **catalog id** (unmatched excluded).
- Compares each operation's **representative time** (Sampling → mean; Time → observed) + efficiency vs reference standard.
- Presentation: **side-by-side table** (operations × studies) + **per-operation trend over time** (ordered by date).
- **Mixed study types allowed.** **Scoped within a single Project** for v1 (cross-project later).

---

## 5. Export

Two formats, two jobs:

- **PDF = presentation artifact.** Study header metadata, report tables, charts (Pareto / roll-up / trend rendered as images), embedded photos. **Single fixed template. No branding/logo in v1.**
- **XLSX = analysis artifact.** Multi-sheet: Summary, Operations, **Segments** (one row per measured segment — the raw evidence; a paused operation appears as two rows), plus raw Observations + Statistics for sampling. Numbers, not pictures.
  - The Segments sheet carries exactly the intervals the Gantt draws and `simultaneousMs` is swept from, so **the reported overlap can be recomputed downstream** and cross-referenced against machine logs. Fabricated (manual-override) time is deliberately absent — it is not a segment.

- Exportable at **study level** and **cross-study-comparison level**, both formats.
- Destination: **iOS → native share sheet**; **Windows → save-file dialog**.
- Locale drives number/date formatting (decimal comma vs. point).

**Implementation notes (Phase 5):**
- PDF charts are drawn as **native PDF vector widgets**, not rasterized screenshots — sharper, and it keeps the builder free of any widget tree so it is unit-testable.
- **Screen and PDF render the same Gantt**, sharing tick computation (`timelineTicks`) so the two artifacts can never label the same chart differently. PDF rows are chunked with a repeated axis, so a long study breaks between rows rather than overflowing a page.
- The built-in PDF fonts cover **Latin-1** (all of en/pt-BR/es) but silently drop typographic punctuation; `pdfSafeText` folds those to ASCII on the way in. Shipping a Unicode font asset is the fix if a non-Latin-1 language is ever added.
- XLSX durations are written as **numeric decimal seconds** (formatted strings would be dead text in a spreadsheet); sheet names stay untranslated so downstream formulas survive a language change.

---

## 6. Monetization & licensing

- **One-time purchase.**
  - **Free:** 1 project, 3 studies, **no export**.
  - **Paid (Chronus Pro):** unlimited projects/studies + export.
- **iOS mechanism:** single **non-consumable StoreKit IAP** + **Restore Purchases** (Apple requires IAP; no accounts, no server). Free tier _is_ the trial — no separate trial.
- **Per-platform licensing.** No cross-platform single license in v1 (would force accounts).
- **Gating = simple local checks** (count projects/studies, block export). Acceptably bypassable for this market.

**Windows licensing is dropped, not deferred (2026-07-26).** The Windows audience is internal — colleagues at one company, handed a zip — and is expected to stay that way. So there is no free/paid split on Windows, no gating code, no license key and no Microsoft Store IAP: everything in this section applies to iOS only. _This is a stronger statement than "deferred" on purpose_ — a deferred decision invites someone to pick it up, and building gating for an audience that will never be charged is pure cost. §9's open item stays open indefinitely rather than being resolved.

**Still dropped, for a different reason (2026-12-26).** Windows v1.0.0 is a public download, so the audience is no longer internal. The decision stands because the Windows version is an open download with no accounts or activation: there is nothing to gate.

The knock-on effect is that **Phase 6 of §8.2 largely evaporates on Windows**: its backup bundle was built early and its StoreKit half does not apply, so the phase is skipped rather than reordered.

---

## 7. Localization & presentation

- **Languages at launch: pt-BR + English + Spanish.** Full i18n from day one (Flutter `intl` / ARB; no hard-coded strings). Locale drives number/date formatting.
- **Time storage:** integer **milliseconds** (from timestamps — exact).
- **Entry/display units:** **seconds** (default) + **decimal minutes**. (Centesimal minute not needed.)
- **Reports** use a **dynamic `HH:MM:SS.D`** format — tenths of a second, collapsing leading empty units (e.g. `4.3`, `1:15.2`, `1:02:05.4`).

### 7.1 Look _(2026-12-26)_

The app wears the **MS Engineering Labs** light theme, the look FlowMap ships, so the tools a colleague moves between read as one family. Values live in `lib/src/app/tokens.dart`; `lib/src/app/theme.dart` puts them in Material's roles.

| Token | Value | Used for |
|---|---|---|
| ground | `#f6f7f8` | the page |
| surface | `#ffffff` | cards, dialogs, menus, inputs, the running row |
| surface-2 | `#eceef0` | the chosen one of a set |
| line | `#d6dade` | hairlines |
| ink | `#0f1113` | text; the fill of a view's one main button |
| ink-muted | `#58616b` | secondary text |
| danger | `#b3261e` | errors, destructive actions, **unproductive**, a time past its standard |
| gain | `#167346` | **productive**, a figure that improved, an adequate sample |
| signal | `#a07f00` | **setup**, a time approaching its standard |

- **Every colour is written, none derived.** The first theme was `ColorScheme.fromSeed` on a placeholder teal, which tinted every surface and let Material invent a secondary and tertiary nobody chose. With a neutral brand, the only hues on screen are ones that mean something.
- **Inter for every word and number**, bundled (`assets/fonts/InterVariable.ttf`, OFL, licence beside it) so the look does not depend on what a PC has installed. Every text role has **tabular figures**, so a column of times lines up without each table asking.
- **2 px corners** on everything that has one. **Layers are told apart by a hairline or a step in the surface, never a shadow**: elevation is off component by component, and a figure strip is divided by hairlines rather than set on grey cards.
- **A category is a small square** in its colour beside a name — never a circle or a check, which read as a state. The category colours are the three tokens above everywhere they are drawn on screen. **The exports keep their own colours** (amber `#f59e0b`, green `#16a34a`, red `#dc2626`): a printed report is not the screen, and changing it is not part of the look.
- **Light only.** A dark theme is not designed yet; the old one followed the OS and was still the teal seed, so it was removed rather than left to bring the teal back on a PC set to dark mode.
- **The mark** is a stopwatch drawn as a C: a three-quarter ring open at the top right, a crown, and a hand from the hub into the opening. It is drawn from geometry (`lib/src/app/chronus_mark.dart`, `ChronusMark`) rather than bundled as an image, so one source gives the ink mark beside the word "Chronus" and the Windows icon: the light mark on an ink rounded square, at 16, 24, 32, 48 and 256 px, written by `test/generate_app_icon.dart`. The window title stays "Chronus".

---

## 8. Build sequence & release plan

### 8.1 Validate before building (the core bet)

The single most-unvalidated assumption is the **live timing interaction**: **can an analyst observing a station capture per-operation times accurately — including _concurrent_ operations (two operators, or man + machine), pauses/interruptions, resets and corrections — on the device actually in hand, without fumbling?** Validate this _first_, cheaply:

1. **Functional timing spike** — a mini study-workspace **in Flutter** (the real stack, so timing code carries forward) exercising **only**: the per-operation segment engine, concurrent timers, pause → log-interruption, reset, manual override, and inline add/reorder. Test on a **real study** on the device the analyst will really use.
2. **Low-fi Figma clickable flow** — catalog → study workspace → reports — to validate information architecture before building those screens.

> **Note (2026-07-20):** the original core bet was "does a _one-handed, one-big-button lap stopwatch_ feel right." Domain review with the practitioner rejected that model — real time studies are per-operation, concurrent, and pausable (see §3.5) — so the first lap-stopwatch spike validated the **wrong** model and is superseded.

### 8.2 Phased build (each phase leaves the app runnable)

1. **Foundations** — Flutter project, Drift schema, i18n scaffold, navigation, settings.
2. **Structure** — Projects/Studies CRUD, operation Catalog, sequencing, Templates.
3. **Core** — the **study workspace** (one merged screen): per-operation timing engine (multi-segment, concurrency, pause/interruption, reset, manual override), inline add / reorder / edit / duplicate / delete, notes + photos. Retires the separate sequence screen.
4. **Analysis** — Time Study report: observed-vs-reference, **efficiency**, category roll-up, **timeline**, waste Pareto, incl. elapsed-vs-simultaneous totals from concurrent timers.
5. **Export** — PDF + XLSX.
6. ~~**Licensing** — StoreKit IAP + gating + backup bundle.~~ **Skipped on Windows** (§6): the backup bundle shipped early, and the rest is iOS-only work that cannot be done without an Apple Developer account.
6b. **Windows operation** (inserted 2026-07-26, §10) — build identity, diagnostics log, feedback channel, abandoned-run recovery, automatic snapshots, window geometry, keyboard timing. **Complete.**
7. **Sampling Study** — repeat engine + statistics + sample-size adequacy. Decisions in **§11**. **Complete.**
8. **Cross-study comparison.** Decisions in **§11**; ships in the same drop as 7 (§11.11). **Complete.**
9. **Polish** — video, iPad layouts, finalize pt/en/es, **the optional backup folder (§10.8)**.

**Why 6b comes before 7.** Sampling Study is "run the Time Study K times" (§3.2) — it is built directly on the study workspace and reuses its timing engine. Real use had not touched that workspace when this order was written, so building Sampling first risks building it twice: any interaction change that the first real studies force would then land in two places instead of one. Hardening the workspace, and being able to *hear* about it, comes first. _Continuing straight to Phase 7 was rejected_ for that reason, not for lack of demand — Sampling is the most-asked-for missing feature.

### 8.3 Release

Two milestones, decided 2026-12-26:

- **Windows v1.0.0 = what `main` ships on 2026-12-26:** Phases 1–8 (§8.2), with Licensing skipped on Windows (§6), and the 2026-12-26 redesign (§7.1, §12). Later Windows releases bump the version (§10.1).
- **The first App Store release is its own, later milestone,** still gated as before: all of Phases 1–9 (Time Study + Sampling + Cross-study comparison + export + licensing + three languages), and only **after** the stopwatch spike and Figma flow have validated the concept.

**Why split them.** The old rule made v1 the first public release, on the App Store, and so gated it on all nine phases — which left the Windows build named as a preview however finished it was. The Windows build is complete for the users who run it: every phase that applies to Windows is built, and Phase 9 is mostly iOS/iPad polish (iPad layouts, video, finalizing the languages) plus the optional backup folder (§10.8), a gap the automatic snapshots already narrow. _Rejected: a preview now and v1.0.0 after a trial period, and v1.0.0 only after Phase 9_ (the old rule).

---

## 9. Open items (deferred, not blocking)

- ~~Windows licensing mechanism~~ — **closed by dropping it** (§6). Windows was internal-only then; it is a public download since 2026-12-26, and stays unlicensed for the reason §6 gives.
- ~~Whether to ship starter/built-in templates~~ — **closed 2026-07-28 by seeding the catalog instead.**

  The item blamed templates for a problem the **catalog** caused: you cannot time anything without operations, and templates are a convenience on top. Conflating the two is why it stayed open.

  §3.7's "ship nothing" was right for the App Store, where generic starter content is noise to an unknown audience. §6 made Windows internal-only — one known company — so the content can be *exactly* right rather than merely plausible, which is the same reasoning that already put _Cladding_ and _Bending_ in the Process Type picklist rather than a generic list of industries.

  _2026-12-26:_ Windows v1.0.0 is a public download, so the catalog is no longer aimed at one known audience. It stays: it is short and deletable.

  - **The list lives in one file** (`starter_catalog.dart`) and is the only part of Chronus specific to the people using it. Kept short on purpose: the job is getting someone from a cold install to a running stopwatch, not modelling the whole shop.
  - **No reference standards are seeded.** A benchmark nobody measured would flow into efficiency figures and pace alerts (§3.6) as though it meant something, and a wrong standard is worse than none.
  - **Subtypes are matched by name, not id** — the 7 wastes carry generated ids, and on an upgrade they already exist with ids no constant could know. An unmatched name yields a null subtype, which still rolls up by category and only costs the Pareto bar.
  - **The subtypes the list needs are seeded alongside it** _(2026-07-29)_. The real cycle the catalog came from spends most of its unproductive time on **tool changes** and **inspection**, and neither is one of the 7 wastes — so every one of those operations landed with a null subtype and the waste Pareto, the report they exist to feed, came out empty of exactly the two bars worth looking at. §3.4 allows custom subtypes inside the fixed categories, which is the mechanism; this is the starter content using it.

    Both sit under `unproductive`, which is a claim worth stating: neither changes the part, so neither is value-added — inspection proves the work was right rather than doing it, and a tool change is the machine not cutting.

    They are seeded **not built-in**: §3.4 reserves that flag for the 7 wastes, and it also leaves these deletable, as content we offer rather than taxonomy we impose. And they are seeded **only where no subtype of that name exists** — a colleague may already have authored "Inspection" themselves, and a second one would split their waste Pareto in two.
  - **The catalog is deduplicated; the repeats belong to a sequence.** A cycle that inspects after every tool pass holds one `Inspection` in the catalog and references it four times — the ordering and the repeats are a property of the study, not of the definition. What that costs is paid in §11.9: a comparison has to sum those four occurrences rather than pick one.
  - **Seeded when the catalog is empty, on create *and* on upgrade**, deliberately outside the version guards: the colleagues already running Chronus are precisely the ones with an empty catalog, and gating on a schema version would reach only future installs.
  - **Two guards, both needed.** The catalog must be empty, so nobody who has authored their own is handed a pile of ours; and `AppSettings.starterCatalogSeededAt` must be null, which is what makes a deliberate "I emptied this" survive the next drop. The empty check alone would refill it every time. The flag records that the offer was *made*, not that the rows still exist — so it is set even when seeding is skipped.
- Audio/voice notes (v2).
- Cross-project comparison (post-v1).
- Cloud sync / accounts (explicitly out; revisit only if demanded).
- **Validating §8.1's core bet with words-only feedback.** The unvalidated assumption is whether an analyst *fumbles*; a written report cannot show that. The in-app feedback channel (§10) is the only signal carrying it, which is thinner than watching someone work.
- **Stale drops.** Nothing tells a user a newer zip exists. Tolerable only at this scale, because drops can be announced by hand.

---

## 10. Windows operation

_Added 2026-07-26, ahead of the first handout to colleagues (2026-07-27)._

Everything above is about what the app computes. This section is about a build that leaves on a zip and is used where nobody is watching — the failure modes are different, and the plan had nothing to say about them because it was written iOS-first.

The governing fact: **feedback arrives as words, from people running real studies alone.** Words carry no stack trace and no version number.

### 10.1 Build identity

- The build is named by a **label** in one constant (`kBuildLabel`, `lib/src/app/build_info.dart`), shown in Settings so a user can read it aloud, and **parsed by `tool/package_windows.ps1`** for the zip name and the tag — so the string on screen and the name on disk cannot disagree.
- **Releases are versioned from 1.0.0** (§8.3). The label is the version, kept equal to the version name in `pubspec.yaml` (`test/build_info_test.dart` fails when they differ); the zip is `chronus-<version>-windows-x64.zip` and the packaged commit gets a **`v<version>` git tag**, which is what turns a reported version back into code.
- **The previews before 1.0.0 were named by date** (`2026-07-27`; a second drop the same day got a letter suffix, `2026-07-29b`), zipped as `chronus-previa-<label>-windows-x64.zip` and tagged **`previa/<label>`**. The script still names any label that is not a version that way, so those tags keep leading back to their code.
- The script **refuses to package** when the label's tag already exists, or when the working tree is dirty (`-AllowExistingTag` / `-AllowDirty` to override): both would make the label a lie.
- **GitHub builds the release zip (2026-12-26).** The hand-started Windows job in `.github/workflows/ci.yml` runs that same script, with no overrides, and keeps the zip as an artifact; a person then publishes the release and its tag. A release needs no clone, Flutter or Visual Studio on anyone's PC, and the zip comes from a known commit. Running the script locally stays as the alternative. _Rejected: the workflow tagging and publishing by itself._ It would need write access to the repo, and handing a build to users stays a person's decision.
- _Rejected: `package_info_plus` reading pubspec's version._ A plugin and an async platform call for a string a constant holds, and the script would still need something to parse. _Rejected: `--dart-define` stamping._ Dev runs go anonymous, no test can pin the value, and forgetting the flag once produces an unidentifiable zip.

### 10.2 Diagnostics log

`log.txt` in the app data directory, offered to the user as a single file via **Settings → Save diagnostics**, named `chronus-log-<label>-<machine>.txt` so files arriving from several colleagues are not all called `log.txt`.

- **Three error hooks, not one.** `FlutterError.onError`, `PlatformDispatcher.onError`, **and a Riverpod `ProviderObserver`**. The third is the important one: ten screens render a failed provider as `Center(child: Text('$error'))`, so the failure class users are most likely to hit never touches the framework handler.
- **Session header** (build, host, OS, locale) plus a `db` line from the database's own `beforeOpen` carrying schema version and whether this launch created or upgraded it. "Fresh install or upgrade?" answers a surprising share of reports on its own.
- **Thin breadcrumbs:** route changes and `timer.start/pause/stop/lap/reset/override`, carrying **ids only, never text the user typed**. That keeps the file something a colleague can forward without wondering what else is in it, and still enough to reconstruct a run's shape — including the concurrency and pauses that are hardest to describe in words. `timer.reset` and `timer.override` are logged precisely because they destroy or fabricate evidence.
- **Appended immediately, never buffered**, because the lines worth having are the ones written just before a crash. **Trimmed at startup** past ~1 MB, cutting only at session boundaries. _Resetting the log at launch was rejected_: after a crash the user relaunches, so a reset destroys exactly the session that mattered. _Rejected: one file per session_ — the user is then asked to choose, and will send the clean one.
- **Never throws.** Every failure inside the logger is swallowed; a logger that can take the app down is worse than none.

### 10.3 Feedback channel

A text field in **Settings** and in the **study workspace's overflow menu**, appending stamped entries to `feedback.txt`, which rides along inside the saved diagnostics file.

- In the workspace because **friction is felt during a run and forgotten by the time anyone opens Settings**. Timing is database-backed, so opening the dialog mid-run stops nothing.
- One file to ask for, and nothing lost if the user never gets around to messaging anyone that day. _Rejected: clipboard-only_ (exists until the next Ctrl+C) and _`mailto:`_ (needs a configured mail client, and cannot attach the log).

### 10.4 Abandoned runs

§3.5's absolute timestamps mean an open segment keeps counting from its original start. That is right for backgrounding on iOS. On Windows **closing the window is how you leave**, so an operation started at 16:40 and abandoned reads sixteen hours the next morning — and the fiction is indistinguishable from measurement: it flows into the report, the wall-clock span, the simultaneous sweep, the Gantt and the XLSX Segments sheet **unhatched**, because it is a real segment.

- At launch, open segments raise a **non-dismissible prompt** naming how many operations and since when. Not a silent repair: only the analyst knows whether a long machine cycle is legitimately still running.
- The recovery action **deletes the open segment**. §5 already settled the principle — "fabricated time is deliberately absent; it is not a segment" — and a segment whose end was never observed is fabricated by that same standard. _Closing it at `now` and flagging it was rejected_: it persists the fiction as evidence, and a flag cleared without looking (or an export taken before looking) puts a sixteen-hour interval in the Segments sheet indistinguishable from real measurement.
- Other segments of the same operation survive, so an operation paused twice then abandoned keeps what really was measured; one left with none returns to pending, and the analyst re-times it or enters a manual override.

### 10.5 Automatic snapshots

`app_directory.dart` is explicit that on Windows the manual `.chronus` bundle is the *only* safety net — and it requires a colleague to remember, in Settings, to do a thing with no immediate benefit. Nobody will. So there are now **two nets aimed at two different failures**:

| | `.chronus` bundle | Automatic snapshot |
|---|---|---|
| Protects against | losing the machine | **us** — a bug or bad migration |
| Contents | rows **+ photos** | rows only |
| Trigger | the user, deliberately | silent, once a day at launch |
| Leaves the PC | yes, that's the point | no |

- **Database-only, on purpose.** Photos are immutable once written and no migration touches them, so they are not at risk from the failure this protects against — and copying the photo library three times over would cost orders of magnitude more disk to guard something safe. 132 KB per snapshot today; three kept.
- **`VACUUM INTO`, as with the bundle** (§2): transactionally consistent against a live database, folds in un-checkpointed WAL content, and emits a single file with **no `-wal` sidecar to go stale beside it**.
- **Silent.** No prompt, no nag, never blocking a launch, and it cannot fail one — whether it ran goes to the diagnostics log, so a data-loss report can be answered with "there is a copy from yesterday" instead of a guess. _A "you haven't backed up in 14 days" banner was rejected_: it is the same ask the user is already ignoring, only louder, and it makes them responsible for our bugs.
- **Restore leaves `media/` alone** — deliberately asymmetric with the bundle's `_replaceMedia`, which deletes the media directory outright. A snapshot holds no photos, so wiping media would destroy the user's entire library to roll back some rows. Left alone, the files on disk are a superset of what the restored rows reference: a photo added since the snapshot becomes unreferenced clutter, one deleted since renders as a broken thumbnail. Both are strictly better than losing the library.
- **Restoring never consumes the snapshot** — a copy is what gets migrated and read, because `_migrateToCurrentSchema` opens the file writably and a restore point must survive being used.
- **Ordering comes from the timestamp in the file name, never mtime.** Copying a folder resets modification times, and users do move this directory between PCs; mtime ordering would then prune the wrong files or decide a snapshot was not due when it was. The name is the only record of when a snapshot was really taken. It also means a stray `.sqlite` dropped in the folder is ignored rather than offered as a restore point.
- **Exposed as a guarded list** in Settings → Data, with the same confirmation as a bundle restore. _Leaving them invisible was rejected_: recovery would then mean walking someone through replacing `chronus.sqlite` in `%APPDATA%` **and** remembering to delete the `-wal` and `-shm` sidecars, where a stale `-wal` beside a replaced database can corrupt it. One button removes that footgun.

### 10.6 Window geometry

Windows does not remember a window's size, position or maximised state for an application — the app must. Without this, every launch opened at the hardcoded 1280×720 at (10, 10) from `windows/runner/main.cpp` and began with a manual maximise, several times a day.

- Stored as a small **json file beside the database**, not in `AppSettings`: window chrome is not domain state, and it would otherwise mean a schema migration whenever a field is added. The sidebar's width lives in the same file (§12.2), so every write merges its keys rather than replacing the file. Values are **type-tested, not cast** — the file is plain text in a folder the readme tells users to open, so a hand-edited value has to be rejected rather than thrown on.
- **The maximised flag and the frame are independent.** A maximised window's bounds *are* the screen, so storing those would mean unmaximising later restores to the whole screen and the layout is quietly lost. The last unmaximised frame is kept in memory and **seeded at startup**, because a user whose very first action is to maximise has no stored frame yet — and an earlier version, lacking that seed, saved nothing at all in exactly that case.
- **Restored bounds are checked against the current displays.** A laptop undocked from a second monitor would otherwise open a window nobody can reach, which is indistinguishable from the app failing to launch. Only a title bar's worth of overlap is required, so a window straddling two screens or hanging off an edge is still honoured — users park windows like that deliberately.
- **Minimum size 900×600**, below which the timing table cannot lay out its columns.
- **`waitUntilReadyToShow` is called without its callback.** It invokes that callback *without awaiting it*, so anything asynchronous inside races the caller; the geometry work is awaited inline instead.
- **`win32_window.cpp`'s `Show()` uses `SW_SHOW`, not the template's `SW_SHOWNORMAL`.** The window is created hidden and revealed from the first-frame callback, which is what avoids both a flash and an empty window — but `SW_SHOWNORMAL` *un-maximises*, so it silently cancelled the restore. This is a deliberate deviation from the Flutter template; the reason is recorded at the call site.

### 10.7 Keyboard timing

The on-floor premise is **eyes on the machine, not on the screen**. An analyst watching a station cannot spare attention for a mouse, so the common case — a straight sequential run — is one key pressed repeatedly.

| Key | Does |
|---|---|
| `Space` | Lap: stop the running operation, start the next, gaplessly |
| `↑` `↓` | Pick a row |
| `Enter` | Start / pause the picked row; with none picked, the operation under Now timing (§12.5) |
| `S` | Stop the picked row; with none picked, the operation under Now timing |
| `Esc` | Clear the picked row |
| `A` | Add an operation (the picker) |
| `F1` | The shortcuts sheet |

- **`Space` drives the existing `stopAndStartNext`**, which closes one operation and opens the next at the *same instant*, so a run has no gap. With nothing running it starts the first operation never timed.
- **With two or more running, `Space` does nothing but say so.** Lapping is a sequential-flow action and "the current operation" has no meaning under the concurrency this app exists to capture; guessing means stopping the wrong operator's timer, which destroys evidence that cannot be recovered. Refusing is the only rule that can never do that — and it is what makes the blind press safe, because the one case that needs looking at the screen is the one case it declines to guess. _Acting on the most recently started was rejected_: under man + machine the machine timer is usually started second and runs longest, so a blind lap would repeatedly target the operation you least want to stop.
- **The rule is a pure function** (`lapActionFor` in `timing_model.dart`) returning a sealed result, so it is tested without a widget. "Do nothing" is two distinct outcomes — nothing *left* to start, versus a refusal to guess — because they mean different things to the analyst and only one says the run is over.
- **Row selection is tracked in the widget, not Flutter's focus tree, and the row controls are wrapped in `ExcludeFocus`.** `WidgetsApp` maps Space and Enter to activating the focused button, so a ▶ that kept focus after a click would turn the lap key into "press ▶ again" — silently restarting an operation instead of advancing the run. The bindings live on a `Shortcuts` widget *inside* the workspace, which is what makes them win: shortcuts resolve from the focused node upwards, so being nearer than `WidgetsApp` decides it. There is a test that clicks ▶ and then presses Space specifically to hold this.
- The cost of that choice is that `reset` and the row menu are mouse-only. Accepted: everything on the timing path has a key.
- **The keys are an addition to the buttons, never a replacement for them** _(2026-12-26)_. Every action with a key also has a visible button: on the row (§12.5) and under Now timing, which stays on screen at every height. The keys serve a user who knows the app; the buttons serve everyone else, and a colleague who has never opened F1 can still run a study.
- **`Enter` and `S` fall back to the operation under Now timing** when no row is picked _(2026-12-26, #32)_. The Timing tab's large buttons show their keys, and a key cap beside Stop is only honest if `S` stops that operation without a pick first. The fallback is exactly as safe as the lap key: Now timing names an operation only when one is running, or one is paused with nothing running, and under concurrency it names none, so `Enter` and `S` refuse with the lap key's message instead of guessing. A key cap is drawn **only while its key would act on that operation**: pick another row and the caps for `Enter` and `S` leave the buttons.
- **`A` adds an operation**, the one action the redesign gave a key that had none. It is the same letter in all three languages (Add, Adicionar, Agregar). _N for "next" and R for "retime", as the drawing had them, were not added_: Space already is "next", and two keys for one action is one too many to learn; retiming discards a time, which a stray key must not do.
- **The workspace autofocuses**, so keys work on arrival — an analyst should not have to click into the table first. Clicking a row also picks it, so mouse and keyboard agree on what "the picked row" means.
- **`F1` only, no `?`.** Typing `?` needs Shift plus a key that moves between layouts — on a Brazilian ABNT2 keyboard it is not where a US layout puts it — and a shortcut that silently does nothing on the keyboards these users actually have is worse than none. The **keyboard icon in the app bar** is what makes the sheet discoverable, and the sheet explains *why* Space goes inert under concurrency, since that behaviour reads as a bug until you know it is a refusal.

### 10.8 Optional backup folder (deferred to Phase 9)

Snapshots (§10.5) cover our own bugs, but not a dead disk — and nothing yet covers that without the user acting. A path setting (a mapped network drive, or a synced folder) that the `.chronus` bundle is written to automatically would. A *closed* bundle in a synced folder is safe; the OneDrive warning in `app_directory.dart` is about the live database and its `-wal`, not a finished zip.

**Scheduled in Phase 9, not as a 6b leftover** _(moved 2026-07-29)_. It was written here because the failure is a Windows one, and the reasoning still belongs beside the snapshots it completes — but leaving it as the one thing outstanding in an otherwise-finished phase read as unfinished work rather than a choice. It waited on purpose: automatic snapshots were the same protection at a fraction of the cost, needing no path to configure and no folder that can go missing, so they went first and this became the remaining gap rather than the urgent one.

The rationale stays in §10 rather than moving to §8.2, which carries the order and not the arguments.

---

## 11. Sampling Study & cross-study comparison

_Added 2026-07-27, from the design review that preceded implementation of Phases 7 and 8._

§3.2 and §4 say what a Sampling Study **is**; `sampling_statistics.dart` computes what it **means**. This section is the part in between — the decisions that turn "run the Time Study K times" into a thing that can be built, and cross-study comparison into a thing that can be trusted.

> The statistics layer shipped ahead of this section and cites **"§10.9"** in two places (`tables.dart`, `sampling_statistics.dart`). That section never existed; the references are to this one, and are corrected.

### 11.1 The test

**The word is "test".** One timed run through the study's operations is a **test** (pt-BR *Teste*, es *Prueba*) in the UI, the exports, these docs and the code. It was called a *pass* (*Tomada*, *Toma*) until issue #18 renamed it (2026-12-25). **The database keeps the old names**: the table is `Observations`, the number is `Observations.sequenceIndex`, and the `Studies` columns are `nextPassIndex` (§11.3) and `targetPasses` (§11.12). Renaming them would take a schema migration, and for some a table rebuild, for no difference anyone can see. So they stay, along with the Dart getters drift generates from them; the code that reads those two columns uses their names, and everywhere else the code says "test".

A Sampling Study opens on a **list of tests**, not on the timing workspace. Each row is one observation — index, time, how many operations it timed, whether it is excluded — and opening one pushes the **existing workspace, unchanged**.

- **The workspace is not modified by Phase 7 at all.** It knows about one observation and does not know that others exist: no test switcher, no rollover, no new keyboard semantics, and `lapActionFor`'s three outcomes (§10.7) keep their current meanings. This is the whole reason the test lives on its own screen — the workspace is the one screen with real use behind it, and the riskiest step of this phase (§11.10) becomes a mechanical re-key with no behaviour change.
- _Rejected: an active-test switcher inside the workspace._ It is the smaller number of taps and the worse blast radius; it puts test state into the screen that must not regress.
- _Rejected: `Space` rolling over into the next test._ It reads as the purest form of §10.7 — the entire study as one repeated keypress — but it converts `NothingToStart`, a defined no-op, into a row-creating mutation, so a stray press at the end of a run silently opens an empty test.
- **The cost is accepted and named:** a test boundary is a back-navigation and a tap, at the moment the analyst has least attention to spare, on the screen §10.7 exists to keep them off. It is **two interactions × K tests**. This is pure UI with no schema behind it, so a "finish test & start next" action stays cheap to add if real use asks for it — which is why the decision was deferred rather than taken now.

**An observation is created with the study, never lazily.** The invariant is that **a study always has at least one test**: a Time Study has exactly one forever, a Sampling Study grows more.

- Everything downstream loses its nullable-observation branch — workspace, report, Gantt, export. `_ensureObservation` disappears rather than being generalised.
- `discardRun` changes from **deleting the observation** to **clearing its instances and segments**. Better regardless: `sequenceIndex` survives, so throwing away a bad run does not renumber anything.
- Existing observations are inserted at **`sequenceIndex: 0`**, so the v6 backfill uses 0 and the label is `sequenceIndex + 1`. Getting this wrong would collide with the `{studyId, sequenceIndex}` unique key on the next test created.

### 11.2 Sequence edits across tests

`StudyOperations` is per-study and shared by every test (by design — `tables.dart`). Editing it mid-study therefore reaches backwards into tests already timed.

- **It stays editable.** §3.5 is explicit that the operation list *is* the live workspace and that an unplanned operation can be inserted mid-study; a ten-test run across a shift will certainly hit one. _Freezing the sequence after test 1 was rejected_ for that reason: an interruption in test 6 would then have nowhere to be recorded, and its time would land in `unattributed` where §3.5 says attributed dead time belongs.
- **A hole is just a smaller n.** `statisticsFor` already takes whatever times exist, so an operation added at test 4 has n=2 while its neighbours have n=5. The report **shows n per operation** so partial coverage is visible rather than inferred — the same disclosure §3.5 makes with "5 of 7 ops" on the Expected tile.
- **Deleting an operation warns with the number of tests that lose measurements.** `remove` hard-deletes and cascades through every observation, so during test 5 it destroys tests 1–4's evidence for that row. Silent is not acceptable for that.
- **An operation flagged `isUnplanned` is shown with statistics but excluded from the study-level verdict** (§11.5). An interruption timed once would otherwise pin the study at "not adequate" forever, for a row that is not part of the standard sequence.
- _Rejected: a per-test sequence._ It matches the mental model of independent tests and contradicts the schema. It also makes matching rows across tests a problem with no good key — `catalogOperationId` is null for custom and unplanned operations, `name` is editable, `orderIndex` shifts.

### 11.3 Exclusion — readings and tests

Cronoanálise discards anomalous readings before computing a mean, and nothing in the app could express that. Two levels now can, on one principle: **exclusion is non-destructive, reversible, attributed, and never automatic.**

- **A reading** (an `OperationInstance`) carries an exclusion stamp and an optional reason. **A test** (an `Observation`) carries the same, and excludes all of its readings at once — that is what an analyst actually decides when a whole run was rubbish because the line was starved, and it is cheaper than looping the reading-level flag over every row.
- Excluded readings stay in the database, stay in **that test's own Time Study report** (the test really did take that long), and stay in the **XLSX Segments sheet** — they are real evidence. They are out of the aggregate mean, deviation, CV and sample-size verdict, and **both counts are always stated** ("n 5 of 6").
- **The app may flag, it may not act.** Readings beyond ±3s can be surfaced as candidates; the exclusion is always the analyst's. This is §10.4's reasoning exactly — only the analyst knows whether a long cycle was legitimate.
- _Rejected: automatic ±3s trimming_, the classic textbook rule. At these sample sizes it does not work: a single outlier inflates the deviation enough to bring itself back inside the bound, so with n=5 the rule most often excludes nothing, and when it does fire it silently changes numbers the analyst never agreed to.
- _Rejected: no exclusion in v1._ The workarounds are both worse than the problem — deleting a test throws away every other operation's good reading in it, and a manual override invents a number, which §5 and §10.4 both go out of their way to refuse.
- **Tests are excluded, not deleted.** Hard delete is available only for a test with **no timing at all** — one opened by mistake, and never the study's last, since §11.1's invariant is what lets everything downstream drop its null branch. Both guards live in the repository rather than in the menu, so a second caller cannot route around them; the menu shows the action **disabled rather than hidden**, because "where did delete go?" is worse than being told that a test with measurements is excluded instead.
- `sequenceIndex` is never renumbered and never reused, so "Test 4" in an exported file or a written note means the same test forever (§3.3's historical integrity, applied to tests). A gap in the list is labelled, not silent. The next index therefore comes from a **counter on the study** (`nextPassIndex`), not from `MAX(sequenceIndex) + 1` — that would hand a deleted test's number straight back to the next one, which is the same rule failing in the one case it exists for.

### 11.4 Manual overrides in the statistics

**An overridden time counts, and is marked.**

§5 keeps fabricated time out of the **Segments sheet** because that sheet answers *what intervals were measured*. Statistics answer a different question — *what was the reported time* — and `observedMs` has been override-or-sum everywhere since Phase 4 (`timing_model.dart`). Excluding overrides would give a study transcribed from paper **no statistics at all**, killing the use case §3.5 names explicitly.

The obligation that comes with counting them is disclosure: each overridden reading is marked and the count is stated, exactly as §4 hatches unmeasured Gantt blocks so an overlap reads as unverified rather than observed. _Rejected: counting them silently_ — a report handed to someone else could then not tell a measured mean from a typed one, and a standard deviation over typed numbers is meaningless in a way the reader has no way to detect.

### 11.5 Sample-size adequacy at study level

Criteria are per-study (§10.9 → here; `Studies.confidenceLevel` / `relativePrecision`, schema v5); `requiredTests` returns a verdict per operation. The study-level answer is that **the worst included operation governs, and is named.**

**An operation's required n is the smallest n ≥ 2 that meets the formula** `n ≥ ⌈(t(n − 1)·s/(E·x̄))²⌉`, found by trying n = 2, 3, 4… in turn (`requiredTests` in `sampling_statistics.dart`). Student's t, not z, because these studies have five to ten tests, where z understates what is needed; and t depends on the answer through its degrees of freedom, which is why n is searched for rather than computed. The right-hand side only falls as n grows, so the first n that meets it is the answer, and it depends on s, x̄ and the criteria alone. The `t` and `df` reported are the ones for that n, so an analyst can check by hand that n meets the formula and n − 1 does not. Between tabulated rows the **next lower df** row is read (df 31–39 → 30, 41–59 → 40, 61–119 → 60, above 120 → ∞), as a printed table is read conservatively: the lower row has the larger t, so n errs high rather than low.

- _Rejected: iterating `n(i+1) = (t(n(i) − 1)·s/(E·x̄))²` from the test count_, the first implementation. It could fall into a two-cycle and take the larger value, which overshot the smallest n that meets the formula (in one case 9 where 5 is enough), and its answer changed with the number of tests the statistics came from.

**Each operation is judged by its own n, not by the tests taken.** A hole is a smaller n (§11.2) and so is an excluded reading (§11.3), so an operation added at test 5 of 8 has four readings to set against its required n, not eight. An operation is **short** when its included readings are fewer than its required n, and the study is not adequate when any judged operation is short. _Rejected: comparing each required n with the tests taken_ — that was the first implementation, and it called a study adequate while the governing operation's own row said it was not.

Tests are taken through the whole sequence — you cannot add tests for one operation alone — so the binding constraint is the operation **furthest short**: the shortfall is its required n minus its own included readings, and on a tie the earlier operation in sequence governs. When none is short, the operation asking for most is named, and its required n is the "needed" figure. Naming it turns the verdict into an instruction ("four more tests; Inspect is what needs them") rather than a grade. The screen, the PDF and the XLSX Summary state the same verdict in the same words.

Three cases are kept distinct because they mean different things:

| Case | Reported as |
|---|---|
| Included operation short of its required n | **not adequate**, with the shortfall |
| Included operation with n < 2 | **not yet determinable** — no spread to extrapolate from |
| Operation never timed in any test | **coverage**, not failure — incomplete ≠ inadequate |
| Operation flagged `isUnplanned` | excluded from the verdict (§11.2) |

- _Rejected: no study-level verdict._ "Is this study done?" is the question the report is opened to answer, and every reader would take the maximum in their head anyway.
- _Rejected: a count ("6 of 7 adequate")._ It reads as partial credit for something that is not partial — at ±5 %, an operation short of its n has a mean that is not trustworthy to ±5 %, and averaging that into a percentage hides precisely the operation the analyst needs to go re-time.

### 11.6 Reports

**The study's report is aggregate only.** Criteria and verdict, per-operation statistics, the readings matrix (operations × tests, carrying the excluded and manual marks), mean vs reference standard and efficiency, and category roll-up + waste Pareto computed **on means**.

**It has no Gantt, no elapsed, no simultaneous and no unattributed** — those are per-test measurements of one run, and summing or averaging them across tests produces figures that do not describe anything. §4's reconciliation `elapsed = covered + unattributed` holds within a test and nowhere else.

**Each test row in the list opens `time_study_report_screen` verbatim**, because a single test *is* a time study. One screen per concept, no tabs, no duplicated navigation — and the per-test Gantt is how an analyst explains an outlier (what ran alongside it, where it paused) **before** deciding to exclude it under §11.3.

- _Rejected: one tabbed report, Summary plus a tab per test._ It duplicates navigation the test list already provides, and a ten-test study is eleven tabs.
- _Rejected: aggregate only, with no per-test report._ The data is there and already renders, and it is the evidence behind every exclusion decision.

### 11.7 Export

**One workbook, flat — one row per fact.** Sheet names stay fixed identifiers (§5), and the study-level export carries every test:

| Sheet | Grain |
|---|---|
| `Summary` | study header, criteria, verdict, governing operation |
| `Statistics` | one row per operation — n, mean, min, max, range, s, CV, required n |
| `Observations` | one row per **test × operation** — reading, excluded flag, manual flag |
| `Segments` | as §5, gaining a leading **Tests** column |

Carrying the excluded and manual flags into `Observations` is what extends §5's guarantee to the aggregate: the reported overlap was already recomputable downstream, and now **the reported mean is too** — a spreadsheet can filter out the excluded rows and arrive at our number.

The PDF leads with the aggregate sections and follows with a **per-test appendix** — each test's summary and Gantt, reusing Phase 5's chunked-row renderer.

- _Rejected: aggregate only, with per-test export left as a separate action._ A ten-test study is then eleven files to hand to anyone, and the raw segments never sit alongside the statistics they support.
- _Rejected: sheets per test_ (`Operations_P1`, `Segments_P1`, …). Twenty-two sheets for ten tests, and every formula written against one test has to be rewritten for each of the others.

**Implementation notes (Phase 7d):**
- **The excluded and manual flags are written as `1`/`0`, not as words**, so the column filters and sums. There is a test that filters `Observations` to `Excluded = 0`, averages the seconds column, and asserts it equals the mean the app reports — that assertion *is* the guarantee, and it would silently rot without it.
- **A test that never timed an operation contributes no `Observations` row at all.** A zero would be a measurement and a blank row would be a reading; absence is the only honest encoding of "not timed here".
- **An excluded test still contributes its `Segments` rows.** Exclusion is a statement about the average, not about whether the clock ran, and §5's promise that the sheet holds the raw evidence does not bend for it.
- **The `Statistics` sheet carries `t` and `df`.** §11.5's whole reason for surfacing them on screen applies harder to the artifact: an analyst checking by hand needs to be able to put that `t` back into `n ≥ (t·s/(E·x̄))²` and see that this `n` meets it (§11.5).
- **Nothing reaches a PDF table cell without `pdfSafeText`.** `_text` sanitises, but `TableHelper.fromTextArray` bypasses it — so an em dash used as a "no value" placeholder is silently *undrawable* by the built-in fonts and vanishes from the page. This was caught by the PDF tests emitting "Unable to find a font" warnings, not by reading. §5's Latin-1 warning applies to every string an exporter builds, not only to text the user typed; the placeholder is an ASCII hyphen.

### 11.8 The catalog link

Cross-study matching is by `catalogOperationId` (§4), and §3.3 promises that "the hidden id still enables cross-study grouping". It did not: the column is a foreign key with `onDelete: setNull`, and `delete` in the catalog repository is a hard delete — so **tidying the catalog silently unmatched every past study**, with nothing said and no way to notice.

**The id becomes a snapshot value: plain text, no foreign key.**

§3.3 already snapshots name, category and reference standard onto `StudyOperations` precisely so later catalog edits cannot mutate history. The id was the one field left as a live reference, and that was the inconsistency. As a value the grouping key is immutable, and comparison groups by it directly; the join to the catalog was only ever needed for a display name, which is already snapshotted.

**This lands in v6 with the rest, not at Phase 8** — every study created in between would otherwise accumulate the live foreign key.

- _Rejected: soft-deleting the catalog (an archived flag)._ It keeps the join and adds an archived state to every catalog query and screen, while protecting only studies made after the change; anything that does delete a row still nulls history.
- _Rejected: refusing deletion when referenced._ The database enforces the guarantee, and the catalog becomes append-only in practice — a typo created and used once can never be cleaned up.

### 11.9 Cross-study comparison

§4 settles the shape (matched by catalog id, side-by-side table + per-operation trend, mixed types allowed, within one project). Two things it left implicit, both resolved the same way — **disclose, do not silently normalise**:

- **Every representative time carries its n**, and the trend chart marks a single reading distinctly from a mean. A Sampling mean over six tests and one press of a stopwatch are otherwise the same number in the same column, and "Weld seam improved 6 % since March" reads as a finding when March was one reading.
- **"Unmatched excluded" becomes a stated count**, naming the operations dropped for having no catalog link (custom or unplanned). A comparison that quietly omits a third of the work content is worse than one that admits it — and this is the artifact most likely to be read by someone who ran neither study.

_Deferred, not rejected: a t-based confidence band on the trend._ The machinery exists — statistics give s and n, `studentT` is already tabulated — and it would make "did this actually get faster" answerable rather than eyeballed, since two means whose intervals overlap have not been shown to differ. It costs a second render path in the PDF vector chart builder, and is worth revisiting once the comparison is in real use.

**Implementation notes (Phase 8):**
- **Both study types come in as a `SamplingReport`.** A Time Study is a study with one test, so its representative time is that test's reading and its n is 1 — which the sampling builder already produces. One code path means the two types cannot drift, and §11.9's n disclosure falls out rather than being a special case someone has to remember to write.
- **Rows are keyed by `catalogOperationId`, and the newest study decides the label and the standard.** Names are snapshotted per study (§3.3) and legitimately differ between them; the catalog cannot be consulted for a canonical one because §11.8 deliberately dropped that link. "Are we meeting it" means the standard in force now, so the newest is the one to compare against.
- **A study that did not time an operation contributes a blank, never a zero** — on screen, and no row at all in the flat sheet. Same rule as §11.7's `Observations`.
- **An unmatched operation is only named if it was actually timed.** One that was never timed contributes nothing to any comparison, matched or not, and listing it would be noise in the one place that has to stay readable.
- **The comparison loads through a future, not a stream** — the only read path in the app that does. Nothing on the screen is being timed, so there is nothing to keep live, and the alternative is four streams per study recombining on every keystroke of an unrelated run.
- **The formats split as §5 says.** The PDF carries the side-by-side matrix (landscape — a column per study plus the change column runs out of width in portrait at four studies); the XLSX goes flat, one row per operation × study. `Unmatched` is a **sheet**, not a footnote: a note at the bottom of a sheet is the first thing lost to a filter.
- **The comparison file is named for the project and dated today**, not after any study. It is a reading of several studies taken at a moment, and dating it by one of them would misattribute it.

**An operation that repeats in one sequence** _(added 2026-07-29, found against the real boring cycle in §9's catalog — it inspects after every pass of the tool, so four rows carry one catalog id)._

The first implementation took the **first** appearance and dropped the rest. That is the silent omission this section exists to prevent, arriving through the back door: three measured operations vanished from the comparison with nothing said.

**Occurrences are summed, and the count is disclosed.** The figure in the cell is the operation's *content in one test* — the inspection time of a cycle, not the time of an inspection.

- _Rejected: averaging the occurrences._ A process that went from inspecting four times to twice would report **no change**, which is precisely the improvement a comparison exists to show. Summing reports it as the halving it is.
- _Rejected: one row per occurrence._ There is no stable identity to match them on across studies — occurrence #2 in March is not occurrence #2 in July when a test was removed between them — so the rows would pair up arbitrarily and the trend would be noise.

Three consequences follow, each the same disclose-don't-normalise rule as the rest of §11.9:

- **The occurrence count rides beside the time**, on screen (shown only when > 1) and as its own `Occurrences` column in the flat sheet. A figure summed over four occurrences and one measured once are otherwise the same number.
- **The weakest occurrence governs n.** A sum is only as trustworthy as the least-measured thing in it, so `readingCount` is the minimum across the occurrences, not their total or their mean.
- **Efficiency is Σ reference ÷ Σ observed**, per §3.6 — and the row's reference standard is likewise summed over the *newest study's* occurrences. One occurrence's standard against the summed time would call a process that inspects four times **four times over its standard**, which is not a finding, it is an arithmetic error with a red badge on it.

  **The cell's time and its efficiency sum over different sets, on purpose.** The time sums **every measured occurrence**, because it is the operation's content in one test. The efficiency sums reference and observed time over only the measured occurrences that **carry a standard** — §3.6's "operations that have both", the same rule the Time Study report applies. An occurrence with no standard would otherwise put its time in the denominator with nothing in the numerator: two 10 s occurrences, one with a 10 s standard, would read 50 % rather than 100 %. When no measured occurrence carries a standard, the cell has no efficiency.

  Each cell sums the references of **the occurrences it actually measured**, so the ratio is like against like. Where a study left one of four occurrences untimed, that makes the cell's denominator narrower than the reference shown on the row — the same split the row already carries, since the displayed standard is the *newest* study's while each cell's efficiency uses its own snapshot (§3.3). The disclosure is the `occurrences` count sitting in the cell: a row whose sequence has four and a cell that says three is telling the reader exactly that.

### 11.10 Schema v6

One migration, carrying five changes:

1. **`Observations`** gains an exclusion stamp + reason (§11.3).
2. **`OperationInstances`** gains an exclusion stamp + reason (§11.3).
3. **`Studies`** gains `nextPassIndex`, the test counter (§11.3).
4. **`StudyOperations` is rebuilt** to drop the foreign key on `catalogOperationId` (§11.8).
5. **Backfill** one observation at `sequenceIndex: 0` for every study that has none (§11.1), then seed every study's counter past whatever it now has.

The fourth makes this the **riskiest migration so far** — the first that rebuilds a table rather than adding to one. §2's warning applies directly: columns are copied **explicitly, never `SELECT *`**, because a table rebuilt by a migration can have a different column order than a freshly created one. Drift's `alterTable` does that, and also holds `legacy_alter_table` across the rename — without which SQLite rewrites `OperationInstances`' own foreign key to follow the table being renamed out of the way, leaving it pointing at something about to be dropped. There is a test that asserts `PRAGMA foreign_key_check` is clean afterwards.

The ordering is deliberate: additive steps first, so a failure in the rebuild leaves the least behind, and the backfill last, so it runs against final tables — and the counter is seeded after the backfill, or a study that gained test 0 there would hand out `0` again on the first **New test**.

**The `operation_instances` columns are added only `from >= 3`.** The 2→3 step rebuilds that table with `m.createTable`, which builds it from the *current* Dart definition — so on a v1/v2 database it already arrives carrying them, and adding them again fails the whole upgrade. This applies to any future column on `OperationInstances` or `OperationTimeSegments`; `Observations` needs no such guard, because no migration step creates it. This was found by the v1→v6 test, not by reading.

§10.5's automatic snapshots are the net, and the diagnostics `db` line already records whether a launch upgraded the schema, so a report arriving in words can still be diagnosed.

### 11.11 Build order

**7a** re-key the timing layer from `studyId` to `observationId` · **7b** test list + v6 · **7c** sampling report · **7d** sampling export · **8** cross-study comparison.

7a is mechanical and touches everything; it stays its own step, with no behaviour change to justify, which §11.1's decision is what makes possible.

**One drop, after both phases.** Comparison is arguably what makes sampling worth doing — the point of a settled mean is having something to compare it against — so the two ship as one coherent release rather than handing colleagues an intermediate build. _The cost is named:_ the v6 migration then arrives alongside whatever Phase 8 adds, so a fault in either is harder to attribute, which is why the migration test above is not optional. _Rejected: dropping 7a+7b early_ to expose the migration on its own — it would hand colleagues a build where a sampling study can be run in tests and still not be reported on, which is the dead end that exists today.

### 11.12 Target number of tests

_Added 2026-12-25, from Matheus's request (issue #11)._

A Sampling Study can carry a **target number of tests** the analyst sets: how many they mean to take. It is optional (`Studies.targetPasses`, null for none), edited beside the confidence and precision, and a study without one reports and exports exactly as before.

**The target is a plan, not a verdict.** §11.5's verdict is still computed and shown beside it, so a study can reach its target and still be told it is not adequate. _Rejected: letting the target replace the confidence criteria_ as the definition of done. Five tests are not made enough by having planned five; a study that called itself complete on the count alone would hand a mean that is not trustworthy to ±5 % to someone with no way to tell.

- **Progress counts included tests**, the same count as "tests taken" in the verdict (§11.3), so the test list's "3 of 5" and the report's "3 tests taken" can never disagree. Excluded tests do not count toward the target, as they do not count toward the statistics.
- **When the target is reached and the study is not adequate, both are stated**, and when the target is also below what the governing operation calls for, the report says so and names it: "The target of 5 is below the 9 tests Inspect calls for". That sentence appears only when it is true. A study can also be short through a hole or an excluded reading (§11.5) with a target that would have been enough had every test timed that operation; there the shortfall and the governing operation already say what to re-time, and blaming the target would send the analyst the wrong way.
- **It stops nothing.** More tests than the target can still be taken; the count simply reads "6 of 5".
- **Where it shows:** the test list's facts line (at its top since #34, §12.6), the report's headline, the PDF summary block, and a `Target number of tests` row in the XLSX `Summary`, written as a number. The below-the-need sentence travels into the PDF and the `Summary` in the same words as on screen, as §11.5's verdict does.

**Schema v8** adds the one nullable column; existing studies arrive with no target. It is on `studies`, which no migration step creates, so it needs no `from >=` guard (§11.10). The `.chronus` bundle copies columns by name from the live schema (§2), so the target travels in a backup without being listed anywhere; a test pins that it does.

---

## 12. The shell

_Added 2026-12-26, from Matheus's request (issue #31): the redesign "like FlowMap", whose shipped shell is the reference for the same look in Flutter. The look itself (colours, Inter, the mark) is #30's._

### 12.1 The sidebar

The navigation rail and the bottom bar are replaced by **one sidebar beside every screen**. Top to bottom:

- **The mark and "Chronus".**
- **A project switcher**, listing every project. The sidebar is about the project the location is in, or, while the user is in the catalog, the templates or Settings, the one they were last in: a glance at the catalog mid-study must not lose the study list. On a first launch nothing is chosen and the switcher says so.
- **That project's studies**, each with its type (Time or Sampling) at the right, and a **+** that starts a new study through the same dialog as the project's page. The open study is highlighted. The studies scroll; what is below them does not.
- **Compare studies**, off until the project has two studies (§4).
- **At the foot, what belongs to no project:** All projects, Operation catalog, Study templates, Settings, and **the last backup time**.

The catalog, templates and Settings **keep their own place**, as the rail's destinations did (go_router's `StatefulNavigationShell`): going back to the catalog returns to the operation being edited, and choosing it again from there goes to its top.

**The last backup time is the newest automatic snapshot (§10.5)**, its time if it was taken today and its date otherwise; nothing shows on a fresh install, which has none yet. The snapshot is the one copy the app keeps a record of. A `.chronus` bundle goes wherever the user saves it, and nothing here can know whether it is still there, so it is not counted. The tooltip says it is the automatic copy and where to restore it from.

### 12.2 The sidebar's width

**Dragging the sidebar's right edge resizes it**, within **200 to 400 px**: 200 keeps "Operation catalog" and a study's type beside its name, and past 400 the sidebar takes room the timing table needs at the 900 px minimum window (§10.6). The edge takes a grab 8 px wide centred on the hairline, shows the column-resize cursor, and a **double-click resets** it to 240.

- **Remembered across restarts in `window.json`, beside the window's frame (§10.6), not in `AppSettings`**: it is window chrome, not domain state, and a column for it would be a schema migration for a drag handle. Like the frame it is type-tested, not cast, and a hand-edited value outside the clamp opens clamped.
- **Every write to `window.json` merges its keys** into the file and goes through one queue. The frame and the width are written by different callers at different moments, and a whole-file write from one would quietly drop the other's.
- **Written when the drag ends**, not on every pointer move. **Optimistic:** the edge moves at once; a write that fails leaves the width where the user put it for this session, with the error in the diagnostics log.
- The first frame opens at 240 and the stored width follows when the file has been read. _Rejected: waiting for the file before laying out the shell_, a window with no sidebar on every launch to avoid a sidebar that settles once.

### 12.3 A study's header

A study gets **one header row**: the path (project / study, and the test when one of a Sampling Study's is open, each step a link back), the **tabs**, then **Edit study** and the page's own actions on the right. The tabs replace the report icon in the old study app bar; the sampling report is a tab too.

| study | Timing | Report | Sampling |
|---|---|---|---|
| Time Study | the workspace | its report | — |
| Sampling Study, at study level | the test list | off: each test has its own | the aggregate report |
| Sampling Study, in a test | that test | that test's report (§11.6) | the aggregate report |

- **The tabs are routes, not screen state.** Each goes to the location its page already had, so every page still deep-links and the diagnostics log still records which one was open (§10.2).
- **A Sampling Study's Report tab stays in place, switched off, at study level**, with a tooltip saying each test has its own. §11.6 gives the study no single-run report, and a tab row that changes length as you move through it reads as the page losing something.
- **Export is on the report tabs and on Timing** _(Timing since 2026-12-26, #32)_. Both build the report through one provider, `timeStudyReportProvider` (`time_study_report_providers.dart`), so the file exported from Timing is the one the Report tab would export, and neither page loads the data its own way. It appears on the same terms on both: once something has a time. A Sampling Study at study level has no Export on Timing, since it has no single-run report (§11.6); inside a test it exports that test's. Save as template and Delete study move to the workspace's ⋯ menu, beside Feedback (§10.3); the shortcuts icon stays, because it is what makes F1 discoverable (§10.7).
- Below 640 px of header the path is left out, since the sidebar already highlights where this is, and the rest scrolls rather than overflowing.

### 12.4 Narrow windows

Below **720 px** the sidebar folds into a **drawer** behind a menu button, in a slim bar with the mark above the screen; choosing a place closes it. Windows never gets there, since its window refuses to go under 900 px (§10.6); it is for iOS (§2) and a narrow iPad window. _Rejected: keeping the bottom bar on phones._ With projects, studies and four other places, the sidebar holds more than a bottom bar's five slots, and two navigations to keep in step is how one of them falls behind.

### 12.5 The Timing tab

_Added 2026-12-26, from issue #32: the study workspace (§3.5) redrawn to the approved Timing drawing._

Top to bottom: a line with the study's type, date, analyst and timed progress, and the main keys at the right; **Now timing**; the three figures; the operation table; **Add operation**.

- **Now timing is the centre of the screen**: the operation's name, its time at 96 px in tabular figures (64 px below 560 px of width), and under it "Expected 3:10.0 · on pace", in signal or danger as the pace turns (§3.6). It is about one operation, decided by `nowTimingFor` in `timing_model.dart`, a pure function beside `lapActionFor` so the large clock and the lap key can never name different operations: a picked row that is running or paused; else the one running operation; else the one paused operation; else the operation Space would start, shown as **Next up** with a Start button. With two or more running and none picked it names none ("2 operations running", pick a row), the lap key's refusal to guess (§10.7) carried onto the screen. With everything timed it says so.
- **Its buttons are real buttons with their keys on them**: Stop (filled ink, the view's one main action, §7.1) `S`, Next operation `Space`, Pause `Enter`; paused, Resume `Enter` and Stop `S`. The keys are the ones §10.7 already had. _The drawing put Space on Stop_; Space has always been the lap, which is Next operation, so the cap goes there.
- **The three figures** (Total elapsed, Work content, Expected with its coverage) are plain numbers between hairlines, not cards, to the right of Now timing on a wide window and under it on a narrower one, so the large time never shrinks to make room. The arithmetic is §3.5's, unchanged.
- **The table**: state mark (✓ timed, ● running, ‖ paused, a dot to do; a state, so a dot or a check), the category square and the name over the category in words, Expected, Measured (danger past Expected, signal approaching it, "manual" under a typed time, click to type one), the row's **timing buttons** for its state, and the **⋯ menu**. The buttons are 32 px icons with tooltips, ink, the ones that set a clock going in the row's category colour: to do, **Start**; running, **Pause**, **Stop** and **Stop & start next**; paused, **Resume** and **Stop**; timed, **Continue timing** and **Retime**. The menu holds the same timing controls by state, with **reset**, the rare one that has no button, and enter a time, above note, photos, duplicate, edit and delete. The running row is raised onto the surface with an ink edge; a picked row is on surface-2, the chosen one of a set. Drag to reorder stays, by the handle at the row's left.
- **Every row keeps its buttons** _(2026-12-26, from feedback on the first build of #32)_. The first redraw gave each row one text action (Time it, Stop, Resume, Retime) and moved pause, stop and start next and continue timing into the ⋯ menu, leaving the keys as the quick way to them. The keys are quick for a user who knows the app; a colleague who does not has to see on the row what it can do, and a control two clicks deep in a menu is one they never find. So the buttons the rows had before the redesign come back, drawn in the new look, and the keys stay as they are. _Reset stays in the menu_: it is the rarest of them, it discards a time, and three buttons is what the row holds at every width.
- **Retime** is a timed row's second button: it asks, then discards the time, **a typed one included**, and starts the clock from zero. It clears a typed time because a typed time shadows the measurement (§3.5): kept, the row would show the old figure under a running clock. Like reset, it re-arms the pace alerts. **Continue timing**, beside it, adds to the time instead, for a stop pressed too early.
- **Add operation is a quiet text button with its key**, not a full-width filled bar: it is not the view's main action during a run, and the filled ink belongs to Stop.
- **Only the figures that count repaint.** The workspace used to `setState` itself four times a second while anything ran, rebuilding the header, every row and the list to move a few digits. Now each counting figure is a `LiveClock` (`live_clock.dart`) that rebuilds itself every 100 ms (a tenth, the finest unit shown, §7) while it runs; the rest rebuilds only when the data does. The pace alerts are checked by a timer of their own that rebuilds nothing. A widget test counts rebuilds over a second of ticks to hold this.
- **Now timing stays on screen at every height** _(2026-12-26, the same feedback)_. Its buttons (Start, Stop, Next operation, Pause, Resume) are how a user who does not know the keys runs a study, so they must never scroll away under the list; the first redraw let the whole panel scroll with the list below 640 px of body height, which on a laptop is most of the time. Below 640 px it is drawn **compact** instead: the label and the name on one line, the time at 40 px with its pace beside it, and the buttons at 36 px beside the time, or under it where the window is too narrow. The three figures and the table's header then scroll with the list, so the table keeps its room. With an operation running, **Next operation** is always one of the buttons; with several running and none picked, the panel names none (above), and each running row's Stop & start next is the way.

### 12.6 The other pages

_Added 2026-12-26, from issue #34: the pages §12.1–§12.5 did not redraw (projects, a project, the catalog and its editor, templates, Settings, the test list, the sampling report, Compare, and the dialogs) brought to the same look. Look and layout only: every action is still there and does what it did._

- **Every page opens with the study's header row (§12.3), not a Material app bar**: 56 px, a hairline under it, the **path** on the left (All projects / the project, Operation catalog / Edit operation, Study templates / the template / Custom operation), each step before the last a link back, and the page's actions on the right. The links replace the back arrows: the sidebar (§12.1) already says where the user is, and the path says how to get back up without a second control for it. `PageHeader` and its pieces live in `common/page_layout.dart`, and the study header uses the same `HeaderPath`, so a path reads the same everywhere. **Edit study keeps its way back to where it was opened.** It is pushed from every tab of a study and from inside a test, so a link to the study's own page would not be where its back arrow went: from one of the study's pages, the study's step returns to that very tab or test, and a **Cancel** beside Save does the same from anywhere, so leaving without saving lands where Save does. Opened from the project, as a new study flows straight into it, the study's step goes to the study.
- **The page's main action is the filled ink button in that row, never a floating button**: New project, New study, New operation, New template, Add operation on a template, Save on an editor, **New test** on a Sampling Study (in the study header, beside Edit study). One filled button per view, the ink §7.1 keeps for it. The floating button sat over the last row of a long list and was the only thing on these pages that was not on the grid. _New test_ moved up from a bar at the foot of the test list: it is the study's action, not a row's, and the bar held nothing else once the counts moved into the facts line.
- **Lists are hairline rows**, `PageRow`: the name over a muted second line, a surface-2 hairline under each, the leading icons gone (a folder on every project, an icon per setting said nothing a heading does not). Row actions are in a **⋯** menu at the right, as on the Timing table (§12.5); a project's Delete project moves from an icon in its bar into the page's ⋯ menu, since it is the one destructive action there. The study header's menu is the same ⋯. The catalog is a table, its reference time in a column of its own rather than in the second line, so the times line up and compare down the page.
- **No grey cards.** The sampling report leads with its verdict as type (tests taken large, the verdict in its colour, the governing operation and the never-timed list under it), then its two aggregate figures as a figure strip like the Report's (§12.5's hairlines, `common/figure_strip.dart`). Its waste chart uses the Report's bars. `StatTile`, the grey card the strip replaces, is gone.
- **Forms are one column, 560 px at most** (720 for Settings, which holds rows, not fields), set at the page's top left like the body of every other page, rather than stretched across a wide window, where a label and its field drift a screen apart. Settings is grouped under section titles: General, then Data (§10.5), then Diagnostics (§10.2).
- **Dialogs are 400 to 560 px wide**, from the theme. Material's default ran a one-field dialog to whatever its title needed, and a long title made a wide box around one field. Fields lose the explicit outlined border the theme already draws.
- **Filters are chips with the category square and no checkmark**, on the catalog and in the operation picker alike (`CategoryFilter`): the selected chip is on surface-2, the chosen one of a set (§12.5), and a tick beside a coloured square was two marks for one state. Segmented buttons lose their tick for the same reason.
- **Compare's Export is a labelled button** like the study's Export (§12.3), not a bare share icon, which read as "send to someone" on Windows.
- The duration field's segments widen from 48 to 56 px: two digits in Inter did not clear the field's own padding at 48.

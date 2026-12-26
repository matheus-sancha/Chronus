/// Which build a user is running.
///
/// A colleague reporting a problem has to be able to read *something* off the
/// screen that identifies their copy — and that something has to lead back to
/// a commit. Releases are versioned: the label here is the version, matching
/// the version name in `pubspec.yaml`, and the packaged commit gets a
/// `v<label>` git tag. The label is what a user says out loud, the tag is what
/// turns it back into code (DESIGN.md §10.1).
///
/// The internal previews before 1.0.0 were named by date instead
/// (`2026-07-29b`) and tagged `previa/<label>`; those tags stay, so a report
/// from an old copy still leads back to its code.
///
/// **This constant is the single source of truth.** `tool/package_windows.ps1`
/// parses it for the zip name and the tag instead of reading pubspec or calling
/// `Get-Date`, so the name on disk and the string in Settings cannot disagree,
/// and the script refuses to package when the matching tag already exists — a
/// silent second release of different code under one label is impossible
/// rather than merely unlikely.
///
/// _Rejected: `package_info_plus` reading `pubspec.yaml`._ A plugin and an
/// async platform call for a string the code can hold as a constant, and the
/// script would still need something to parse. _Rejected: stamping via
/// `--dart-define`._ `flutter run` builds would go anonymous, no test could
/// pin the value, and forgetting the flag once produces an unidentifiable zip.
///
/// Bump this, and pubspec's version to match, before packaging a release.
const kBuildLabel = '1.0.0';

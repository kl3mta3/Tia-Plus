# Tia+ Certification Study App

This repository contains Tia+, a multi-certification CompTIA study application.
Installed SQLite content packs are detected from `data/content`.

## Certification products

The shared Tia+ shell lists A+, Project+, Network+, Security+, Cloud+, Linux+,
Server+, PenTest+, and CySA+. Product availability is controlled by the product
registry. Products with compatible databases are enabled automatically. Products without an installed content pack
show a coming-soon home page and keep exam, study, history, statistics, and
review navigation disabled.

Each certification will use its own independently versioned content database.
This keeps objective mappings, question revisions, and content-pack updates
isolated while allowing all products to share the application and progress
schema.

See [the content pack authoring guide](docs/CONTENT_PACK_AUTHORING_GUIDE.md) for
current exam codes, official domain weights, the exact database and JSONL
contracts, quality requirements, and product integration steps.

The generated bank contains original questions aligned to the official PK0-005
v6.0 objectives, including multiple-choice, multiple-response, and structured
performance-based questions. It does not contain live-exam questions or copied
exam dumps. Free practice sites are treated as style and coverage references
only.

## Build the database

```powershell
python scripts/build_question_bank.py
python scripts/validate_question_bank.py
python scripts/validate_text_style.py
```

The generator writes to a staging folder and never overwrites the active Project+ database.

Outputs:

- `data/generated/project-plus/PK0-005/questions.sqlite` - staged SQLite database
- `data/generated/project-plus/PK0-005/questions.jsonl` - staged review export

The protected active Project+ database is
`data/content/project-plus/PK0-005/questions.sqlite`.

PBQ authoring specifications live in `scripts/pbq_bank.py`. Each materialized
PBQ includes its interaction data, correct state, partial-credit rubric,
estimated completion time, explanation, and non-pointer accessibility fallback.

## Text style rule

Em dashes and en dashes are forbidden in application text, database content,
labels, titles, comments, documentation, and generated output. The text-style
validator scans both repository text files and every SQLite text column and fails
the build if either character appears.

## Review states

- `internally_validated`: generated from a curated assertion, mapped to an
  official objective, and passed structural/content rules.
- `independent_sme_pending`: not yet approved by an independent human subject
  matter expert. The application should never label these questions as official.

Correct answers and rationales are derived from curated assertions rather than
inferred from answer position. Question revisions are immutable so later edits
cannot change historical attempts.

## Exam question selection

Exam and general practice draws use the official domain weights stored in the
active content database. Largest-remainder allocation produces exact integer
domain totals for the requested test length. For a 90-question PK0-005 exam,
the totals are 30, 27, 17, and 16.

PBQs are selected first and count inside those domain totals. The remaining
questions are allocated across objectives in proportion to the authored
standard-question allocation. A draw uses at most one variant for each
`(objective, topic)` fact when the database has enough distinct facts. Older or
smaller packs fall back to another question variant only when that is required
to reach the requested test length. Question IDs never repeat within a draw.

Validate the active and parallel Project+ banks with:

```powershell
dart scripts/validate_project_plus_sampler.dart
```

## Flutter application

The Flutter shell currently includes:

- Responsive Windows, Linux, Android, and iOS project targets
- Persistent light and dark theme toggle
- Practice Mode with no timer, pause and resume, and configurable sessions
- Timed exam simulation and focused study entry points
- Past attempts, statistics, and missed-question review screens
- An application boundary for encrypted, signed content packs and an
  installation-specific platform-protected key

Run the app on Windows:

```powershell
flutter run -d windows
```

Create the Windows release build:

```powershell
flutter build windows
```

The executable is written to
`build/windows/x64/runner/Release/Tia+.exe`. Keep the other files
and the `data` directory in that Release folder beside the executable when
distributing it.

## Downloadable content packs

Tia+ checks `https://download.tia-plus.lastweeksproject.com/<tag>` once after
startup for each product that is not installed. Each tag matches the product
folder name:

- `a-plus`
- `project-plus`
- `network-plus`
- `security-plus`
- `cloud-plus`
- `linux-plus`
- `server-plus`
- `pentest-plus`
- `cysa-plus`

The service returns a ZIP download when a content pack is available and HTTP
404 when it is not available yet. Tia+ offers its Install action only after a
successful package check.

For a product with one exam, the ZIP contains its normal content folder and
`questions.sqlite`. The A+ ZIP contains both of these paths:

```text
data/content/a-plus/220-1201/questions.sqlite
data/content/a-plus/220-1202/questions.sqlite
```

The app downloads to a temporary directory, verifies the required SQLite
tables and a nonempty question set, then copies the validated database to the
platform application support folder. It does not overwrite a database that is
already installed. After installation, it rescans all content and unlocks the
matching exam pages.

Android builds require Android Studio and the Android SDK. Linux builds must be
compiled on a Linux host with the Flutter Linux desktop prerequisites. iOS
builds require macOS and Xcode.

Run all current checks:

```powershell
flutter analyze
flutter test
python scripts/validate_question_bank.py
python scripts/validate_text_style.py
```

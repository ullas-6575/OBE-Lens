# OBE-Lens

<p align="left">
  <img src="assets/branding/obe_lens_icon.png" alt="OBE-Lens app icon" width="88">
</p>

**Handwritten marksheet capture, shared marking, and CO–PO attainment reporting for Outcome-Based Education (OBE).**

[![CI](https://github.com/ullas-6575/CSE-3200/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/ullas-6575/CSE-3200/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Flutter-3.24.0-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-%3E%3D3.5.0-0175C2?logo=dart)
![Backend](https://img.shields.io/badge/Backend-Supabase%20%2B%20Python-3ECF8E)
![Version](https://img.shields.io/badge/Version-1.0.0%2B1-informational)

OBE-Lens helps university instructors convert photographs of handwritten exam marksheets into verified, course-linked results. It connects Course Outcomes (COs), Program Outcomes (POs), exam question mappings, student marks, attainment calculations, and Excel-compatible spreadsheet exports in a single Flutter application across Android, Linux, Windows, and Web.

- **Administrators** approve, reject, or suspend teacher registrations, search and configure courses with CO–PO mappings, assign teachers, and inspect exam results and attainment reports (read-only).
- **Assigned teachers** configure exams, scan handwritten marksheets for their question groups, verify OCR output cell by cell, manage student results, compute CO–PO attainment, and export `.xls` reports.
- **Students** are tracked by roll number inside exam worksheets; there is no student login role.

---

## Table of Contents

- [Features](#features)
- [System Architecture](#system-architecture)
- [Visual Walkthrough & Usage](#visual-walkthrough--usage)
- [Requirements](#requirements)
- [Installation & Setup](#installation--setup)
- [Usage Examples](#usage-examples)
- [Configuration](#configuration)
- [Technology Stack](#technology-stack)
- [Project Structure](#project-structure)
- [Database Design](#database-design)
- [OCR HTTP API](#ocr-http-api)
- [Testing & CI](#testing--ci)
- [Build & Deployment](#build--deployment)
- [Security](#security)
- [Troubleshooting](#troubleshooting)
- [Known Limitations](#known-limitations)
- [Contributing & Contributors](#contributing--contributors)
- [License & Acknowledgements](#license--acknowledgements)

---

## Features

### Account & Course Management
- **Supabase Auth lifecycle:** Email/password signup, login, email-confirmation handling, and password recovery.
- **Registration moderation:** Administrators can **Approve** or **Reject** pending accounts, **Suspend** approved accounts, or re-approve previously rejected/suspended users.
- **Course & CO–PO configuration:** Search courses by course ID, define any number of dynamic Course Outcomes (`CO1`, `CO2`, …) with optional statements, and map them to Program Outcomes `PO(a)`–`PO(l)`.
- **Safe deletion & archiving:** Courses with exam or result history are protected from deletion; admins can assign multiple approved teachers and view exam results and attainment read-only.

### Exam Setup, Capture & OCR Verification
- **Exam configuration:** Define active question parts across **Q1–Q4** and **Q5–Q8** (parts **a–g**, 28 cells per scan), per-part maximum marks, CO mappings, required question groups, score thresholds, and attainment-level cutoffs.
- **Automatic OpenCV table detection & adjustment:** OpenCV automatically detects the marksheet table corners using illumination-normalized contour/line detection and Hough deskew recovery; the teacher can optionally adjust the four corners, rotate in 90° steps, reset, or rescan before perspective correction and grid-based straightening.
- **Cross-platform OCR inference:** On-device ONNX Runtime recognition on Android; Python OpenCV + PaddleOCR HTTP API for Linux, Windows, and Web.
- **Digit-only human-in-the-loop verification:** Recognizes English digits (`0–9`) as one- or two-digit integers (preserving leading zeroes) and marks blank/unrecognized cells as `N/A`. Displays cell crop evidence, raw OCR text, confidence scores, and max-mark validation alerts.
- **Exam & row management:** Assigned teachers can delete an exam or delete an individual student's result row directly from the results worksheet (blocked on archived courses).
- **Inference only:** No training, fine-tuning, dataset collection, or automatic model-weight downloads.

### Shared Marking & Question Selection Rules
The database stores one group result per `(exam_id, roll_no, table_type)`. The results worksheet merges **Q1–Q4** and **Q5–Q8** into a single student row.

| Situation within a four-question group | Behavior |
| --- | --- |
| Exactly 3 questions answered | Count those 3 automatically; no selection prompt is shown. |
| All 4 questions answered | **Only in this case**, prompt the teacher to select exactly 3 of the 4 questions to count (never silently auto-drops the lowest score). |
| Fewer than 3 questions answered | Count the answered questions automatically with no selection prompt, and award `0` for missing answer slots. |
| Same group uploaded again | Prompt **Replace marks** or **Keep previous**. |
| Concurrent edit during replacement | Reject stale confirmation using optimistic revision checks and re-prompt with the latest revision. |

A question counts as answered if any part has a numeric mark (including `0`); a question containing only `N/A` is unanswered. All raw marks remain persisted even for an uncounted fourth question, and replacing one group preserves the other group. See [lib/workflow/models.dart](lib/workflow/models.dart) and [test/question_choice_test.dart](test/question_choice_test.dart).

### Totals, GPA, Attainment & Exports
- **Totals & GPA:** Computed from counted questions once all required groups and any four-answer choices are resolved. Uses a Bangladesh UGC-style 4.0 scale: `≥80% → 4.00`, `≥75% → 3.75`, `≥70% → 3.50`, `≥65% → 3.25`, `≥60% → 3.00`, `≥55% → 2.75`, `≥50% → 2.50`, `≥45% → 2.25`, `≥40% → 2.00`, `<40% → 0.00`.
- **Student CO achievement:** For each assessed CO, sums earned marks and maxima across counted parts. Achievement is `1` when `earned / maximum × 100` meets the exam threshold (default `50%`), else `0`. Unassessed COs remain `N/A`.
- **CO attainment %:** `students achieving the CO ÷ eligible students assessed on that CO × 100`. Default bands (configurable per exam): **Not attained** `<55%`, **Level 1** `55%–<65%`, **Level 2** `65%–<75%`, **Level 3** `75%–<85%`, **Level 4** `≥85%`.
- **PO contribution %:** Unweighted mean of attainment percentages across linked, assessed COs.
- **Spreadsheet exports:** Generates SpreadsheetML XML workbooks (`.xls`) for both **All results** and **Attainment** (separating report details, student CO achievement, CO attainment, and PO contribution sheets) with report-freshness rechecks. See [lib/workflow/attainment.dart](lib/workflow/attainment.dart) and [lib/workflow/grading.dart](lib/workflow/grading.dart).

---

## System Architecture

OBE-Lens separates UI presentation, pure Dart domain calculations, external service adapters, OCR inference engines, and transactional PostgreSQL persistence.

```mermaid
flowchart TB
    subgraph Clients["Presentation Layer (Flutter — Android · Linux · Windows · Web)"]
        AdminUI["Admin Screens<br/>Registrations · Courses · CO–PO · Read-Only Reports"]
        TeacherUI["Teacher Screens<br/>Exams · Capture · Crop · Verify · Worksheets"]
    end

    subgraph Domain["Domain Layer (Pure Dart)"]
        Rules["Mark Validation & 3-of-4 Question Choice"]
        Calc["Totals · GPA · CO Attainment · PO Contribution"]
        Exporter["SpreadsheetML (.xls) Workbook Builder"]
    end

    subgraph Adapters["Service Adapters"]
        AuthSvc["AuthService"]
        WorkflowRepo["WorkflowRepository"]
        OcrClient["OcrService Interface"]
    end

    subgraph OCR["OCR & Computer Vision Backends"]
        AndroidOCR["Android Native (MethodChannel)<br/>Kotlin · OpenCV · ONNX Runtime"]
        Nginx["Nginx Reverse Proxy<br/>Same-origin /ocr/ & /health"]
        PythonOCR["Python OCR HTTP Service<br/>OpenCV · PaddleOCR (ONNX Runtime)"]
    end

    subgraph Backend["Supabase Platform"]
        SupaAuth["Supabase Auth<br/>JWT & Trusted app_metadata"]
        Postgres["PostgreSQL + RLS<br/>Atomic Save & Delete RPCs"]
    end

    AdminUI & TeacherUI --> Rules & Calc
    Calc --> Exporter
    AdminUI & TeacherUI --> AuthSvc & WorkflowRepo
    TeacherUI --> OcrClient

    AuthSvc --> SupaAuth
    WorkflowRepo --> Postgres

    OcrClient -->|Android| AndroidOCR
    OcrClient -->|Linux / Windows HTTP| PythonOCR
    OcrClient -->|Web Browser| Nginx --> PythonOCR

    AndroidOCR & PythonOCR -->|28 Cell Predictions + Crops| TeacherUI
```

### Layer Responsibilities
- **Presentation (`lib/screens/`, `lib/workflow/`, `lib/widgets/`):** Material UI and authenticated navigation. Sign-out or session expiry clears protected routes immediately.
- **Domain (`lib/workflow/models.dart`, `attainment.dart`, `grading.dart`):** Pure Dart rules with zero Flutter, database, or OCR dependencies, making grading and attainment calculations deterministic and unit-testable.
- **Adapters (`lib/services/`, `lib/workflow/repository.dart`):** Isolate screens from Supabase, HTTP/native OCR, and file pickers. Tests inject fakes; `--dart-define=OBELENS_LOCAL_PREVIEW=true` swaps in in-memory stores.
- **OCR Backends (`android/`, `obelens-ocr/`):** Detection and cell recognition are decoupled. Both Android ONNX Runtime and the Python service run the same fine-tuned digit-masked `obelens` recognition model (`inference.onnx` / `obelens.onnx`). The HTTP API is stateless and does not write to Supabase.
- **Persistence (`supabase/migrations/`):** PostgreSQL enforces Row Level Security (RLS), role separation, mark/maxima validation, archived-course guards, and optimistic revision locking via `SECURITY INVOKER` wrappers over `private` schema functions (`save_question_group`, `delete_exam`, `delete_exam_student_results`).

---

## Visual Walkthrough & Usage

### 1. Authentication & Pending Approval

New teachers register with email and password and wait for administrator approval before accessing courses or scanning.

| Log In | Sign Up | Awaiting Teacher Approval |
| :---: | :---: | :---: |
| ![Log in screen](obe/Screenshot%20from%202026-12-05%2011-37-00.png) | ![Sign up screen](obe/Screenshot%20from%202026-12-05%2011-38-37.png) | ![Pending approval screen](obe/Screenshot%20from%202026-12-05%2011-38-56.png) |

### 2. Administrator Dashboard, Approvals & Course Setup

Administrators moderate accounts, search courses by course ID, configure dynamic CO–PO matrices, assign approved teachers, and inspect exam reports read-only.

| Admin Dashboard | Account Approvals & Suspension |
| :---: | :---: |
| ![Admin dashboard](obe/obe%20admin%20dash/Screenshot%20from%202026-12-05%2011-44-24.png) | ![Registrations approval and suspend](obe/obe%20admin%20dash/Screenshot%20from%202026-12-05%2011-45-09.png) |

| Search Courses by Course ID | Course Configuration & CO–PO Matrix |
| :---: | :---: |
| ![Manage courses search](obe/obe%20admin%20dash/Screenshot%20from%202026-12-05%2011-46-08.png) | ![Course CO-PO mapping](obe/obe%20admin%20dash/Screenshot%20from%202026-12-05%2011-57-23.png) |

| Course Actions & Read-Only Exams | Assign Approved Teachers | Safe Course Deletion Guard |
| :---: | :---: | :---: |
| ![Course detail hub](obe/obe%20admin%20dash/Screenshot%20from%202026-12-05%2011-56-36.png) | ![Assign teacher screen](obe/obe%20admin%20dash/Screenshot%20from%202026-12-05%2012-01-35.png) | ![Delete course dialog](obe/obe%20admin%20dash/Screenshot%20from%202026-12-05%2011-58-30.png) |

### 3. Teacher Courses & Exam Configuration

Approved teachers view their assigned courses, create exams, map each question part (`Q1–Q8`, parts `a–g`) to a CO with its maximum mark, set attainment cutoffs, or delete an exam when needed.

| Teacher Dashboard | Assigned Courses |
| :---: | :---: |
| ![Teacher dashboard](obe/Screenshot%20from%202026-12-05%2012-06-15.png) | ![Assigned courses list](obe/Screenshot%20from%202026-12-05%2012-09-02.png) |

| Course Exams List | Exam Hub |
| :---: | :---: |
| ![Course exams list](obe/Screenshot%20from%202026-12-05%2012-33-15.png) | ![Exam hub](obe/Screenshot%20from%202026-12-05%2012-33-21.png) |

| Exam Setup: Q1–Q4 Mapping | Exam Setup: Q5–Q8 & Thresholds | Delete Exam Confirmation |
| :---: | :---: | :---: |
| ![Exam Q1-Q4 configuration](obe/Screenshot%20from%202026-12-05%2012-34-09.png) | ![Exam Q5-Q8 and thresholds](obe/Screenshot%20from%202026-12-05%2012-34-50.png) | ![Delete exam confirmation](obe/Screenshot%20from%202026-12-05%2012-49-40.png) |

### 4. Marksheet Capture, OCR Verification & Question Choice

Teachers enter a student's roll number and capture or upload a marksheet photo. **OpenCV automatically detects the table corners**, and the teacher can adjust the 4-corner overlay, rotate, or rescan if needed. Next, they inspect flagged OCR cells with cropped handwriting evidence, select 3 questions to count **only when all 4 questions in a group are answered** (3 or fewer answers save automatically without a prompt), and proceed directly to the other question group.

| Student Roll Number Entry | Auto-Detected Table (OpenCV) — Adjust or Rescan |
| :---: | :---: |
| ![Student roll number dialog](obe/Screenshot%20from%202026-12-05%2012-51-26.png) | ![Adjust table quad](obe/Screenshot%20from%202026-12-05%2012-43-46.png) |

| Verify Marks (Validation Flags) | Edit Cell with Handwriting Crop Evidence |
| :---: | :---: |
| ![Verify marks with flags](obe/Screenshot%20from%202026-12-05%2012-40-22.png) | ![Edit mark dialog with crop](obe/Screenshot%20from%202026-12-05%2012-40-57.png) |

| Verified Grid Ready to Submit | 3-of-4 Selection (Only When All 4 Answered) | Scan Next Part Prompt |
| :---: | :---: | :---: |
| ![Clean verified grid](obe/Screenshot%20from%202026-12-05%2012-44-07.png) | ![Select 3 of 4 questions](obe/Screenshot%20from%202026-12-05%2012-52-25.png) | ![Part complete prompt](obe/Screenshot%20from%202026-12-05%2012-41-37.png) |

### 5. Results Worksheet & CO–PO Attainment Reports

The **All results** worksheet merges Q1–Q4 and Q5–Q8 into a single row per student with totals, percentage, GPA, row deletion, and Excel export. **Calculate attainment** computes per-student CO achievement, CO attainment levels (1–4), and unweighted PO contributions.

| All Results Worksheet |
| :---: |
| ![All results worksheet](obe/Screenshot%20from%202026-12-05%2012-45-21.png) |

| Attainment Report: Student CO Matrix | Attainment Report: CO Levels & PO Contribution |
| :---: | :---: |
| ![Attainment student CO matrix](obe/Screenshot%20from%202026-12-05%2012-48-44.png) | ![Attainment CO and PO summary](obe/Screenshot%20from%202026-12-05%2012-49-19.png) |

---

## Requirements

Choose a setup path before installing dependencies:

| Target / Workflow | Requirements |
| --- | --- |
| **Docker Web App (Recommended for any PC)** | Git, Docker Engine/Desktop with Compose (`linux/amd64`), configured Supabase project |
| **Android App** | Flutter `3.24.0`-compatible SDK (Dart `>=3.5.0 <4.0.0`), JDK 17, Android SDK 35, device/emulator API 24+, Supabase project |
| **Linux / Windows Desktop App** | Flutter SDK, platform C++ toolchain, Python OCR service (local or HTTP), Supabase project |
| **Python OCR Service** | Python 3.11, virtual environment, packages in `obelens-ocr/requirements.txt` |
| **Local Database Test Suite** | Linux/macOS, Bash, Python 3, PostgreSQL client/server tools (`pg_config`, `initdb`, `pg_ctl`, `psql`), non-root user |

On Ubuntu/Debian Linux, install the desktop build toolchain used in CI:

```bash
sudo apt-get update
sudo apt-get install --yes clang cmake ninja-build pkg-config libgtk-3-dev
```

Run `flutter doctor -v` to verify native toolchains. Docker images target `linux/amd64`; ARM/Apple Silicon hosts require compatible emulation.

---

## Installation & Setup

### 1. Clone the Repository

```bash
git clone https://github.com/ullas-6575/CSE-3200.git
cd CSE-3200
```

### 2. Configure Supabase

1. Create or select a Supabase project and note its **Project URL** and **Client Publishable Key** (never embed a service-role/secret key in Flutter).
2. Apply **all** SQL files in [supabase/migrations](supabase/migrations) in filename order, starting from `20261013200000_create_results.sql`. For an existing database, apply only unapplied migrations. Recent migrations include:
   - [20261127185331_confirm_question_group_replacement.sql](supabase/migrations/20261127185331_confirm_question_group_replacement.sql) — Confirmed group replacement & revision locking.
   - [20261127190719_teacher_selected_three_questions.sql](supabase/migrations/20261127190719_teacher_selected_three_questions.sql) — Automatic 3-question counting and explicit 3-of-4 choice.
   - [20261202163716_dynamic_course_outcomes_and_lettered_pos.sql](supabase/migrations/20261202163716_dynamic_course_outcomes_and_lettered_pos.sql) — Dynamic COs, optional statements, and `PO(a)`–`PO(l)` labels.
   - [20261202171406_admin_assignment_only_fixed_offerings.sql](supabase/migrations/20261202171406_admin_assignment_only_fixed_offerings.sql) — Admin assignment-only role separation and fixed offerings.
   - [20261204120000_exam_and_student_result_deletion.sql](supabase/migrations/20261204120000_exam_and_student_result_deletion.sql) — Exam deletion and per-student result row deletion RPCs (`private.delete_exam`, `private.delete_exam_student_results`).
3. Create the first admin account via signup or Supabase Auth, then run [supabase/promote_admin.sql](supabase/promote_admin.sql) (with the target email) in the Supabase SQL Editor. Sign out and back in to refresh `app_metadata`.
4. Add `com.obelens.app://auth-callback/` (for native password recovery) and your web origin URL to Supabase Auth redirect URLs.

> **Note:** Docker Compose does **not** start Supabase or apply migrations. Hosted schema state and email delivery must be configured in your Supabase project.

### 3. Bundled Recognition Model

No external model download is needed. Both inference paths use the bundled digit-masked `obelens` ONNX model (fine-tuned from `en_PP-OCRv5_mobile_rec`):

| Platform | Bundled Model Files |
| --- | --- |
| **Android (ONNX Runtime)** | `assets/ocr_model/obelens.onnx` and `assets/ocr_model/ppocrv5_en_dict.txt` |
| **Python OCR Service (Desktop / Web)** | `obelens-ocr/models/recognition/inference.onnx` and `inference.yml` |

See [assets/ocr_model/README.md](assets/ocr_model/README.md) for model provenance.

---

## Usage Examples

### Option A: Run Anywhere with Docker (Web UI + Python OCR)

```bash
docker compose up --build -d
docker compose ps
curl http://localhost:8080/health
```

Open **http://localhost:8080** in your browser. Nginx serves the Flutter web app and reverse-proxies `/ocr/` and `/health` to the OCR container over the internal Docker network.

- **Change host port:** Add `OBELENS_PORT=8081` to a root `.env` file and re-run `docker compose up -d`.
- **Inspect logs or stop:**

```bash
docker compose logs -f
docker compose down
```

- **Use your own Supabase project with Docker:** The stock Dockerfile compiles with the defaults in `lib/main.dart`. To point the web container at another Supabase project, build the web bundle with `--dart-define` and mount it over Nginx's web root:

```bash
flutter build web --release \
  --dart-define=SUPABASE_URL=https://YOUR-PROJECT.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY

docker compose up --build -d ocr
docker compose stop web
docker compose run --rm --build --service-ports \
  --volume "$PWD/build/web:/usr/share/nginx/html:ro" web
```

### Option B: Run Locally with Flutter & Python

**Install dependencies:**

```bash
flutter pub get
python3.11 -m venv .venv
source .venv/bin/activate   # Windows PowerShell: .venv\Scripts\Activate.ps1
python -m pip install -r obelens-ocr/requirements.txt
```

**Terminal 1 — Start the Python OCR service:**

```bash
source .venv/bin/activate
cd obelens-ocr
python -m ocr.server --host 127.0.0.1 --port 8765
```

**Terminal 2 — Launch the Flutter app:**

```bash
flutter run -d linux \
  --dart-define=SUPABASE_URL=https://YOUR-PROJECT.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

Use `-d windows` on Windows, or `flutter run` for a connected Android device/emulator (Android uses on-device ONNX Runtime automatically and does not require the Python service).

> **Browser note:** Because the Python OCR service does not send CORS headers, browser clients must connect through a same-origin reverse proxy (such as `docker compose` / [docker/nginx.conf](docker/nginx.conf)) rather than `flutter run -d chrome` directly against port `8765`.

### Option C: Offline Local Preview (No Supabase Required)

```bash
flutter run -d linux --dart-define=OBELENS_LOCAL_PREVIEW=true
```

Starts the app in administrator preview mode with in-memory data that resets on restart.

### Option D: Standalone OCR Container

```bash
docker build --platform linux/amd64 --target ocr -t obelens-ocr .
docker run --rm --init --platform linux/amd64 -p 127.0.0.1:8765:8765 obelens-ocr
```

---

## Configuration

Flutter `--dart-define` values are **compile-time** settings; shell exports and `.env` files are not automatically read by the Flutter binary.

| Variable | Scope | Default / Example | Purpose |
| --- | --- | --- | --- |
| `SUPABASE_URL` | Dart define | `https://YOUR-PROJECT.supabase.co` | Target Supabase project URL |
| `SUPABASE_PUBLISHABLE_KEY` | Dart define | `YOUR_PUBLISHABLE_KEY` | Supabase client publishable key |
| `OBELENS_LOCAL_PREVIEW` | Dart define | `false` | Enables in-memory Auth & workflow preview |
| `OCR_API_URL` | Dart define | Same origin (web) / `http://127.0.0.1:8765` (desktop) | Custom Python OCR endpoint URL |
| `OCR_API_TOKEN` | Dart define | Unset | Optional bearer token sent to Python OCR API |
| `OCR_MODEL_ASSET` | Dart define | `assets/ocr_model/obelens.onnx` | Alternate bundled Android ONNX model asset |
| `OBELENS_PORT` | Compose `.env` | `8080` | Host loopback port published by Nginx |
| `OBELENS_OCR_TOKEN` | Python env | Unset | Enables bearer token check on OCR POST endpoints |
| `PADDLE_PDX_CACHE_HOME` | Python env | `obelens-ocr/.cache/paddlex` (`/app/.cache/paddlex` in Docker) | PaddleX cache directory |
| `PADDLE_PDX_DISABLE_MODEL_SOURCE_CHECK` | Python env | `True` | Prevents remote model source checks on startup |
| `XDG_DATA_HOME` | Linux script | `~/.local/share` | Destination for desktop link registration |

Python OCR CLI flags: `--host` (`127.0.0.1`), `--port` (`8765`), `--model-dir`, and `--confidence-threshold` (`0.8`).

---

## Technology Stack

| Layer | Technology & Version | Role |
| --- | --- | --- |
| **Client UI** | Flutter `3.24.0` (CI/Docker), Dart `>=3.5.0 <4.0.0` | Cross-platform Material UI & domain logic |
| **Auth & Data** | `supabase_flutter` `2.15.4`, PostgreSQL 17 | Auth sessions, PostgREST, RLS, atomic RPCs |
| **Client Utilities** | `image_picker` `1.1.2`, `http` `1.6.0`, `google_fonts` `6.3.0`, `file_picker` `10.3.10`, `web` `1.1.1` | Image capture, HTTP client, typography, Save As exports |
| **Android Native** | Kotlin `1.9.24`, AGP `8.1.1`, Gradle `8.3`, ONNX Runtime `1.21.1`, OpenCV `4.12.0`, ExifInterface `1.3.7` | On-device table detection & cell recognition |
| **Python OCR API** | Python `3.11`, PaddleOCR `3.7.0`, PaddlePaddle `3.3.1`, ONNX Runtime `1.30.0` | Desktop/Web CPU inference with shared `obelens` model |
| **Python CV** | `opencv-contrib-python` `4.10.0.84`, NumPy `>=2,<2.3`, Pillow `>=13,<14` | Table corner detection, perspective warp, cell cropping |
| **Web Hosting** | Nginx `stable-alpine`, Docker Compose | Static Flutter web hosting & same-origin `/ocr/` proxy |
| **Verification** | Flutter Test, Python `unittest`, PostgreSQL SQL assertions, JUnit `4.13.2` | Domain, UI, API, DB, and Kotlin/Python detector parity tests |

---

## Project Structure

```text
.
├── lib/
│   ├── main.dart, bootstrap.dart, app.dart  # Entrypoint & dependency wiring
│   ├── models/                              # OCR grids, corners, scan contracts
│   ├── screens/                             # Auth, capture, crop, verification, results
│   ├── services/                            # Auth, native/HTTP OCR clients, preview
│   ├── workflow/                            # Courses, exams, shared saves, grading, attainment, exports
│   ├── theme/                               # App theme & typography
│   └── widgets/                             # Marks tables, worksheet grids, crop handles
├── android/                                 # Kotlin + OpenCV + ONNX Runtime runner
│   └── detector-tests/                      # Kotlin/Python table-detection parity suite
├── linux/, windows/, web/                   # Checked-in Flutter platform targets
├── assets/
│   ├── branding/                            # App icon
│   ├── ocr_model/                           # Bundled ONNX model & dictionary (Android)
│   └── fonts/                               # FreeSans font & license notices
├── obelens-ocr/
│   ├── ocr/                                 # Detection, warping, inference, HTTP server
│   ├── models/recognition/                  # Bundled ONNX model & config (Python)
│   ├── scripts/ & tests/                    # CLI checks & Python unit/API tests
│   └── requirements.txt
├── supabase/
│   ├── migrations/                          # Ordered PostgreSQL schema & RPC migrations
│   ├── tests/                               # Disposable local Postgres test suite
│   ├── promote_admin.sql                    # First-admin promotion helper
│   └── config.toml
├── docker/                                  # Nginx config & end-to-end Compose smoke test
├── scripts/                                 # Desktop link registration & DB test runner
├── obe/                                     # Application screenshots used in documentation
├── test/                                    # Flutter unit, widget, and workflow tests
├── .github/workflows/ci.yml                 # Automated test & release-build pipeline
└── Dockerfile, compose.yaml, pubspec.yaml
```

Native iOS/macOS runner directories are not included in this repository.

---

## Database Design

```mermaid
erDiagram
    AUTH_USERS ||--|| PROFILES : has
    AUTH_USERS ||--o{ RESULTS : uploads
    PROFILES ||--o{ TEACHING_ASSIGNMENTS : assigned
    COURSES ||--o{ OFFERINGS : offered_as
    OFFERINGS ||--o{ TEACHING_ASSIGNMENTS : has
    OFFERINGS ||--o{ EXAMS : contains
    EXAMS o|--o{ RESULTS : scopes
```

| Table | Key Columns & Responsibilities |
| --- | --- |
| `auth.users` | Supabase-managed accounts; trusted admin role stored in `app_metadata` |
| `profiles` | User name, email, and moderation status (`pending`, `approved`, `rejected`) |
| `courses` | Course code/title, JSON CO definitions & `PO(a)`–`PO(l)` links, archive state, revision |
| `offerings` | Course offering link (`course_id`, `academic_year`, `term`) |
| `teaching_assignments` | Many-to-many mapping between offerings and approved teachers |
| `exams` | Offering reference, exam name, per-part CO mappings & maxima, required groups, attainment policy, revision |
| `results` | Unique per `(exam_id, roll_no, table_type)`; stores raw marks JSON, counted question list, counted total, revision, and uploader |

Direct `UPDATE` / `DELETE` on `results` is restricted. Controlled mutations run through `SECURITY INVOKER` wrappers in `public` that delegate to hardened `SECURITY DEFINER` implementations in `private`:
- `save_question_group` — validates approval, assignment, marks/maxima, archive state, 3-of-4 selection, and optimistic revision locking.
- `delete_exam` — deletes an exam and its results for an assigned teacher on an unarchived course.
- `delete_exam_student_results` — deletes all question-group rows for one student roll number in an exam.

---

## OCR HTTP API

Default local port is `8765`; under Docker Compose, the same endpoints are exposed via Nginx on port `8080` (or `OBELENS_PORT`).

| Method | Endpoint | Description | Auth |
| --- | --- | --- | --- |
| `GET` | `/health` | Service readiness & configured model name (does not warm up the model) | None |
| `POST` | `/ocr/detect` | Returns normalized 4-corner table coordinates without recognition | Optional Bearer |
| `POST` | `/ocr/table` | Extracts and recognizes all 28 cells (`Q1–Q4` or `Q5–Q8`, parts `a–g`) | Optional Bearer |

### Example Request (`/ocr/table`)

```bash
python3 - <<'PY' > /tmp/obe-ocr-request.json
import base64, json
from pathlib import Path
print(json.dumps({
    "image_base64": base64.b64encode(Path("path/to/marksheet.png").read_bytes()).decode("ascii"),
    "table_type": "1-4",
    "rotation": 0
}))
PY

curl --fail-with-body \
  -H 'Content-Type: application/json' \
  --data-binary @/tmp/obe-ocr-request.json \
  http://localhost:8080/ocr/table
```

Optional request fields: `normalized_corners` (four `[x, y]` points in `[0, 1]` ordered TL, TR, BR, BL), `corners` (pixel coordinates), and `max_mark`. Limits: Flutter accepts images up to **10 MiB**; the API enforces **16 MiB** JSON bodies and **25 megapixels** max decoded resolution.

---

## Testing & CI

### Running Tests Locally

| Suite | Command | Coverage |
| --- | --- | --- |
| Dart static analysis | `flutter analyze` | Lints and static type checks |
| Flutter unit & widget tests | `flutter test` | Auth, navigation, crop/verify, question choice, GPA, attainment, exports |
| Browser export tests | `flutter test --platform chrome test/export_file_web_test.dart` | Browser Save As dialog & fallback download behavior |
| Local PostgreSQL DB tests | `bash scripts/test_workflow_db.sh` | Applies all migrations in a disposable cluster; tests RLS, RPCs, concurrency, deletions |
| Python OCR unit/API tests | `cd obelens-ocr && python -m unittest discover -s tests -v` | Detection, warping, parsing, HTTP endpoints |
| Desktop-link script tests | `python3 -m unittest discover -s scripts -p 'test_desktop_links.py' -v` | OS protocol handler registration |
| Compose smoke test | `python3 docker/smoke_test.py path/to/marksheet.png` | End-to-end Web UI, Nginx proxy, detection, and OCR |

Optional integration checks:
- **Dart-to-Python OCR integration:** `flutter test test/ocr_service_test.dart --dart-define=OCR_INTEGRATION=true`
- **Android/Python detector parity:** `android/gradlew -p android/detector-tests test` (see [android/detector-tests/README.md](android/detector-tests/README.md))

### CI Pipeline

[.github/workflows/ci.yml](.github/workflows/ci.yml) runs on pull requests and pushes to `main`:
1. **Test job:** Flutter `3.24.0` analysis, `flutter test`, and `bash scripts/test_workflow_db.sh` against a disposable PostgreSQL instance.
2. **Build job:** Builds and uploads release artifacts for Android (`.apk`), Linux bundle (`.tar.gz`), and Windows release folder.

---

## Build & Deployment

Pass your target `--dart-define` values at build time:

| Target | Command | Output |
| --- | --- | --- |
| Android APK | `flutter build apk --release` | `build/app/outputs/flutter-apk/app-release.apk` |
| Linux Desktop | `flutter build linux --release` | `build/linux/x64/release/bundle/` |
| Windows Desktop | `flutter build windows --release` | `build/windows/x64/runner/Release/` |
| Web Bundle | `flutter build web --release` | `build/web/` |

Distribute the entire Linux `bundle/` or Windows `Release/` directory (including `data/` and shared libraries). Register desktop deep links for password recovery after installation:

```bash
python3 scripts/register_desktop_links.py /absolute/path/to/obelens
# Windows: py scripts/register_desktop_links.py "C:\path\to\obelens.exe"
```

**Before public production deployment:**
- Configure release signing for Android (the current release config uses debug signing and application ID `com.example.my_app`).
- Serve the web build and `/ocr/` reverse proxy behind HTTPS rather than the local loopback Compose defaults.
- Verify Supabase migrations, Auth redirect URLs, email delivery, and RLS policies.

---

## Security

- **Role isolation:** Admin privileges rely on trusted Supabase `app_metadata`, never user-editable profile fields.
- **Least-privilege writes:** Admins manage accounts, courses, and teacher assignments, and inspect exam reports read-only; only approved, assigned teachers can configure exams, save marks, or delete exam/student results.
- **Database enforcement:** RLS is enabled across tables; direct result updates are revoked; server-side RPCs validate approval, offering assignment, grid completeness, maxima, archive status, and optimistic revisions, and compute counted totals server-side.
- **In-memory image processing:** The Python OCR service processes uploaded sheets in memory without persisting student images.

---

## Troubleshooting

| Symptom | Cause & Resolution |
| --- | --- |
| Signup succeeds but teacher cannot enter workflow | Confirm email if required, then have an admin approve the account under **Registrations**. |
| Assigned courses list is empty | Verify the teacher account is **approved** and explicitly checked under **Assign teacher** for that course. |
| Missing RPC or column errors on save/delete | Apply all unapplied files in [supabase/migrations](supabase/migrations) in filename order, including `20261127...`, `20261202...`, and `20261204...`. |
| `OCR inference failed` on first scan | Verify `obelens-ocr/models/recognition/inference.onnx` and `inference.yml` exist and `obelens-ocr/requirements.txt` (`opencv-contrib-python==4.10.0.84`) is installed, then restart the OCR service. |
| Browser scan fails even though OCR server is running | Serve Web UI and `/ocr/` on the same origin via Nginx/Docker; the Python server does not implement CORS. |
| `.env` or shell export has no effect on Flutter | Flutter reads `--dart-define` at compile time; rebuild with the desired flags. |
| Excel shows a format warning opening `.xls` | Exports are SpreadsheetML XML with an `.xls` extension; confirm opening in Excel or LibreOffice Calc. |

---

## Known Limitations

- **Fixed rubric layout:** Table extraction expects the standard 4-question × 7-part OBE rubric with header/total rows. Severe folds, heavy occlusion, or unrelated layouts may require manual corner adjustment or manual entry.
- **Python concurrency:** Model initialization is lazy and cells are recognized sequentially; the threaded server caps concurrent CPU-heavy requests to two.
- **Unexposed program report:** A program-level aggregation view exists in [lib/workflow/report_page.dart](lib/workflow/report_page.dart) with tests, but is not wired into standard dashboard navigation.
- **Scope:** Native iOS/macOS builds, PDF/CSV export, model fine-tuning, and a student portal are not included.

---

## Contributing & Contributors

1. Branch from `main` (or the active integration branch) and keep generated files, credentials, and IDE settings out of commits.
2. Add regression tests for grading, persistence, authorization, or OCR changes and run `flutter analyze`, `flutter test`, and `bash scripts/test_workflow_db.sh`.
3. Open a pull request describing behavior changes, verification steps, and any required database migrations.

Git history records commit identities **Ullas Biswas Shontu**, **ullas-6575**, **2207098-ABTurjo**, and **AB** (see [commit history](https://github.com/ullas-6575/CSE-3200/commits/main/) and [contributors](https://github.com/ullas-6575/CSE-3200/graphs/contributors)).

---

## License & Acknowledgements

No project-wide license file is currently present in this repository.

The bundled FreeSans font includes its own [copyright/license notice](assets/fonts/LICENSE-FreeSans.txt) and [GPL text](assets/fonts/GPL-3.txt) with the font exception, which apply to that font asset only. Third-party frameworks, models, and packages retain their respective licenses.

OBE-Lens is built with Flutter, Dart, Supabase, PaddleOCR, PaddlePaddle, OpenCV, ONNX Runtime, and GNU FreeFont. Additional technical notes are available in [docs/WORKFLOW.md](docs/WORKFLOW.md), [obelens-ocr/README.md](obelens-ocr/README.md), and [REQUIREMENTS.txt](REQUIREMENTS.txt).

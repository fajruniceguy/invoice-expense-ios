# Apple Wallet–Inspired AI Expense Tracker (iOS & Web)

A pure-Cupertino iOS & Web Expense Tracker built with Flutter (`package:cupertino_ui/cupertino_ui.dart`), featuring an Apple Wallet–style dashboard, local persistence, monthly spending insights, and a **Human-in-the-Loop N2 Review UI** backed by a FastAPI + `gpt-5.4-mini` invoice extraction service.

![Demo Preview](docs/demo.gif)
> _Add a screen recording GIF at `docs/demo.gif` showing the Scan Receipt -> N2 Review -> Insights flow._

## Key Features

- **Apple Wallet–Style Dashboard (`Expenses` Tab):**
  - Hero monthly spend card with transaction count and local storage status.
  - Full manual CRUD (`CupertinoListSection.insetGrouped`, `CupertinoDatePicker`, `CupertinoPicker`, swipe-to-delete with `CupertinoAlertDialog`).
  - Real-time `CupertinoSearchTextField` search (merchant or notes) and horizontal category filter chips.
  - Subtle `AI` badge on expenses created through receipt extraction.
- **Human-in-the-Loop AI Receipt Review (`N2 Review UI`):**
  - Uploads receipts (`JPG`, `PNG`, `PDF`) via `POST /extract?compact=true` with a 120s timeout and staged progress overlay (`Uploading...` -> `Reading document...` -> `Validating arithmetic & grounding...`).
  - **Never auto-saves unverified AI output.** Highlights `abstained` fields in amber with `"Needs Review"` pills and validator reasons, flags low-confidence (`< 80%`) extractions with amber warning badges, shows green checks + normalized verbatim `"Evidence: ..."` quotes for `>= 80%` fields, and marks `absent` fields as `"Not found on document"`.
  - Editable/deletable `line_items` list to strip spurious discount or loyalty fee rows before saving, plus a collapsible `Document Details` drawer (`subtotal`, `tax`, `discount`, `document_number`, `vendor_tax_id`, `buyer_name`, `vendor_address`, `due_date`).
- **Insights (`Insights` Tab):**
  - Month switcher, summary card, quick stats (`AVG / TX`, `AI VS MANUAL`, `TOP CATEGORY`), and sorted category spend progress bars.
- **Offline Demo Mode & API Settings:**
  - Built-in `"Try Sample AI Receipt (Demo)"` fixture matching the exact FastAPI `DocRecord` (`compact=true`) schema so reviewers can test the full N2 Review flow without running the backend.
  - In-app **AI Backend Settings** (`gear` icon) to configure the base URL (default `http://localhost:8000`), optional Bearer token, and run a live `GET /health` check.

## Architecture

```text
lib/
├── main.dart                          # CupertinoApp + DevicePreviewPlus + GlobalCupertinoLocalizations
├── models/
│   ├── expense.dart                   # Expense, ExpenseLineItem, ExpenseCategory + keyword inference
│   └── extraction_result.dart         # Typed DocRecord/DocumentExtraction parser, ConfidenceTier & demo fixture
├── screens/
│   ├── home_tabs_screen.dart          # CupertinoTabScaffold (Expenses & Insights)
│   ├── dashboard_screen.dart          # Wallet dashboard, search/filter, scan sheet & staged loading dialog
│   ├── add_expense_sheet.dart         # Manual add/edit Cupertino form
│   ├── review_extraction_screen.dart  # Human-in-the-loop N2 Review UI with evidence & confidence cues
│   ├── insights_screen.dart           # Monthly analytics & category breakdown
│   └── api_settings_sheet.dart        # Backend URL, Bearer token & /health connection test
├── services/
│   ├── expense_storage.dart           # shared_preferences JSON persistence + first-launch seeding
│   ├── api_settings_storage.dart      # Persisted API URL & token settings
│   └── invoice_extractor_service.dart # Multipart HTTP client (120s timeout, cancel & error mapping)
├── state/
│   └── expense_controller.dart        # ChangeNotifier CRUD, search/filter & Insights aggregations
└── widgets/
    ├── currency_formatter.dart        # IDR/multi-currency formatting & editable amount parsing
    ├── expense_tile.dart              # Notched CupertinoListTile + Dismissible + AI badge
    └── summary_card.dart              # Apple Wallet–inspired dark hero card
```

### Web + iOS Compatibility

- **Zero `dart:io` imports:** All file uploads use `image_picker` (`XFile.readAsBytes()`) and `http.MultipartFile.fromBytes`, and all persistence uses `shared_preferences`, so the exact same Dart codebase runs on **Microsoft Edge (Web)** and **iOS**.
- **Pure Cupertino & Dark Mode ready:** Built on `package:cupertino_ui/cupertino_ui.dart` with dynamic `CupertinoColors` semantic tokens and scrollable forms (`SingleChildScrollView`) for iOS keyboard safety.
- **iOS Permissions (`ios/Runner/Info.plist`):** Configured with `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`, and `NSAppTransportSecurity` (`NSAllowsLocalNetworking = true`) for LAN backend testing.

## Local Setup

### 1. Run the Flutter App (Edge Web)

```powershell
flutter pub get
flutter analyze
flutter test
flutter run -d edge
```

> **No backend?** Tap the scan icon in the top-right corner and choose **Try Sample AI Receipt (Demo)** to experience the full N2 Review UI offline.

### 2. Run the FastAPI Extraction Backend (Optional Live Mode)

From the companion `document-extraction` backend repository:

```bash
cp .env.example .env   # add LLM_API_KEY
docker compose up -d --wait
curl localhost:8000/health
```

Or without Docker using `uv`:

```bash
uv sync
python -m uv run uvicorn --factory docextract.api.app:create_app --host 0.0.0.0 --port 8000
```

- **CORS note:** The FastAPI app permits `http://localhost:<port>` and `http://127.0.0.1:<port>` origins, matching `flutter run -d edge`.
- **Physical iPhone note:** Set the Base URL in the app's gear icon (**AI Backend Settings**) to your machine's LAN IP (e.g. `http://192.168.1.x:8000`). `NSAllowsLocalNetworking` is enabled in `ios/Runner/Info.plist`.

## Backend Evaluation Reference (`document-extraction`)

Verified metrics recorded in the companion backend repository (`results/test-g3`, 16-document public test split: 14 real + 2 synthetic documents, 207 labeled scalar fields, 145 labeled line items):

| Metric | `test-g3` Score |
| --- | --- |
| Scalar field accuracy (abstentions counted as errors) | `0.899` (`186/207`) |
| Accuracy over answered fields / share answered | `0.916` / `0.981` |
| Line items F1 (14 real documents) | `0.677` (`42 matched / 1 missed / 39 spurious`) |
| Line items F1 (all 16 documents) | `0.878` (`144 / 1 / 39`) |
| Cost per document at list price | `$0.0100` |

## Cloud iOS Builds (`codemagic.yaml`)

Build iOS simulator and unsigned device artifacts on macOS from Windows using [codemagic.yaml](codemagic.yaml):

1. Push this repository to GitHub/GitLab/Bitbucket.
2. Connect the repository in Codemagic and select `codemagic.yaml`.
3. Trigger the **`ios-simulator-build`** workflow (`mac_mini_m2`, `flutter: stable`, `xcode: latest`):
   - Runs `flutter pub get`, `flutter analyze`, `flutter test`, and `flutter build ios --debug --simulator`.
   - Exports `build/ios/iphonesimulator/Runner-simulator.zip` for Appetize.io or local Simulator testing.
4. Optionally run **`ios-unsigned-device`** (`flutter build ios --debug --no-codesign`) to verify device-target Xcode compilation without an Apple Developer signing profile.

# PDF Splitter & Reader — Beginner Guide

An offline Android app (iOS-ready UI) to split huge PDFs and read them. No ads, no internet, nothing uploaded.

## IMPORTANT: what is tested and what is not

- The code was written but **not compiled or run on a phone** (the place it was written has no Flutter/Android tools).
  Small errors on the first build are possible. Section 7 lists likely ones and fixes.
- The speed targets (open in 1 second, split in 1-3 seconds for 1000 MB) are **goals, not measured results**.
  Test with the PDF generator in Section 5 and read the "Time taken" the app shows.
- Splitting uses **PDFBox-Android** (Java/Kotlin, runs natively on the phone, copies page objects, no re-rendering).
  It is not MuPDF/qpdf. It reads the file from disk (not fully into RAM), but for very large files it can be slower than qpdf.
  If it is too slow, the engine can be swapped later without changing the screens.
- Bookmarks (outline) may be **lost** in split parts. Fonts and page content are kept as-is. Links may be partly kept.
- Parts are written one after the other (not in parallel), because PDFBox cannot safely share one source file between threads.
- **iOS**: the screens and reader work on iOS, but the splitting engine is Android-only for now. iOS needs a small Swift file (PDFKit) with the same method names.
- Android 10 or newer is needed for the default save folder (Documents/PDF Splitter).

## 1. Install Flutter (Windows; Mac/Linux are similar)

1. Go to https://docs.flutter.dev/get-started/install and pick your computer type, then Android.
2. Download the Flutter SDK zip and unzip it to `C:\src\flutter` (not inside "Program Files").
3. Add `C:\src\flutter\bin` to your PATH (Start menu -> "Edit environment variables" -> Path -> New).
4. Open a new Command Prompt and run: `flutter --version`  (it should print a version).

## 2. Install Android Studio

1. Download from https://developer.android.com/studio and install with default options.
2. Open it once. Go to **More Actions -> SDK Manager**:
   - SDK Platforms: tick the latest Android version.
   - SDK Tools: tick **Android SDK Command-line Tools**, **Platform-Tools**.
3. Then in Command Prompt run: `flutter doctor --android-licenses` and type `y` for every question.
4. Run `flutter doctor`. Fix anything with a red cross (it tells you how).

## 3. Create the project and add my files

Open Command Prompt in a folder you like, e.g. `C:\work`:

```
flutter create --org com.example --project-name pdf_splitter_reader pdf_splitter_reader_new
```

Now copy from my zip into `pdf_splitter_reader_new`:

1. Replace `pubspec.yaml` with mine.
2. Delete the `lib` folder inside it and copy my whole `lib` folder in.
3. Copy `android_overrides/MainActivity.kt` to
   `pdf_splitter_reader_new/android/app/src/main/kotlin/com/example/pdf_splitter_reader/MainActivity.kt`
   (replace the existing file).
4. Open `android/app/build.gradle.kts` (or `build.gradle` in older Flutter) and make two edits:

   a. Inside `defaultConfig { ... }` set minimum Android version:
   - `build.gradle.kts`: `minSdk = 29`
   - `build.gradle`: `minSdkVersion 29`

   b. Add a `dependencies` block at the bottom if there is none (or add the line inside it):
   - `build.gradle.kts`:
     ```
     dependencies {
         implementation("com.tom-roush:pdfbox-android:2.0.27.0")
     }
     ```
   - `build.gradle`:
     ```
     dependencies {
         implementation 'com.tom-roush:pdfbox-android:2.0.27.0'
     }
     ```
5. In `android/app/src/main/AndroidManifest.xml` change `android:label="..."` to `android:label="PDF Splitter &amp; Reader"`.
   No storage permission is needed.

Then:

```
cd pdf_splitter_reader_new
flutter pub get
```

(The first build needs internet once to download libraries. After that the app itself is fully offline.)

## 4. Run on your phone and build the APK

Phone setup: Settings -> About phone -> tap "Build number" 7 times -> Developer options -> turn on **USB debugging**. Connect by USB and accept the prompt on the phone.

```
flutter devices          (your phone should be listed)
flutter run --release    (installs and starts the app, fast release mode)
```

Build the APK file:

```
flutter build apk --release
```

The APK is here: `build\app\outputs\flutter-apk\app-release.apk`
Copy it to your phone and tap it to install (allow "install unknown apps" when asked).
Smaller APK for modern phones: `flutter build apk --release --split-per-abi` (use `app-arm64-v8a-release.apk`).

## 5. Test with a 1000 MB / 10,000-page PDF

On your computer (needs only Python 3):

```
python tools\make_test_pdf.py test_small.pdf 200 0
python tools\make_test_pdf.py test_big.pdf 10000 100
```

The second one makes about 1 GB with 10,000 pages (takes a few minutes). Each page prints its own number, so you can check correctness. Copy the file to the phone (USB, into Downloads).

Checklist:
1. **Open speed**: Home -> Read PDF -> pick test_big.pdf. Count how long until page 1 shows. Goal: about 1 second.
2. **Scrolling**: scroll fast and pinch-zoom. It should stay smooth with no freeze.
3. **Jump**: tap the "x / 10000" button at the bottom, go to page 9999.
4. **Split**: Split PDF -> pick test_big.pdf -> 4 parts -> Split now. Read the "Time taken" shown.
5. **Correctness**: open `..._part2.pdf`. It must start at page 2501 and end at 5000.
6. **Memory**: Settings -> Developer options -> Running services, or run `flutter run --profile` and open Flutter DevTools -> Memory.
7. **Low RAM**: repeat on a 3-4 GB phone. If the app closes, see Section 7.

Notes: text search on a 10,000-page file scans pages one by one and can take a while. That is normal.

## 6. How the app is organised

```
lib/main.dart            app start, theme, language
lib/settings.dart        saves language + dark mode
lib/strings.dart         all English + Hindi text
lib/home_screen.dart     two big buttons + recent files
lib/split_screen.dart    split screen (parts, custom ranges, preview, results)
lib/reader_screen.dart   reader (zoom, search, thumbnails, bookmarks, night mode)
lib/recents.dart         recent files + last page memory
lib/native.dart          bridge to Android code
android_overrides/MainActivity.kt   Android code: file picker, PDFBox split, save, share
tools/make_test_pdf.py   makes big test PDFs
```

How big files are handled: the file picker returns a handle (not a copy), so opening does not copy 1000 MB. The viewer (PDFium via pdfrx) reads only the cross-reference table and the pages on screen. Rendered pages are capped at about 150 MB in memory. Thumbnails are drawn lazily at low quality.

## 7. Possible errors and simple fixes

| Problem | What it means | Fix |
|---|---|---|
| `flutter` is not recognized | PATH not set | Redo Section 1 step 3, open a NEW Command Prompt |
| `Android license status unknown` | Licenses not accepted | `flutter doctor --android-licenses`, type y |
| `No devices found` | Phone not detected | Use a good USB cable, turn on USB debugging, accept the prompt on the phone |
| Build error: `Unresolved reference: tom_roush` | PDFBox line missing | Add the dependency line (Section 3, step 4b), run `flutter clean` then build again |
| Build error: `minSdkVersion ... cannot be smaller` | minSdk too low | Set minSdk to 29 (or higher if the message says so) |
| Build error mentioning `pdfrx` or `PdfViewerParams` | pdfrx changed its names in a new version | In pubspec.yaml set `pdfrx: 1.0.100` (exact), run `flutter pub get`. Or paste the error to me and I will adjust |
| Error: `Execution failed ... Java / Gradle` | Old Java/Gradle | Open `android` folder in Android Studio and let it update, or run `flutter upgrade` |
| App opens but PDF is blank | Viewer cannot read the file handle | The app automatically retries with a cache copy for splitting. For reading, update pdfrx or tell me the exact message |
| "This PDF is password protected" when splitting | Splitter cannot open locked files | Open it once in the Reader (it asks the password), or remove the password in another tool, then split |
| "Phone ran out of memory" | Low-RAM phone | Close other apps; split into more parts; try again |
| Splitting is slow (many seconds) | PDFBox engine is slower on huge files | Tell me your time/phone model; the engine can be replaced with a faster native one |
| "This PDF looks damaged" | File is corrupted | PDFium and PDFBox both try to repair automatically. If it still fails, the file is too damaged; try to re-download it |
| No "Open folder" action | Your file manager does not support it | Open your Files app -> Documents -> PDF Splitter manually |
| Part files not in chosen folder | Folder permission lost | Choose the folder again |
| Hindi text looks wrong | Old phone fonts | Update the phone's system fonts/Android |
| Bookmarks missing in split parts | Known limit of page-copy splitting | Original file keeps its bookmarks |

## 8. Privacy

The app has no internet permission and no ads or analytics. Files are read from the picker and saved on your phone only.

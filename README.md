<p align="center">
  <img src="assets/icon/app_icon.png" width="120" alt="Serea app icon">
</p>

<h1 align="center">Serea</h1>

<p align="center">Offline AI document assistant for Android and Windows, built with Flutter.</p>

Serea scans, converts, edits and organizes documents, and lets you ask questions about them using an AI model that runs on your own device. There is no account, no cloud storage and no ads.

## Features

### Scan (Android)

- Scan paper with automatic edge detection, cropping and filters, then save as PDF or JPG
- Scans become searchable PDFs, so the AI can read them too
- ID card mode
- QR code scanner

### Ask the AI

- Chat with a document, or tap once to summarize it, explain it or make questions from it
- Search your documents by meaning, not just exact words
- Study mode with flashcards and quizzes
- Study book and question paper generators, with PDF and Word export
- Meeting assistant that pulls out minutes and action items

### Document tools

| Group | Tools |
| --- | --- |
| Convert to PDF | Images, Word, Excel, PowerPoint, TXT, HTML (Android) |
| Convert from PDF | Word, Excel, PowerPoint, JPG |
| Organize | Merge, split, reorder pages, edit, print |
| Secure | Add or remove a PDF password |
| Compress | Shrink PDFs, images and Office files to fit a size limit |
| QR | Create QR codes |

### Keep things in order

- **My Docs:** a place for ID cards, certificates and other personal documents, with folders you name yourself
- **Preview:** see PDF, Word, Excel, PowerPoint, text and image files without leaving Serea
- **Home-screen widget (Android):** today's date, scan, add, and your latest documents
- **On this phone (Android):** find documents and photos already on the device
- **Share to Serea (Android):** send files to it from other apps
- **Backup and restore:** your whole library in one password-protected file (AES-256 zip)
- **Fingerprint lock (Android):** optional, off by default. While it's on, the widget shows no document names

## Privacy

Your documents are processed on your device. Serea goes online only to download things it needs:

- the AI models, from Hugging Face (Android, once)
- the scanner component, through Google Play services (Android)

On Windows, the AI runs through [Ollama](https://ollama.com) on your own computer by default.

On Android, "On this phone" needs the "All files access" permission. The rest of the app works without it.

## Getting started

You need the [Flutter SDK](https://docs.flutter.dev/get-started/install), version 3.44 or newer.

```bash
git clone https://github.com/EmptyEch0/Serea-Mobile.git
cd Serea-Mobile
flutter pub get
```

### Android

You need Android SDK 37, JDK 17 and a 64-bit ARM phone.

```bash
flutter run --release
```

To build an APK you can install or share:

```bash
flutter build apk --release --target-platform android-arm64 --split-per-abi
```

The file is saved as `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`.

To use the AI, open the **AI** tab and download the models (about 1.1 GB): Qwen 2.5 1.5B Instruct for chat and all-MiniLM-L6-v2 for search. Android's download service fetches them, so you can close Serea while it works. After that, the AI works offline.

#### Signing (optional)

Without a signing key of your own, release builds use your computer's debug key. To create one, run this once from the project folder on Windows:

```powershell
powershell -ExecutionPolicy Bypass -File android\setup_signing.ps1
```

Keep the key file and its password safe, and never commit them. Android only installs an update if it is signed with the same key as the version already on the phone.

### Windows

You need Visual Studio with the "Desktop development with C++" workload. For the AI features, install Ollama and get the default models:

```bash
ollama pull llama3.2:1b
ollama pull nomic-embed-text
```

Then run the app:

```bash
flutter run -d windows
```

You can choose a different model in Serea's AI settings.

## Known limits

- Scanning and text recognition work only on Android. On Windows, Serea can't read text inside photos or scanned pages.
- Text recognition is made for printed text in the Latin alphabet. Handwriting is unreliable.
- The AI models are small enough to run on a phone, so check important answers against the document.

## Project layout

```text
lib/
  core/       models, services (PDF, Office, OCR, compression), theme, routing
  features/   one folder per feature: scanner, tools, ai, chat, backup, ...
  shared/     reusable widgets
test/         automated tests
```

Main libraries: Riverpod (state), go_router (navigation), Hive (local storage), llamadart (llama.cpp on Android), Google ML Kit (scanning and text recognition), and pdfrx, pdf and Syncfusion PDF (PDF work).

Run the tests with:

```bash
flutter test
```

## Author

Developed by Likhith ([@EmptyEch0](https://github.com/EmptyEch0)).

## License

Serea's own code is available under the [MIT License](LICENSE).

Third-party parts keep their own licenses. In particular:

- **Syncfusion Flutter PDF** is not open source. To build or use Serea with it, you need a Syncfusion [community or commercial license](https://pub.dev/packages/syncfusion_flutter_pdf/license).
- **Poppins**, the app's font, is under the [SIL Open Font License 1.1](assets/fonts/Poppins-OFL.txt).
- **Roboto**, used in the PDFs Serea makes, is under the [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0).

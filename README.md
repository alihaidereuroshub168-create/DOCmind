# DocMind Local

DocMind Local is a Flutter document assistant. Import a PDF, TXT, or Markdown file, attach it to a chat, and ask questions grounded in that file. Document indexing and retrieval run on the device; the question and retrieved source excerpts are sent to Groq to generate the answer.

## Features

- On-device text embeddings using the bundled quantized all-MiniLM-L6-v2 ONNX model (384 dimensions).
- Local ObjectBox storage for document chunks, embeddings, profile spaces, and chat history.
- A chat is attached to one document, keeping retrieval and citations within that document.
- Groq streaming answers with inline source citations, a not-found guardrail, and retry on network errors.
- PDF, TXT, and Markdown import.

Profiles are local names used to select separate data spaces on this device. They are not authenticated accounts and do not sync between devices.

## Requirements

- Flutter SDK with Dart 3.3 or later.
- Android Studio and Android SDK for Android builds.
- Android API 28 or later for the Android app.
- A Groq API key for AI answers. Document import and local indexing do not require the key.

## Setup

Clone the repository and fetch Flutter packages:

```bash
git clone https://github.com/alihaidereuroshub168-create/DOCmind.git
cd DOCmind
flutter pub get
```

The ONNX model and its vocabulary are included under `assets/models/`; there is no separate model download step.

Run the app with your own Groq key:

```bash
flutter run --dart-define=GROQ_API_KEY=YOUR_GROQ_API_KEY
```

In Android Studio, put the same `--dart-define=GROQ_API_KEY=YOUR_GROQ_API_KEY` argument in **Run → Edit Configurations → Additional run args**. Keep the real key only in your local run configuration. Do not put it in Dart code, README files, screenshots, issue reports, or Git commits. A key embedded in a distributed APK can be extracted, so production deployments should call Groq through a protected backend.

## Project layout

```text
lib/
  core/theme/                 App colors and theme
  data/embedding/             ONNX tokenizer and embedding inference
  data/ingestion/             File extraction and chunking
  data/llm/                   Groq streaming client
  data/models/                Document and chat models
  data/store/                 ObjectBox entities and persistence
  features/chat/              Chat, attachment flow, and source sheet
  providers/                  Profile, document, and chat state
assets/
  icon.png                    App logo
  models/                     ONNX model and WordPiece vocabulary
```

ObjectBox generated files are committed so normal setup does not require code generation.

## Check the Flutter code

```bash
flutter analyze
```

## Commit and push updates

This checkout uses the `master` branch and the `origin` remote. After reviewing the changes:

```bash
git status --short
git diff --check
git add -A
git status --short
git commit -m "Update DocMind app"
git push origin master
```

Before committing, check that no secret values or `.idea/` files appear in the staged list. The repository ignores `.idea/`; do not force-add it. GitHub may ask you to authenticate through your configured Git credential manager.

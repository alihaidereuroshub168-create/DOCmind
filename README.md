# DocMind Local

**Local-First AI Document Assistant** — a Flutter app that lets you import
PDF, TXT and MD documents and ask questions about them. Indexing and search
run entirely on the device; only the most relevant chunks are sent to a
free-tier LLM to generate a cited, streamed answer.

## How it works

```
Import ──► Extract text ──► Chunk (560 chars, 80 overlap, background isolate)
       ──► Embed on-device (MediaPipe Universal Sentence Encoder, 100-dim)
       ──► Store in ObjectBox with an HNSW vector index

Ask ──► Embed question on-device ──► Hybrid search (HNSW + keyword boost)
    ──► Top 4 chunks ──► Groq LLM (SSE streaming) ──► Cited answer
    ──► Tap a citation chip to see the exact source chunk
```

- **Local-first:** documents never leave the phone. Only the top 4 retrieved
  chunks plus your question are sent for answer generation.
- **Guardrail:** if the best chunk scores below the calibrated threshold
  (0.70), the LLM is not called and the app replies
  *"Not found in your documents."* The system prompt also restricts the
  model to the provided sources, so it cannot hallucinate outside knowledge.
- **Hybrid retrieval:** pure vector search is weak for very short questions,
  so keyword matches (exact words, digit tokens like `k2`, and exact phrases)
  boost chunk ranking.
- **Cost:** $0. Embeddings and vector search are on-device; the LLM runs on
  Groq's free tier.

## Tech stack

| Layer | Choice |
|---|---|
| UI / state | Flutter + Riverpod |
| File picking | `file_picker` |
| PDF text | `read_pdf_text` (page-wise, for real page citations) |
| Chunking | Custom, in a background isolate via `compute()` |
| Embeddings | `mediapipe_text` — Universal Sentence Encoder (100-dim, 5.8 MB bundled model) |
| Vector store | ObjectBox with `@HnswIndex` (cosine distance) |
| LLM | Groq `openai/gpt-oss-20b`, OpenAI-compatible API, SSE streaming |

## Setup

Requirements: Flutter SDK, Android device/emulator with **API 28+**
(MediaPipe requirement), and a free Groq API key from
[console.groq.com](https://console.groq.com) (no credit card needed).

```bash
# 1. Install dependencies
flutter pub get

# 2. Download and bundle the on-device embedding model (one time)
dart run mediapipe_core:bundle_models

# 3. Generate ObjectBox code (only needed if entities change;
#    generated files are committed)
dart run build_runner build

# 4. Run with your Groq key (never hardcode it)
flutter run --dart-define=GROQ_API_KEY=gsk_your_key_here
```

In Android Studio you can instead put
`--dart-define=GROQ_API_KEY=gsk_your_key_here` in
**Run → Edit Configurations → Additional run args**, then use the Run button.

## Project structure

```
lib/
  main.dart                     App entry, splash, navigation
  core/theme/                   Emerald + Gold theme
  data/
    models/                     Document and chat models
    ingestion/                  File picker, text extraction, chunker
    embedding/                  MediaPipe embedding service
    store/                      ObjectBox entities and service
    llm/                        Groq streaming service
  providers/                    Riverpod state and the RAG flow
  features/
    documents/                  Import and document library UI
    chat/                       Ask AI UI and citation source sheet
    shared/                     Common header
assets/mediapipe/               Bundled embedding model
```

## Edge cases handled

- **Empty / scanned documents:** if no readable text is found, a clear
  error sheet is shown (OCR is out of scope).
- **Duplicate import:** importing the same file twice is detected.
- **Network failure while streaming:** error bubble with a Retry button;
  the local index stays safe.
- **Out-of-context questions:** answered with
  *"Not found in your documents."* instead of a hallucinated reply.
- **Large files:** chunking runs in a background isolate and embeddings on
  the model's own isolate, so the UI stays smooth. Tested with a 10 MB
  markdown file (~18,000 chunks).

## Notes

- The API key is passed with `--dart-define`, so it never enters the repo.
  For a production app the key should live behind a backend proxy, since
  any key inside an APK can be extracted.
- `lib/objectbox.g.dart` and `lib/objectbox-model.json` are generated but
  committed, as ObjectBox requires.

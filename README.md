# DocMind Local — Local-First AI Document Assistant

DocMind Local is a Flutter app that lets you attach your own documents
(PDF, TXT, Markdown) and ask questions about them in a chat, like
ChatGPT — but the answers come **only from your attached document**,
with sources you can tap to verify.

Everything except the final answer generation happens **on the phone**:
text extraction, chunking, embeddings and vector search are fully
on-device. Only the 3–4 most relevant chunks plus your question are
sent to a free LLM (Groq) to write the answer. Total cost: **$0**.

## How it works

```
Attach file
   |
   v
Extract text (PDFBox / plain text)          [on device]
   |
   v
Split into ~560-character chunks, 80 overlap [background isolate]
   |
   v
Embed each chunk with all-MiniLM-L6-v2       [on device, ONNX]
   |
   v
Store chunks + 384-dim vectors in ObjectBox  [on device, HNSW index]
   |
   v
Ask a question -> embed question -> hybrid search (vector + keyword)
   |
   v
Top chunks + question -> Groq LLM (SSE streaming)
   |
   v
Streamed answer, tap it to see the exact source chunk
```

- **Local-first:** documents never leave the phone. Only the most
  relevant chunks are sent for answer generation.
- **Guardrail:** if the answer is not in the document, the app replies
  "Not found in your documents" instead of hallucinating.
- **Citations:** the model cites sources internally; the UI shows a
  clean answer and tapping it opens the source file, page, similarity
  score and the exact chunk.
- **Separate spaces:** each user name gets its own documents and chat
  history. Nothing mixes between users.
- **Chat history:** previous chats are saved on the device and can be
  reopened from the side drawer, like ChatGPT.

## Tech stack

| Part | Technology |
|---|---|
| App | Flutter (Dart), Riverpod state management |
| File picking | file_picker |
| PDF text extraction | read_pdf_text (Android PDFBox) |
| Chunking | Custom, ~560 chars with 80 overlap, background isolate |
| Embeddings | all-MiniLM-L6-v2, quantized ONNX (23 MB), flutter_onnxruntime |
| Tokenizer | BERT WordPiece, written in Dart |
| Vector database | ObjectBox with HNSW index, cosine distance, 384 dimensions |
| LLM | Groq Cloud free tier, `openai/gpt-oss-20b`, SSE streaming |
| API key | `--dart-define`, never hardcoded |

### About the embedding model

all-MiniLM-L6-v2 (Sentence-Transformers, Apache 2.0) converts every
chunk and every question into a 384-number vector. Sentences with
similar meaning get similar vectors, so the app finds the right part
of the document by meaning, not just keywords. The quantized ONNX
model (23 MB) runs fully on the phone through ONNX Runtime — no
server, no API key, no cost. A multilingual Urdu version exists but
is 118 MB, so the English model was chosen to keep the app light.

## Setup

### Requirements

- Flutter SDK (stable)
- Android device or emulator, **Android 9 (API 28) or newer**
- A free Groq API key from https://console.groq.com (no credit card)
- Windows only: enable **Developer Mode** (Settings -> Privacy &
  security -> For developers) so Flutter plugin symlinks work

### 1. Clone and install packages

```bash
git clone <your-repo-url>
cd docmind_app
flutter pub get
```

### 2. Download the embedding model

The model files go in `assets/models/`. Download them from Hugging Face:

- https://huggingface.co/Xenova/all-MiniLM-L6-v2/resolve/main/onnx/model_quantized.onnx
- https://huggingface.co/Xenova/all-MiniLM-L6-v2/resolve/main/vocab.txt

On Windows PowerShell:

```powershell
mkdir assets\models
Invoke-WebRequest -Uri "https://huggingface.co/Xenova/all-MiniLM-L6-v2/resolve/main/onnx/model_quantized.onnx" -OutFile "assets\models\model_quantized.onnx"
Invoke-WebRequest -Uri "https://huggingface.co/Xenova/all-MiniLM-L6-v2/resolve/main/vocab.txt" -OutFile "assets\models\vocab.txt"
```

### 3. Android ProGuard rule

Create `android/app/proguard-rules.pro` with one line:

```
-keep class ai.onnxruntime.** { *; }
```

### 4. Generate ObjectBox code

```bash
dart run build_runner build
```

This creates `lib/objectbox.g.dart` and `lib/objectbox-model.json`.
Both are committed to the repo; run this again only if the entities
in `lib/data/store/entities.dart` change.

### 5. Run the app

The Groq API key is passed at run time, never written in code:

```bash
flutter run --dart-define=GROQ_API_KEY=gsk_your_key_here
```

In Android Studio instead: Run -> Edit Configurations -> Additional
run args -> `--dart-define=GROQ_API_KEY=gsk_your_key_here`, then use
the green Run button every time.

> Note: `--dart-define` keeps the key out of GitHub, but a key inside
> a built APK can still be extracted. That is acceptable for this
> project; a production app would call the LLM through its own
> backend proxy. Make sure `.idea/` is in `.gitignore` so the Android
> Studio run configuration containing your key is never committed.

## Project structure

```
lib/
  main.dart                        App start: logo screen, welcome, chat
  core/theme/                      Dark emerald + gold theme and colors
  providers/app_providers.dart     Riverpod state: documents, chat, history
  data/
    models/                        Document, chunk and chat models
    ingestion/                     File picking, text extraction, chunker
    embedding/embedding_service.dart  MiniLM ONNX + WordPiece tokenizer
    store/                         ObjectBox entities and database service
    llm/groq_service.dart          Groq streaming client (SSE)
  features/chat/                   Chat screen, history drawer, source sheet
assets/
  icon.png                         App logo
  models/                          MiniLM ONNX model + vocabulary
```

## Edge cases handled

- **Empty or scanned PDF:** clear "no readable text" message (OCR is
  out of scope).
- **Unsupported file type:** only PDF, TXT and Markdown are accepted.
- **Network failure while streaming:** error message with a Retry
  button; documents and the local index stay safe.
- **Out-of-context question:** "Not found in your documents" — the
  model is instructed to answer only from the retrieved chunks, and
  weak matches never reach it without a document attached.
- **"What is in this document?"** overview questions sample chunks
  from across the whole document and summarise its main topics.
- **Duplicate file in the same space:** the already-indexed copy is
  attached instead of indexing again.
- **Large files:** chunking runs in a background isolate and the
  embedding model on its own thread, so the UI stays smooth while
  indexing. Only document summaries are kept in RAM.

## Demo

A 1–2 minute screen recording shows: logo and welcome screen,
attaching a document with the indexing animation, asking "what is in
this document?", a specific question with a streamed answer, tapping
the answer to see the source, an out-of-context question returning
"Not found in your documents", and the chat history drawer.

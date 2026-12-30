import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:read_pdf_text/read_pdf_text.dart';

import '../embedding/embedding_service.dart';
import '../models/document_models.dart';
import 'chunker.dart';

/// Progress stages shown in the indexing sheet while importing.
enum ImportStage { picking, extracting, chunking, embedding, done }

/// A picked document plus one embedding vector per chunk, in the
/// same order as [ImportedDocument.chunks].
class ImportResult {
  const ImportResult({required this.document, required this.embeddings});

  final ImportedDocument document;
  final List<List<double>> embeddings;
}

typedef ImportProgress = void Function(ImportStage stage);

/// Picks one PDF/TXT/MD file, extracts its text, and splits it into
/// overlapping chunks inside a background isolate.
///
/// Returns null if the user cancels the picker.
/// Throws [EmptyDocumentException] if the file has no readable text.
Future<ImportResult?> pickAndImportDocument({
  ImportProgress? onProgress,
}) async {
  onProgress?.call(ImportStage.picking);

  // FileType.any, not custom: Android's file picker greys out .md
  // files because many devices have no MIME type registered for
  // markdown. We validate the extension ourselves instead.
  final picked = await FilePicker.pickFile(type: FileType.any);
  if (picked == null) return null; // user cancelled

  final name = picked.name;
  final extension = (picked.extension ?? '').toLowerCase();
  if (!const {'pdf', 'txt', 'md', 'markdown'}.contains(extension)) {
    throw FormatException('Unsupported file type: .$extension');
  }
  final bytes = await picked.readAsBytes();

  onProgress?.call(ImportStage.extracting);
  final pages = await _extractPages(name, extension, bytes);

  onProgress?.call(ImportStage.chunking);
  final chunks = <DocChunk>[];
  for (var i = 0; i < pages.length; i++) {
    // Chunking runs in a background isolate so the UI stays smooth
    // even for a large document.
    final pageChunks = await compute(chunkPageInIsolate, pages[i]);
    for (final text in pageChunks) {
      chunks.add(
        DocChunk(index: chunks.length, text: text, page: i + 1),
      );
    }
  }

  if (chunks.isEmpty) {
    throw EmptyDocumentException(name);
  }

  // Embed every chunk on-device. The model runs on its own isolate,
  // so the UI stays smooth while this loops.
  onProgress?.call(ImportStage.embedding);
  final embeddings = <List<double>>[];
  for (final chunk in chunks) {
    embeddings.add(await EmbeddingService.instance.embed(chunk.text));
  }

  onProgress?.call(ImportStage.done);
  return ImportResult(
    document: ImportedDocument(
      name: name,
      extension: extension,
      sizeBytes: bytes.length,
      pageCount: pages.length,
      chunks: chunks,
      importedAt: DateTime.now(),
    ),
    embeddings: embeddings,
  );
}

/// Returns the document text as a list of pages.
/// PDFs keep real page numbers; TXT/MD are a single page.
Future<List<String>> _extractPages(
    String name,
    String extension,
    Uint8List bytes,
    ) async {
  if (extension == 'pdf') {
    // read_pdf_text needs a real file path, so write the picked
    // bytes to a temporary file first, then delete it.
    final tempDir = await getTemporaryDirectory();
    final tempFile = File('${tempDir.path}/docmind_import.pdf');
    await tempFile.writeAsBytes(bytes, flush: true);
    try {
      final pages = await ReadPdfText.getPDFtextPaginated(tempFile.path);
      return pages;
    } finally {
      if (await tempFile.exists()) await tempFile.delete();
    }
  }

  // TXT / MD: decode as UTF-8, tolerating a few bad bytes.
  final text = utf8.decode(bytes, allowMalformed: true);
  return [text];
}

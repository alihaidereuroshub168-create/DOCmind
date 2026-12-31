/// Real document models for Phase 2 ingestion.
/// Phase 3 will store these chunks (plus embeddings) in ObjectBox.

class DocChunk {
  const DocChunk({
    required this.index,
    required this.text,
    required this.page,
  });

  /// 0-based position of this chunk inside its document.
  final int index;

  /// The chunk text (~500-600 characters, ~80 char overlap with neighbours).
  final String text;

  /// 1-based page number for PDFs. 1 for TXT/MD files.
  final int page;
}

class ImportedDocument {
  const ImportedDocument({
    required this.name,
    required this.extension,
    required this.sizeBytes,
    required this.pageCount,
    required this.chunks,
    required this.importedAt,
    this.storedChunkCount,
  });

  final String name;
  final String extension;
  final int sizeBytes;
  final int pageCount;
  final List<DocChunk> chunks;
  final DateTime importedAt;

  /// Chunk count when [chunks] is not loaded into memory (document
  /// list summaries). Keeping every chunk text of a large document
  /// in RAM wastes memory; the database holds them instead.
  final int? storedChunkCount;

  int get chunkCount => storedChunkCount ?? chunks.length;

  /// Same document without chunk texts, for keeping in UI state.
  ImportedDocument summary() => ImportedDocument(
    name: name,
    extension: extension,
    sizeBytes: sizeBytes,
    pageCount: pageCount,
    chunks: const [],
    importedAt: importedAt,
    storedChunkCount: chunkCount,
  );

  String get sizeLabel {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

/// Thrown when a picked file has no readable text
/// (empty file, or a scanned/image-only PDF).
class EmptyDocumentException implements Exception {
  const EmptyDocumentException(this.fileName);

  final String fileName;

  @override
  String toString() => 'No readable text found in $fileName';
}

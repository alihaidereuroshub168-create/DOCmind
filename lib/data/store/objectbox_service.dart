import 'package:path_provider/path_provider.dart';

import '../../objectbox.g.dart';
import '../models/document_models.dart';
import 'entities.dart';

/// A chunk returned by vector search, with how close it is to the
/// question. [similarity] is cosine similarity: higher = closer
/// meaning. ObjectBox reports cosine distance, so similarity is
/// 1 - distance.
class RetrievedChunk {
  const RetrievedChunk({
    required this.documentName,
    required this.page,
    required this.text,
    required this.similarity,
  });

  final String documentName;
  final int page;
  final String text;
  final double similarity;
}

/// The app-wide store, opened in main() before runApp.
late final ObjectBoxService objectBox;

/// Owns the ObjectBox store: documents, chunks and their embedding
/// vectors, persisted on the device.
class ObjectBoxService {
  ObjectBoxService._(this._store);

  final Store _store;

  static ObjectBoxService? _instance;

  static Future<ObjectBoxService> init() async {
    final existing = _instance;
    if (existing != null) return existing;
    final dir = await getApplicationDocumentsDirectory();
    final store = await openStore(directory: '${dir.path}/objectbox');
    final service = ObjectBoxService._(store);
    _instance = service;
    return service;
  }

  Box<DocumentEntity> get _documents => _store.box<DocumentEntity>();
  Box<ChunkEntity> get _chunks => _store.box<ChunkEntity>();

  bool hasDocument(String name) {
    final query = _documents.query(DocumentEntity_.name.equals(name)).build();
    try {
      return query.count() > 0;
    } finally {
      query.close();
    }
  }

  /// Saves a document and all its chunks with embeddings in one
  /// transaction, so a failure never leaves a half-imported document.
  void saveDocument(
      ImportedDocument doc,
      List<List<double>> embeddings,
      ) {
    _store.runInTransaction(TxMode.write, () {
      _documents.put(
        DocumentEntity(
          name: doc.name,
          extension: doc.extension,
          sizeBytes: doc.sizeBytes,
          pageCount: doc.pageCount,
          chunkCount: doc.chunkCount,
          importedAtMillis: doc.importedAt.millisecondsSinceEpoch,
        ),
      );
      _chunks.putMany([
        for (var i = 0; i < doc.chunks.length; i++)
          ChunkEntity(
            documentName: doc.name,
            chunkIndex: doc.chunks[i].index,
            page: doc.chunks[i].page,
            text: doc.chunks[i].text,
            embedding: embeddings[i],
          ),
      ]);
    });
  }

  /// All saved documents, newest first, with their chunks.
  List<ImportedDocument> loadDocuments() {
    final entities = _documents.getAll()
      ..sort((a, b) => b.importedAtMillis.compareTo(a.importedAtMillis));
    return [
      for (final e in entities)
        ImportedDocument(
          name: e.name,
          extension: e.extension,
          sizeBytes: e.sizeBytes,
          pageCount: e.pageCount,
          importedAt: DateTime.fromMillisecondsSinceEpoch(e.importedAtMillis),
          chunks: _chunksOf(e.name),
        ),
    ];
  }

  List<DocChunk> _chunksOf(String documentName) {
    final query = _chunks
        .query(ChunkEntity_.documentName.equals(documentName))
        .order(ChunkEntity_.chunkIndex)
        .build();
    try {
      return [
        for (final c in query.find())
          DocChunk(index: c.chunkIndex, text: c.text, page: c.page),
      ];
    } finally {
      query.close();
    }
  }

  /// Removes a document and every chunk belonging to it.
  void deleteDocument(String name) {
    _store.runInTransaction(TxMode.write, () {
      final docQuery =
      _documents.query(DocumentEntity_.name.equals(name)).build();
      try {
        _documents.removeMany(docQuery.findIds());
      } finally {
        docQuery.close();
      }
      final chunkQuery =
      _chunks.query(ChunkEntity_.documentName.equals(name)).build();
      try {
        _chunks.removeMany(chunkQuery.findIds());
      } finally {
        chunkQuery.close();
      }
    });
  }

  /// Vector search: the [k] chunks whose meaning is closest to
  /// [queryVector], best first.
  List<RetrievedChunk> search(List<double> queryVector, {int k = 4}) {
    final query = _chunks
        .query(ChunkEntity_.embedding.nearestNeighborsF32(queryVector, k))
        .build();
    try {
      return [
        for (final hit in query.findWithScores())
          RetrievedChunk(
            documentName: hit.object.documentName,
            page: hit.object.page,
            text: hit.object.text,
            similarity: 1 - hit.score,
          ),
      ];
    } finally {
      query.close();
    }
  }
}

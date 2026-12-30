import 'package:objectbox/objectbox.dart';

/// One imported document, stored in ObjectBox so it survives app
/// restarts.
@Entity()
class DocumentEntity {
  DocumentEntity({
    this.id = 0,
    required this.name,
    required this.extension,
    required this.sizeBytes,
    required this.pageCount,
    required this.chunkCount,
    required this.importedAtMillis,
  });

  @Id()
  int id;

  /// Unique file name; importing the same name again is rejected.
  @Unique()
  String name;

  String extension;
  int sizeBytes;
  int pageCount;
  int chunkCount;

  /// Milliseconds since epoch.
  int importedAtMillis;
}

/// One text chunk plus its on-device embedding vector.
/// Vector size 100 was verified on device with the Universal
/// Sentence Encoder model (EMBED_TEST dimension=100).
@Entity()
class ChunkEntity {
  ChunkEntity({
    this.id = 0,
    required this.documentName,
    required this.chunkIndex,
    required this.page,
    required this.text,
    this.embedding,
  });

  @Id()
  int id;

  String documentName;
  int chunkIndex;

  /// 1-based page number (1 for TXT/MD).
  int page;

  String text;

  @Property(type: PropertyType.floatVector)
  @HnswIndex(dimensions: 100, distanceType: VectorDistanceType.cosine)
  List<double>? embedding;
}


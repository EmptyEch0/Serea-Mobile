// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'chunk_entity.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class ChunkEntityAdapter extends TypeAdapter<ChunkEntity> {
  @override
  final typeId = 4;

  @override
  ChunkEntity read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return ChunkEntity(
      id: fields[0] as String,
      documentId: fields[1] as String,
      pageNumber: (fields[2] as num).toInt(),
      text: fields[3] as String,
      embedding: (fields[4] as List).cast<double>(),
    );
  }

  @override
  void write(BinaryWriter writer, ChunkEntity obj) {
    writer
      ..writeByte(5)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.documentId)
      ..writeByte(2)
      ..write(obj.pageNumber)
      ..writeByte(3)
      ..write(obj.text)
      ..writeByte(4)
      ..write(obj.embedding);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChunkEntityAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

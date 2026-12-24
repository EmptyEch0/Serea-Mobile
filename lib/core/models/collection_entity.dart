/// Collection entity for DocFusion AI.
///
/// Represents a user-created folder or collection that groups documents.
import 'package:hive_ce/hive.dart';

part 'collection_entity.g.dart';

@HiveType(typeId: 1)
class CollectionEntity extends HiveObject {
  @HiveField(0)
  final String id;

  @HiveField(1)
  String name;

  @HiveField(2)
  final String? icon;

  @HiveField(3)
  final DateTime createdAt;

  @HiveField(4)
  DateTime modifiedAt;

  @HiveField(5)
  final String? color;

  CollectionEntity({
    required this.id,
    required this.name,
    this.icon,
    required this.createdAt,
    DateTime? modifiedAt,
    this.color,
  }) : modifiedAt = modifiedAt ?? DateTime.now();

  CollectionEntity copyWith({
    String? id,
    String? name,
    String? icon,
    DateTime? createdAt,
    DateTime? modifiedAt,
    String? color,
  }) {
    return CollectionEntity(
      id: id ?? this.id,
      name: name ?? this.name,
      icon: icon ?? this.icon,
      createdAt: createdAt ?? this.createdAt,
      modifiedAt: modifiedAt ?? this.modifiedAt,
      color: color ?? this.color,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is CollectionEntity && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

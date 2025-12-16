import 'package:flutter/material.dart';
import 'color_hex.dart';

class Category {
  final int? id;
  final String name;
  final String type; // 'income' | 'expense'
  final String colorHex;
  final String? icon;

  const Category({
    this.id,
    required this.name,
    required this.type,
    required this.colorHex,
    this.icon,
  });

  Color get color => colorFromHex(colorHex);

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'type': type,
    'color_hex': colorHex,
    'icon': icon,
  };

  static Category fromMap(Map<String, Object?> m) => Category(
    id: m['id'] as int?,
    name: m['name'] as String,
    type: m['type'] as String,
    colorHex: m['color_hex'] as String,
    icon: m['icon'] as String?,
  );
}

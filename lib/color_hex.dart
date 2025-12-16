import 'package:flutter/material.dart';

Color colorFromHex(String hex) {
  final buffer = StringBuffer();
  var clean = hex.replaceFirst('#', '');
  if (clean.length == 6) buffer.write('ff');
  buffer.write(clean);
  return Color(int.parse(buffer.toString(), radix: 16));
}

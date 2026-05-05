import 'package:flutter/material.dart';

/// Modes d'édition disponibles dans l'éditeur
enum EditMode { none, text, draw, filter }

/// Styles de fond pour les éléments de texte
enum TextBackgroundStyle { none, solid, semiTransparent, outline }

/// Modèle pour un élément de texte éditable et transformable
class EditableTextElement {
  final String id;
  final String text;
  final Color color;
  final double fontSize;
  final FontWeight fontWeight;
  final TextBackgroundStyle backgroundStyle;
  final Color backgroundColor;
  final Offset position;
  final Size size;
  final Matrix4 transform;

  EditableTextElement({
    required this.id,
    required this.text,
    this.color = Colors.white,
    this.fontSize = 24.0,
    this.fontWeight = FontWeight.normal,
    this.backgroundStyle = TextBackgroundStyle.none,
    this.backgroundColor = Colors.black,
    this.position = const Offset(0.5, 0.5),
    this.size = const Size(100, 50),
    Matrix4? transform,
  }) : transform = transform ?? Matrix4.identity();

  EditableTextElement copyWith({
    String? id,
    String? text,
    Color? color,
    double? fontSize,
    FontWeight? fontWeight,
    TextBackgroundStyle? backgroundStyle,
    Color? backgroundColor,
    Offset? position,
    Size? size,
    Matrix4? transform,
  }) {
    return EditableTextElement(
      id: id ?? this.id,
      text: text ?? this.text,
      color: color ?? this.color,
      fontSize: fontSize ?? this.fontSize,
      fontWeight: fontWeight ?? this.fontWeight,
      backgroundStyle: backgroundStyle ?? this.backgroundStyle,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      position: position ?? this.position,
      size: size ?? this.size,
      transform: transform ?? this.transform,
    );
  }
}

/// Modèle pour un trait de dessin à main levée
class DrawingStroke {
  final List<Offset> points;
  final Color color;
  final double strokeWidth;

  DrawingStroke({
    required this.points,
    required this.color,
    required this.strokeWidth,
  });

  Paint get paint => Paint()
    ..color = color
    ..strokeWidth = strokeWidth
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;
}

/// Modèle pour un filtre d'image
class MediaFilter {
  final String name;
  final String displayName;
  final ColorFilter? filter;

  const MediaFilter({
    required this.name,
    required this.displayName,
    this.filter,
  });

  static List<MediaFilter> predefinedFilters = [
    const MediaFilter(name: 'none', displayName: 'Normal'),
    const MediaFilter(
      name: 'sepia',
      displayName: 'Sépia',
      filter: ColorFilter.matrix([
        0.393, 0.769, 0.189, 0, 0,
        0.349, 0.686, 0.168, 0, 0,
        0.272, 0.534, 0.131, 0, 0,
        0, 0, 0, 1, 0,
      ]),
    ),
    const MediaFilter(
      name: 'grayscale',
      displayName: 'Noir & Blanc',
      filter: ColorFilter.matrix([
        0.2126, 0.7152, 0.0722, 0, 0,
        0.2126, 0.7152, 0.0722, 0, 0,
        0.2126, 0.7152, 0.0722, 0, 0,
        0, 0, 0, 1, 0,
      ]),
    ),
    const MediaFilter(
      name: 'invert',
      displayName: 'Inversé',
      filter: ColorFilter.matrix([
        -1, 0, 0, 0, 255,
        0, -1, 0, 0, 255,
        0, 0, -1, 0, 255,
        0, 0, 0, 1, 0,
      ]),
    ),
  ];
}

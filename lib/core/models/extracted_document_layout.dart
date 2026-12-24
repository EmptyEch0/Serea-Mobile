/// Element type for parsed document layout.
enum DocumentElementType {
  heading,
  paragraph,
  image,
}

/// Represents a styled text element extracted from a document.
class ExtractedElement {
  final String text;
  final DocumentElementType type;
  final double fontSize;
  final bool isBold;
  final bool isItalic;
  final bool isUnderline;
  final String alignment; // 'left', 'center', 'right', 'justify'
  final String? colorHex;
  final double lineSpacingPt; // 0 = auto
  final double spaceBeforePt;
  final double spaceAfterPt;
  final bool isListItem;
  final int listLevel;
  final String? listPrefix; // e.g. '•', '1.', 'a.'
  final int pageNumber; // 1-indexed, 0 = unknown

  const ExtractedElement({
    required this.text,
    required this.type,
    this.fontSize = 11.0,
    this.isBold = false,
    this.isItalic = false,
    this.isUnderline = false,
    this.alignment = 'left',
    this.colorHex,
    this.lineSpacingPt = 0.0,
    this.spaceBeforePt = 0.0,
    this.spaceAfterPt = 4.0,
    this.isListItem = false,
    this.listLevel = 0,
    this.listPrefix,
    this.pageNumber = 0,
  });

  bool get isHeading => type == DocumentElementType.heading;

  Map<String, dynamic> toJson() => {
        'text': text,
        'type': type.name,
        'fontSize': fontSize,
        'isBold': isBold,
        'isItalic': isItalic,
        'isUnderline': isUnderline,
        'alignment': alignment,
        'colorHex': colorHex,
        'lineSpacingPt': lineSpacingPt,
        'spaceBeforePt': spaceBeforePt,
        'spaceAfterPt': spaceAfterPt,
        'isListItem': isListItem,
        'listLevel': listLevel,
        'listPrefix': listPrefix,
        'pageNumber': pageNumber,
      };

  factory ExtractedElement.fromJson(Map<String, dynamic> json) {
    return ExtractedElement(
      text: json['text'] as String,
      type: DocumentElementType.values.firstWhere(
        (e) => e.name == json['type'],
        orElse: () => DocumentElementType.paragraph,
      ),
      fontSize: (json['fontSize'] as num?)?.toDouble() ?? 11.0,
      isBold: json['isBold'] as bool? ?? false,
      isItalic: json['isItalic'] as bool? ?? false,
      isUnderline: json['isUnderline'] as bool? ?? false,
      alignment: json['alignment'] as String? ?? 'left',
      colorHex: json['colorHex'] as String?,
      lineSpacingPt: (json['lineSpacingPt'] as num?)?.toDouble() ?? 0.0,
      spaceBeforePt: (json['spaceBeforePt'] as num?)?.toDouble() ?? 0.0,
      spaceAfterPt: (json['spaceAfterPt'] as num?)?.toDouble() ?? 4.0,
      isListItem: json['isListItem'] as bool? ?? false,
      listLevel: json['listLevel'] as int? ?? 0,
      listPrefix: json['listPrefix'] as String?,
      pageNumber: json['pageNumber'] as int? ?? 0,
    );
  }
}

/// The layout representation of a parsed document.
class ExtractedDocumentLayout {
  final List<ExtractedElement> elements;

  const ExtractedDocumentLayout({required this.elements});

  bool get isEmpty => elements.isEmpty;

  String get fullText => elements.map((e) => e.text).join('\n\n');

  Map<String, dynamic> toJson() => {
        'elements': elements.map((e) => e.toJson()).toList(),
      };

  factory ExtractedDocumentLayout.fromJson(Map<String, dynamic> json) {
    final list = json['elements'] as List?;
    return ExtractedDocumentLayout(
      elements: list != null
          ? list.map((e) => ExtractedElement.fromJson(e as Map<String, dynamic>)).toList()
          : [],
    );
  }
}

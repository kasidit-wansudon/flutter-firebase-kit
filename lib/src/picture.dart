import 'dart:typed_data';

/// A picture that is good enough for the storage rules: a type they accept,
/// and not too large.
class Picture {
  const Picture._(this.bytes, this.contentType);

  /// Throws a [PictureProblem].
  factory Picture(Uint8List bytes) {
    if (bytes.length >= maxBytes) throw PictureProblem.tooLarge;
    final type = _typeOf(bytes);
    if (type == null) throw PictureProblem.notAPicture;
    return Picture._(bytes, type);
  }

  static const maxBytes = 5 * 1024 * 1024;

  final Uint8List bytes;
  final String contentType;

  /// Looks at the first bytes. The name of a file says nothing, and the type
  /// that a browser reports is made from the name.
  static String? _typeOf(Uint8List bytes) {
    bool has(List<int> signature, [int at = 0]) {
      if (bytes.length < at + signature.length) return false;
      for (final (i, byte) in signature.indexed) {
        if (bytes[at + i] != byte) return false;
      }
      return true;
    }

    if (has([0xff, 0xd8, 0xff])) return 'image/jpeg';
    if (has([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) {
      return 'image/png';
    }
    if (has('GIF8'.codeUnits)) return 'image/gif';
    if (has('RIFF'.codeUnits) && has('WEBP'.codeUnits, 8)) return 'image/webp';
    return null;
  }
}

enum PictureProblem implements Exception {
  tooLarge('Pictures can have up to 5 MB.'),
  notAPicture('Only JPEG, PNG, WebP and GIF pictures work here.');

  const PictureProblem(this.message);

  final String message;
}

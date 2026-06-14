import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

/// Loads remote raster images in a way that survives **marginal / odd JPEGs**
/// that Android's `ImageDecoder` rejects (`DecodeException` / "unimplemented",
/// Skia "Corrupt JPEG" for streams the pure-Dart decoder can still read).
///
/// Flow: HTTP GET → magic-byte check → `instantiateImageCodec` → on failure,
/// `package:image` decode and re-encode as PNG for `Image.memory`.
class SafeNetworkImage extends StatefulWidget {
  const SafeNetworkImage({
    super.key,
    required this.uri,
    this.headers = const {},
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.width,
    this.height,
    this.errorBuilder,
    this.loadingBuilder,
    this.semanticLabel,
  });

  final String uri;
  final Map<String, String> headers;
  final BoxFit fit;
  final AlignmentGeometry alignment;
  final double? width;
  final double? height;
  final ImageErrorWidgetBuilder? errorBuilder;
  final ImageLoadingBuilder? loadingBuilder;
  final String? semanticLabel;

  @override
  State<SafeNetworkImage> createState() => _SafeNetworkImageState();
}

class _SafeNetworkImageState extends State<SafeNetworkImage> {
  Uint8List? _bytes;
  bool _failed = false;
  ImageChunkEvent? _chunkEvent;

  @override
  void initState() {
    super.initState();
    _startLoad();
  }

  @override
  void didUpdateWidget(SafeNetworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uri != widget.uri) {
      _startLoad();
    }
  }

  void _startLoad() {
    if (widget.uri.isEmpty) {
      setState(() {
        _bytes = null;
        _chunkEvent = null;
        _failed = true;
      });
      return;
    }
    setState(() {
      _bytes = null;
      _chunkEvent = null;
      _failed = false;
    });
    _load();
  }

  Future<void> _load() async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
      ),
    );
    try {
      final response = await dio.get<List<int>>(
        widget.uri,
        options: Options(
          responseType: ResponseType.bytes,
          headers: widget.headers.isEmpty ? null : widget.headers,
          validateStatus: (code) => code == 200,
        ),
        onReceiveProgress: (received, total) {
          if (!mounted || widget.loadingBuilder == null) return;
          setState(() {
            _chunkEvent = ImageChunkEvent(
              cumulativeBytesLoaded: received,
              expectedTotalBytes: total >= 0 ? total : null,
            );
          });
        },
      );
      if (!mounted) return;
      final data = response.data;
      if (data == null || data.isEmpty) {
        if (kDebugMode) {
          debugPrint('[SafeNetworkImage] empty body url=${widget.uri.split('?').first}');
        }
        setState(() => _failed = true);
        return;
      }
      final raw = Uint8List.fromList(data);
      if (!_looksLikeImageBytes(raw)) {
        if (kDebugMode) {
          final head = raw.length >= 12 ? raw.sublist(0, 12) : raw;
          debugPrint(
            '[SafeNetworkImage] not image magic bytes (len=${raw.length}) '
            'first12=$head url=${widget.uri.split('?').first}',
          );
        }
        setState(() => _failed = true);
        return;
      }
      final forUi = await _decodeForUi(raw);
      if (!mounted) return;
      if (forUi == null) {
        if (kDebugMode) {
          debugPrint('[SafeNetworkImage] decode failed url=${widget.uri.split('?').first}');
        }
        setState(() => _failed = true);
        return;
      }
      setState(() {
        _bytes = forUi;
        _chunkEvent = null;
      });
    } catch (e) {
      if (kDebugMode) {
        if (e is DioException) {
          final code = e.response?.statusCode;
          final ct = e.response?.headers.value('content-type');
          debugPrint(
            '[SafeNetworkImage] GET failed url=${widget.uri.split('?').first} '
            'status=$code content-type=$ct dioType=${e.type} ${e.message}',
          );
          final bytes = e.response?.data;
          if (bytes is List<int> && bytes.isNotEmpty) {
            final take = bytes.length > 200 ? 200 : bytes.length;
            final asStr = String.fromCharCodes(bytes.sublist(0, take));
            debugPrint('[SafeNetworkImage] error body preview: $asStr');
          }
        } else {
          debugPrint('[SafeNetworkImage] load error: $e');
        }
      }
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      final builder = widget.errorBuilder;
      if (builder != null) {
        return builder(
          context,
          StateError('SafeNetworkImage failed for ${widget.uri}'),
          StackTrace.current,
        );
      }
      return const SizedBox.shrink();
    }

    final displayBytes = _bytes;
    if (displayBytes == null) {
      if (widget.loadingBuilder != null) {
        final event = _chunkEvent ??
            const ImageChunkEvent(
              cumulativeBytesLoaded: 0,
              expectedTotalBytes: null,
            );
        return widget.loadingBuilder!(
          context,
          const SizedBox.shrink(),
          event,
        );
      }
      return const Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    return Image.memory(
      displayBytes,
      fit: widget.fit,
      alignment: widget.alignment,
      width: widget.width,
      height: widget.height,
      errorBuilder: widget.errorBuilder,
      semanticLabel: widget.semanticLabel,
    );
  }
}

bool _looksLikeImageBytes(Uint8List bytes) {
  if (bytes.length < 12) return false;
  // JPEG
  if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) return true;
  // PNG
  if (bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return true;
  }
  // GIF
  if (bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46) return true;
  // WEBP (RIFF....WEBP)
  if (bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return true;
  }
  // AVIF (RIFF....AVIF)
  if (bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x41 &&
      bytes[9] == 0x56 &&
      bytes[10] == 0x49 &&
      bytes[11] == 0x46) {
    return true;
  }
  return false;
}

Future<Uint8List?> _decodeForUi(Uint8List raw) async {
  try {
    final codec = await ui.instantiateImageCodec(raw);
    try {
      await codec.getNextFrame();
    } finally {
      codec.dispose();
    }
    return raw;
  } catch (_) {
    try {
      var decoded = img.decodeImage(raw);
      if (decoded == null) return null;
      const maxSide = 4096;
      if (decoded.width > maxSide || decoded.height > maxSide) {
        if (decoded.width >= decoded.height) {
          decoded = img.copyResize(decoded, width: maxSide);
        } else {
          decoded = img.copyResize(decoded, height: maxSide);
        }
      }
      return Uint8List.fromList(img.encodePng(decoded));
    } catch (_) {
      return null;
    }
  }
}

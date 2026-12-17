import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

const _paper = Color(0xFFF7F6F2);
const _ink = Color(0xFF1A1A1A);
const _line = Color(0xFFE0DDD5);
const _channel = MethodChannel('com.example.sefer/embedding');

/// Picks an image, opens a 1:1 grid-overlay crop & center dialog,
/// exports at 512x512, and compresses to ~10–20 KB.
Future<String?> pickCropAndCompressAvatar(BuildContext context) async {
  final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (picked == null || !context.mounted) return null;

  final croppedPngPath = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AvatarCropDialog(imagePath: picked.path),
  );
  if (croppedPngPath == null) return null;

  String finalPath = croppedPngPath;
  final tempFilesToClean = <String>[];
  for (final q in const [40, 22]) {
    try {
      final compressed = await _channel.invokeMethod<String>('compressImage', {
        'path': croppedPngPath,
        'quality': q,
      });
      if (compressed != null && compressed.isNotEmpty) {
        if (finalPath != croppedPngPath && finalPath != compressed) {
          tempFilesToClean.add(finalPath);
        }
        finalPath = compressed;
        final size = await File(finalPath).length();
        if (size <= 22 * 1024) break;
      }
    } catch (_) {
      break;
    }
  }
  if (finalPath != croppedPngPath) {
    tempFilesToClean.add(croppedPngPath);
  }
  for (final p in tempFilesToClean) {
    try {
      await File(p).delete();
    } catch (_) {}
  }
  return finalPath;
}

class AvatarCropDialog extends StatefulWidget {
  const AvatarCropDialog({super.key, required this.imagePath});

  final String imagePath;

  @override
  State<AvatarCropDialog> createState() => _AvatarCropDialogState();
}

class _AvatarCropDialogState extends State<AvatarCropDialog> {
  final _boundaryKey = GlobalKey();
  bool _saving = false;

  Future<void> _save512() async {
    setState(() => _saving = true);
    try {
      final boundary =
          _boundaryKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) {
        if (mounted) setState(() => _saving = false);
        return;
      }
      final pixelRatio = 512.0 / boundary.size.width;
      final image = await boundary.toImage(pixelRatio: pixelRatio);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        if (mounted) setState(() => _saving = false);
        return;
      }
      final dir = await getTemporaryDirectory();
      final outFile = File(
        '${dir.path}/avatar_512_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await outFile.writeAsBytes(byteData.buffer.asUint8List());
      if (mounted) Navigator.of(context).pop(outFile.path);
    } catch (_) {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: _paper,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Crop & Center (512×512)',
              style: TextStyle(
                fontFamily: 'serif',
                fontStyle: FontStyle.italic,
                fontSize: 20,
                color: _ink,
              ),
            ),
            const SizedBox(height: 12),
            AspectRatio(
              aspectRatio: 1,
              child: Container(
                decoration: BoxDecoration(border: Border.all(color: _line)),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    RepaintBoundary(
                      key: _boundaryKey,
                      child: ClipRect(
                        child: InteractiveViewer(
                          minScale: 1.0,
                          maxScale: 4.0,
                          child: Image.file(
                            File(widget.imagePath),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const Center(
                              child: Icon(Icons.broken_image_outlined, color: _ink),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const IgnorePointer(
                      child: CustomPaint(painter: _CropGridPainter()),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _ink,
                      side: const BorderSide(color: _line),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: _ink,
                      foregroundColor: Colors.white,
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                    onPressed: _saving ? null : _save512,
                    child: Text(_saving ? 'Saving...' : 'Use Photo'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CropGridPainter extends CustomPainter {
  const _CropGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.65)
      ..strokeWidth = 1.0;

    for (final f in const [1 / 3, 2 / 3]) {
      canvas.drawLine(
        Offset(size.width * f, 0),
        Offset(size.width * f, size.height),
        p,
      );
      canvas.drawLine(
        Offset(0, size.height * f),
        Offset(size.width, size.height * f),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

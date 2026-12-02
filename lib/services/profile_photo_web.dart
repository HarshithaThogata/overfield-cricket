import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;

import 'package:web/web.dart' as web;

const canChooseProfilePhoto = true;

Future<String?> chooseProfileAvatar() async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'image/jpeg,image/png,image/webp';
  final selected = Completer<web.File?>();
  input.addEventListener(
    'change',
    ((web.Event _) {
      if (!selected.isCompleted) selected.complete(input.files?.item(0));
    }).toJS,
  );
  input.addEventListener(
    'cancel',
    ((web.Event _) {
      if (!selected.isCompleted) selected.complete(null);
    }).toJS,
  );
  input.click();

  final file = await selected.future;
  if (file == null) return null;
  if (file.size > 8 * 1024 * 1024 ||
      !const ['image/jpeg', 'image/png', 'image/webp'].contains(file.type)) {
    throw const FormatException('Choose a JPG, PNG or WebP under 8 MB.');
  }
  final bitmap = await web.window.createImageBitmap(file).toDart;
  try {
    if (bitmap.width * bitmap.height > 32000000) {
      throw const FormatException('Choose an image under 32 megapixels.');
    }
    final ratio = math.min(1.0, 256 / math.max(bitmap.width, bitmap.height));
    final canvas = web.HTMLCanvasElement()
      ..width = math.max(1, (bitmap.width * ratio).round())
      ..height = math.max(1, (bitmap.height * ratio).round());
    final context = canvas.getContext('2d') as web.CanvasRenderingContext2D;
    context.drawImage(bitmap, 0, 0, canvas.width, canvas.height);
    return canvas.toDataURL('image/png').split(',').last;
  } finally {
    bitmap.close();
  }
}

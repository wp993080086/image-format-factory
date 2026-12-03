import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:image_format_factory/core/image/annotation.dart';
import 'package:image_format_factory/core/image/crop_selection.dart';
import 'package:image_format_factory/core/image/image_header_probe.dart';
import 'package:image_format_factory/core/image/resize_geometry.dart';
import 'package:image_format_factory/features/export/export_page.dart';

/// 与生产调用同构：Isolate.run + editedThumbIsolate。
Future<Uint8List?> runThumb(
  Uint8List bytes,
  CropArea? crop,
  bool circle,
  ResizeTarget? resize,
  ImageDimensions sourceSize,
  List<Annotation> annotations,
) => Isolate.run(
  () => editedThumbIsolate(bytes, crop, circle, resize, sourceSize, annotations),
);

Uint8List _previewPng() {
  final image = img.Image(width: 200, height: 100);
  img.fill(image, color: img.ColorRgba8(120, 80, 200, 255));
  return Uint8List.fromList(img.encodePng(image));
}

void main() {
  const sourceSize = ImageDimensions(200, 100);

  test('裁剪矩形选区', () async {
    final bytes = await runThumb(_previewPng(), const CropArea(x: 10, y: 10, width: 80, height: 40), false, null, sourceSize, const []);
    expect(bytes, isNotNull);
    final decoded = img.decodeImage(bytes!)!;
    expect(decoded.width, 80);
    expect(decoded.height, 40);
  });

  test('圆形遮罩', () async {
    final bytes = await runThumb(_previewPng(), const CropArea(x: 0, y: 0, width: 100, height: 100), true, null, sourceSize, const []);
    expect(bytes, isNotNull);
  });

  test('圆形遮罩：无 alpha 通道（3 通道 JPEG 源预览）圆外也要抹透明', () async {
    final rgb = img.Image(width: 200, height: 100, numChannels: 3);
    img.fill(rgb, color: img.ColorRgb8(120, 80, 200));
    final bytes = await runThumb(
      Uint8List.fromList(img.encodePng(rgb)),
      const CropArea(x: 0, y: 0, width: 100, height: 100),
      true,
      null,
      sourceSize,
      const [],
    );
    expect(bytes, isNotNull);
    final decoded = img.decodeImage(bytes!)!;
    // 左上角（圆外）应透明
    expect(decoded.getPixel(0, 0).a, 0);
    // 圆心应不透明
    expect(decoded.getPixel(50, 50).a, 255);
  });

  test('不裁剪', () async {
    final bytes = await runThumb(_previewPng(), null, false, null, sourceSize, const []);
    expect(bytes, isNotNull);
  });

  test('contain 缩放', () async {
    final bytes = await runThumb(
      _previewPng(),
      null,
      false,
      const ResizeTarget(width: 100, height: 100, mode: ResizeMode.contain, backgroundArgb: 0xFFFFFFFF),
      sourceSize,
      const [],
    );
    expect(bytes, isNotNull);
    final decoded = img.decodeImage(bytes!)!;
    expect(decoded.width, 100);
    expect(decoded.height, 100);
  });

  test('文字标注（CJK 字体在 Isolate 内）', () async {
    final bytes = await runThumb(
      _previewPng(),
      null,
      false,
      null,
      sourceSize,
      const [
        Annotation(
          type: AnnotationType.text,
          x1: 10,
          y1: 10,
          x2: 60,
          y2: 30,
          text: '测试',
        ),
      ],
    );
    expect(bytes, isNotNull);
  });
}

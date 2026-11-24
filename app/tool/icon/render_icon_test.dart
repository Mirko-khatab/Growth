// Renders the Growth mark (the sprout in a glowing teal glass circle, same as `GrowthMark`)
// into the source images for the launcher icons and the native splash screen.
//
//   flutter test tool/icon/render_icon_test.dart
//   dart run flutter_launcher_icons && dart run flutter_native_splash:create
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _ink = Color(0xFF0E1A22);
const _navy = Color(0xFF172530);
const _teal = Color(0xFF46BEBC);
const _tealLight = Color(0xFF7ED9D6);

const _out = 'assets/icon';

void main() {
  setUpAll(() async {
    final flutterRoot = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
    final font = File('$flutterRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf');
    await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())))).load();
    Directory(_out).createSync(recursive: true);
  });

  test('render icon sources', () async {
    // full icon: iOS and legacy Android
    await _save('$_out/icon.png', 1024, background: true, markScale: 0.72);
    // adaptive-icon foreground: the launcher crops to the centre ~66%
    await _save('$_out/icon_foreground.png', 1024, background: false, markScale: 0.5);
    // splash: Android 12 shows it inside a circle, so keep it small
    await _save('$_out/splash.png', 768, background: false, markScale: 0.56);
  });
}

Future<void> _save(String path, int size, {required bool background, required double markScale}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final s = size.toDouble();
  final center = Offset(s / 2, s / 2);

  if (background) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, s, s),
      Paint()..shader = ui.Gradient.radial(Offset(s / 2, s * 0.38), s * 0.75, [_navy, _ink]),
    );
  }

  final r = s * markScale / 2;
  // soft glow behind the circle
  canvas.drawCircle(
    center,
    r * 1.02,
    Paint()
      ..color = _teal.withValues(alpha: 0.38)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.32),
  );
  // glass fill: a little brighter at the top
  canvas.drawCircle(
    center,
    r,
    Paint()
      ..shader = ui.Gradient.linear(
        Offset(s / 2, s / 2 - r),
        Offset(s / 2, s / 2 + r),
        [Color.lerp(_navy, _teal, 0.32)!, Color.lerp(_ink, _teal, 0.14)!],
      ),
  );
  canvas.drawCircle(
    center,
    r,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.045
      ..color = _teal.withValues(alpha: 0.6),
  );

  // the sprout glyph, with a light-teal → teal gradient
  final glyph = r * 1.3;
  final builder = ui.ParagraphBuilder(ui.ParagraphStyle(fontFamily: 'MaterialIcons', fontSize: glyph))
    ..pushStyle(ui.TextStyle(
      fontFamily: 'MaterialIcons',
      fontSize: glyph,
      foreground: Paint()
        ..shader = ui.Gradient.linear(
          Offset(s / 2, s / 2 - glyph / 2),
          Offset(s / 2, s / 2 + glyph / 2),
          [_tealLight, _teal],
        ),
    ))
    ..addText(String.fromCharCode(Icons.spa_rounded.codePoint));
  final paragraph = builder.build()..layout(ui.ParagraphConstraints(width: glyph * 2));
  canvas.drawParagraph(paragraph, Offset(s / 2 - paragraph.longestLine / 2, s / 2 - paragraph.height / 2));

  final image = await recorder.endRecording().toImage(size, size);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path).writeAsBytesSync(png!.buffer.asUint8List());
}

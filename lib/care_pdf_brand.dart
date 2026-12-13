// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

Future<pw.MemoryImage> loadCarePdfLogo() async {
  final bytes = await rootBundle.load(
    'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
  );
  return pw.MemoryImage(
    bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
  );
}

pw.Widget carePdfBrand(pw.MemoryImage logo, pw.Font bold) => pw.Row(
  mainAxisSize: pw.MainAxisSize.min,
  children: [
    pw.ClipRRect(
      horizontalRadius: 4,
      verticalRadius: 4,
      child: pw.Image(logo, width: 23, height: 23),
    ),
    pw.SizedBox(width: 6),
    pw.Text(
      'GlucoFree',
      style: pw.TextStyle(
        font: bold,
        fontSize: 10,
        color: PdfColors.blueGrey900,
      ),
    ),
  ],
);

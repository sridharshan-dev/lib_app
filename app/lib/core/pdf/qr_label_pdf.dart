import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../constants/qr_format.dart';

/// Data required for a single A4 sticker label (`F2`).
class QrStickerData {
  const QrStickerData({
    required this.copyCode,
    required this.bookTitle,
    this.shelf,
  });

  final String copyCode;
  final String bookTitle;
  final String? shelf;
}

/// Generates printable A4 QR sticker sheets (3 columns × 8 rows = 24 labels/page)
/// directly on-device with crisp vector QR codes encoding `TM1:<copy_code>`.
class QrLabelPdfBuilder {
  static const int columns = 3;
  static const int rowsPerPage = 8;
  static const int labelsPerPage = columns * rowsPerPage;

  static Future<Uint8List> buildA4Sheet(List<QrStickerData> labels) async {
    final doc = pw.Document(
      title: 'Tend & Mend QR Labels',
      author: 'Tend and Mend Foundation',
    );

    if (labels.isEmpty) {
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (_) => pw.Center(
            child: pw.Text('No book copies selected for QR labels.'),
          ),
        ),
      );
      return doc.save();
    }

    for (var start = 0; start < labels.length; start += labelsPerPage) {
      final slice = labels.skip(start).take(labelsPerPage).toList();
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(18),
          build: (_) => pw.GridView(
            crossAxisCount: columns,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 2.05,
            children: slice.map(_buildLabelTile).toList(),
          ),
        ),
      );
    }

    return doc.save();
  }

  static pw.Widget _buildLabelTile(QrStickerData item) {
    final payload = QrFormat.encodeQrPayload(item.copyCode);
    final safeTitle = item.bookTitle.length > 26
        ? '${item.bookTitle.substring(0, 26)}...'
        : item.bookTitle;

    return pw.Container(
      padding: const pw.EdgeInsets.all(6),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey500, width: 0.7),
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.BarcodeWidget(
            barcode: pw.Barcode.qrCode(),
            data: payload,
            width: 58,
            height: 58,
            drawText: false,
          ),
          pw.SizedBox(width: 8),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              mainAxisAlignment: pw.MainAxisAlignment.center,
              children: [
                pw.Text(
                  item.copyCode,
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 2),
                // ASCII fallback label keeps PDF lightweight without bundling extra font bytes.
                pw.Text(
                  _asciiSafe(safeTitle),
                  maxLines: 2,
                  style: const pw.TextStyle(fontSize: 7.5),
                ),
                if (item.shelf != null && item.shelf!.isNotEmpty) ...[
                  pw.SizedBox(height: 2),
                  pw.Text(
                    'Shelf: ${item.shelf}',
                    style: const pw.TextStyle(
                      fontSize: 7,
                      color: PdfColors.grey700,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Strips characters outside printable ASCII so the default Helvetica PDF font
  /// never crashes on Tamil titles until an optional NotoSansTamil PDF font is passed.
  static String _asciiSafe(String text) {
    final cleaned = text.replaceAll(RegExp(r'[^\x20-\x7E]'), '').trim();
    return cleaned.isEmpty ? 'Library Book' : cleaned;
  }
}

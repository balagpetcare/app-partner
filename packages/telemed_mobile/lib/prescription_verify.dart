import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

/// The QR code on a printed prescription (R10).
///
/// The sheet is handed to the owner, photographed and shown to a pharmacist, so the code carries one
/// opaque token and nothing else: no row id, no patient, no animal, no medicine. What the token means
/// lives in the database, and only a logged-in account can ask this app what it resolves to.
///
/// The format is a contract with the backend (`pranidoctor-backend/src/modules/telemed/service-care/
/// prescription-verify.ts` builds and parses the same string). `PRANIDOCTOR` is checked exactly, so a
/// QR from another product is rejected instead of being sent to the lookup.
const String prescriptionQrPrefix = 'PRANIDOCTOR';
const String prescriptionQrVersion = 'V1';

/// The payload for a token: `PRANIDOCTOR:V1:<token>`.
String prescriptionQrPayload(String token) =>
    '$prescriptionQrPrefix:$prescriptionQrVersion:$token';

/// Reads the token back out of a scanned payload. Null for anything this product did not print.
String? parsePrescriptionQr(String raw) {
  final parts = raw.trim().split(':');
  if (parts.length != 3) return null;
  if (parts[0] != prescriptionQrPrefix || parts[1] != prescriptionQrVersion) {
    return null;
  }
  final token = parts[2];
  return isWellFormedVerifyToken(token) ? token : null;
}

/// A token is 32 base64url characters; the range leaves room for a future format without letting a
/// junk scan through to the endpoint.
bool isWellFormedVerifyToken(String token) =>
    RegExp(r'^[A-Za-z0-9_-]{16,40}$').hasMatch(token);

/// Draws a QR code at [size] logical pixels, dark on transparent — put it on a white surface, since a
/// code printed over the page colour stops scanning at low contrast.
class PrescriptionQr extends StatelessWidget {
  const PrescriptionQr({
    super.key,
    required this.data,
    required this.size,
    this.semanticLabel,
  });

  final String data;
  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Semantics(
    label: semanticLabel,
    image: true,
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _QrPainter(data, const Color(0xFF111111))),
    ),
  );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.data, this.color);

  final String data;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final image = QrImage(QrCode.fromData(data: data, errorCorrectLevel: QrErrorCorrectLevel.M));
    final count = image.moduleCount;
    final module = size.shortestSide / count;
    final paint = Paint()..color = color;
    for (var row = 0; row < count; row++) {
      for (var col = 0; col < count; col++) {
        if (!image.isDark(row, col)) continue;
        // The small overlap hides the seams that appear between neighbouring dark modules on screen.
        canvas.drawRect(
          Rect.fromLTWH(col * module, row * module, module + 0.3, module + 0.3),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter oldDelegate) =>
      oldDelegate.data != data || oldDelegate.color != color;
}

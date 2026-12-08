import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

final List<({String name, Uint8List bytes})> recordedDownloads = [];

void saveFile(Uint8List bytes, String fileName, String mimeType) {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mimeType));
  final url = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName
    ..style.display = 'none';
  web.document.body!.appendChild(anchor);
  anchor.click();
  anchor.remove();
  Future.delayed(
    const Duration(seconds: 30),
    () => web.URL.revokeObjectURL(url),
  );
}

void openUrl(String url) => web.window.open(url, '_blank');

final List<String> openedMailLinks = [];

/// Hands a `mailto:` link to the computer's email app; the page stays.
void openMail(String mailto) => web.window.location.href = mailto;

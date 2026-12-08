import 'dart:typed_data';

/// Files "downloaded" when not running in a browser (used by tests).
final List<({String name, Uint8List bytes})> recordedDownloads = [];

void saveFile(Uint8List bytes, String fileName, String mimeType) {
  recordedDownloads.add((name: fileName, bytes: bytes));
}

void openUrl(String url) {}

/// `mailto:` links opened when not running in a browser (used by tests).
final List<String> openedMailLinks = [];

void openMail(String mailto) => openedMailLinks.add(mailto);

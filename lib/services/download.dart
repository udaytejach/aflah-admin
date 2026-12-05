// Saves generated files. Browser builds trigger a real download; other
// platforms (and widget tests) record the file instead.
export 'download_stub.dart' if (dart.library.js_interop) 'download_web.dart';

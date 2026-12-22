import 'dart:io';

Future<WebSocket> connectRoom(Uri endpoint) async {
  return WebSocket.connect(
    endpoint.toString(),
    compression: CompressionOptions.compressionOff,
  );
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'workshop_http.dart';
import 'workshop_models.dart';

Future<Object?> workshopResponseJson(WorkshopResponse response, {int maxBytes = 1024 * 1024}) async {
  if (response.contentLength != null && response.contentLength! > maxBytes) {
    await response.discard();
    workshopInvalid();
  }
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in response.body.timeout(const Duration(seconds: 30))) {
    if (bytes.length + chunk.length > maxBytes) workshopInvalid();
    bytes.add(chunk);
  }
  try { return jsonDecode(utf8.decode(bytes.takeBytes())); } on FormatException { workshopInvalid(); }
}

WorkshopException workshopTransportError(Object error) {
  if (error is WorkshopException) return error;
  if (error is TimeoutException) return const WorkshopException('workshop_timeout');
  if (error is SocketException || error is HttpException) return const WorkshopException('workshop_network');
  return const WorkshopException('workshop_bad_response');
}

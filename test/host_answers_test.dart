import 'dart:io';

import 'package:farly/discovery/network_context.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a refused connection still counts as an answer', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    expect(await hostAnswers('127.0.0.1', server.port), isTrue);
    final port = server.port;
    await server.close();
    expect(await hostAnswers('127.0.0.1', port), isTrue);
    // Reserved for documentation (RFC 5737): nothing ever answers.
    expect(await hostAnswers('192.0.2.1', 80), isFalse);
  });
}

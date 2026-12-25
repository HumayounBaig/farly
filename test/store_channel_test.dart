import 'package:farly/state/store_channel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('versionAtMost compares dotted numbers', () {
    expect(StoreChannel.versionAtMost('1.0.0', '1.0.1'), isTrue);
    expect(StoreChannel.versionAtMost('1.0.1', '1.0.1'), isTrue);
    expect(StoreChannel.versionAtMost('1.0.1', '1.0.0'), isFalse);
    expect(StoreChannel.versionAtMost('1.0.10', '1.0.9'), isFalse);
    expect(StoreChannel.versionAtMost('1.0', '1.0.0'), isTrue);
  });
}

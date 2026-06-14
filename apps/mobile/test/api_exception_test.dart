import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/network/api_exception.dart';

void main() {
  group('ApiException', () {
    test('isUnauthorized when status 401', () {
      final e = ApiException(message: 'Unauthorized', statusCode: 401);
      expect(e.isUnauthorized, isTrue);
      expect(e.isNotFound, isFalse);
    });

    test('toString includes message and status', () {
      final e = ApiException(message: 'Bad request', statusCode: 400);
      expect(e.toString(), contains('Bad request'));
      expect(e.toString(), contains('400'));
    });
  });
}

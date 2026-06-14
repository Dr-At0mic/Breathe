import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../models/auth_response.dart';
import '../models/register_otp_sent.dart';
import '../models/password_reset_message.dart';
import '../../core/storage/token_storage.dart';

/// Repository for auth operations.
class AuthRepository {
  AuthRepository({
    required ApiClient apiClient,
    required TokenStorage tokenStorage,
  })  : _api = apiClient,
        _storage = tokenStorage;

  final ApiClient _api;
  final TokenStorage _storage;

  Future<void> _persistAuth(AuthResponse auth) async {
    await _storage.saveTokens(
      accessToken: auth.accessToken,
      refreshToken: auth.refreshToken,
      expiresIn: auth.expiresIn,
      user: auth.user.toJson(),
    );
  }

  /// Sign in with email and password.
  Future<AuthResponse> login({
    required String email,
    required String password,
  }) async {
    try {
      final res = await _api.post<Map<String, dynamic>>(
        '/auth/login',
        data: {'email': email, 'password': password},
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');

      final auth = AuthResponse.fromJson(data);
      await _persistAuth(auth);
      return auth;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Start signup — sends 6-digit OTP to email; pending registration in Redis.
  Future<RegisterOtpSent> requestRegisterOtp({
    required String email,
    required String password,
    required String displayName,
  }) async {
    try {
      final res = await _api.post<Map<String, dynamic>>(
        '/auth/register/request-otp',
        data: {
          'email': email,
          'password': password,
          'displayName': displayName,
        },
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return RegisterOtpSent.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Complete signup after OTP verification.
  Future<AuthResponse> verifyRegisterOtp({
    required String email,
    required String otp,
  }) async {
    try {
      final res = await _api.post<Map<String, dynamic>>(
        '/auth/register/verify',
        data: {
          'email': email,
          'otp': otp,
        },
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');

      final auth = AuthResponse.fromJson(data);
      await _persistAuth(auth);
      return auth;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Request password reset OTP.
  Future<PasswordResetMessage> requestPasswordReset({
    required String email,
  }) async {
    try {
      final res = await _api.post<Map<String, dynamic>>(
        '/auth/password-reset/request-otp',
        data: {'email': email},
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return PasswordResetMessage.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Verify OTP and set new password.
  Future<PasswordResetMessage> verifyPasswordReset({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    try {
      final res = await _api.post<Map<String, dynamic>>(
        '/auth/password-reset/verify',
        data: {
          'email': email,
          'otp': otp,
          'newPassword': newPassword,
        },
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return PasswordResetMessage.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Logout and clear tokens.
  Future<void> logout() async {
    try {
      await _api.post<void>('/auth/logout');
    } on DioException catch (_) {
      // Ignore on logout
    } finally {
      await _storage.clear();
    }
  }

  /// Check if user has a stored token.
  bool get isLoggedIn => _storage.hasValidToken;
}

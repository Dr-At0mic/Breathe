/// Response from POST /auth/register/request-otp
class RegisterOtpSent {
  const RegisterOtpSent({
    this.message,
    this.expiresInSeconds,
  });

  factory RegisterOtpSent.fromJson(Map<String, dynamic> json) {
    return RegisterOtpSent(
      message: json['message'] as String?,
      expiresInSeconds: (json['expiresInSeconds'] as num?)?.toInt(),
    );
  }

  final String? message;
  final int? expiresInSeconds;
}

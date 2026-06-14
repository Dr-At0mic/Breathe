/// Response from password reset OTP request or verify.
class PasswordResetMessage {
  PasswordResetMessage({required this.message, this.expiresInSeconds});

  factory PasswordResetMessage.fromJson(Map<String, dynamic> json) {
    return PasswordResetMessage(
      message: json['message'] as String? ?? '',
      expiresInSeconds: json['expiresInSeconds'] as int?,
    );
  }

  final String message;
  final int? expiresInSeconds;
}

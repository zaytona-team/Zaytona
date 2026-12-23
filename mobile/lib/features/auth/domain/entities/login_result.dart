class LoginResult {
  const LoginResult({
    required this.phone,
    this.otpMethod,
  });

  final String phone;
  final String? otpMethod;
}
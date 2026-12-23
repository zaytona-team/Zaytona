import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:zaytona_design_system/zaytona_design_system.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/realtime/socket_service.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../router.dart';
import '../../domain/entities/otp_channel.dart';
import '../../domain/validators/login_validator.dart';
import '../bloc/otp_cubit.dart';
import '../widgets/auth_page_template.dart';
import '../widgets/otp_channel_picker.dart';
import '../widgets/otp_header.dart';
import '../widgets/otp_resend_row.dart';
import '../../../../core/notifications/local_notification_service.dart';
import '../../../../core/notifications/notification_onboarding_service.dart';
import '../../../../core/notifications/push_notification_service.dart';

class OtpPage extends StatefulWidget {
  final OtpArgs args;

  const OtpPage({super.key, required this.args});

  @override
  State<OtpPage> createState() => _OtpPageState();
}

class _OtpPageState extends State<OtpPage> {
  static const int _resendCooldownSeconds = 53;
  static const int _otpLength = 4;

  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  int _secondsLeft = _resendCooldownSeconds;
  Timer? _timer;
  String _channel = 'whatsapp';
  String? _otpMethod;

  @override
  void initState() {
    super.initState();
    _otpMethod = widget.args.otpMethod;
    _startCountdown();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _secondsLeft = _resendCooldownSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsLeft <= 1) {
        timer.cancel();
        setState(() => _secondsLeft = 0);
        return;
      }
      setState(() => _secondsLeft -= 1);
    });
  }

  String get _code => _controller.text;

  void _onCodeChanged(String value) {
    setState(() {});

    if (value.length == _otpLength) {
      _verify(context);
    }
  }

  void _verify(BuildContext context) {
    final cubit = context.read<OtpCubit>();

    if (_code.length != _otpLength ||
        cubit.state is OtpVerifying ||
        cubit.state is OtpResending ||
        cubit.state is OtpVerified) {
      return;
    }

    cubit.verify(
      phone: widget.args.phone,
      token: _code,
      email: widget.args.email,
    );
  }

  void _onResendPressed(OtpState state) {
    if (_secondsLeft > 0 ||
        state is OtpResending ||
        state is OtpVerifying ||
        state is OtpVerified) {
      return;
    }
    final channel = OtpChannel.values.firstWhere(
      (c) => c.name == _channel,
      orElse: () => OtpChannel.whatsapp,
    );
    context.read<OtpCubit>().resend(widget.args.phone, channel: channel);
  }

  Future<void> _handleNotifications() async {
    try {
      final l10n = AppLocalizations.of(context)!;
      final localNotifications = sl<LocalNotificationService>();

      final settings = await FirebaseMessaging.instance
          .getNotificationSettings();

      if (!mounted) return;

      bool granted =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;

      if (!granted) {
        final shouldEnable = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(l10n.notificationPermissionTitle),
            content: Text(l10n.notificationPermissionBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(l10n.notificationNotNowAction),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(l10n.enableAction),
              ),
            ],
          ),
        );

        if (!mounted || shouldEnable != true) return;

        granted = await localNotifications.requestPermission();
      }

      if (!mounted || !granted) return;

      unawaited(sl<PushNotificationService>().registerCurrentDevice());

      await sl<NotificationOnboardingService>().showWelcomeOnce(
        title: l10n.welcomeNotificationTitle,
        body: l10n.welcomeNotificationBody,
      );
    } catch (e) {
      debugPrint('Notification onboarding failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hasEmail = widget.args.email != null && widget.args.email!.isNotEmpty;
    final maskedPhone = LoginValidator.maskPhone(widget.args.phone);

    final subtitle = switch (_otpMethod?.toLowerCase()) {
      'whatsapp' => l10n.otpSubtitleWhatsapp(maskedPhone),
      'sms' => l10n.otpSubtitleSms(maskedPhone),
      _ => l10n.otpSubtitle(maskedPhone),
    };

    return BlocConsumer<OtpCubit, OtpState>(
      listener: (context, state) async {
        if (state is OtpVerified) {
          unawaited(sl<SocketService>().connect());

          await _handleNotifications();

          if (!context.mounted) return;

          context.go(
            widget.args.purpose == OtpPurpose.registration
                ? '/onboarding/avatar'
                : '/home',
            extra: state.firstName,
          );
        } else if (state is OtpResent) {
          setState(() {
            _otpMethod = state.otpMethod;
          });
          _startCountdown();
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(l10n.otpResent)));
        } else if (state is OtpError) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(state.message)));
        }
      },
      builder: (context, state) {
        return AuthPageTemplate(
          title: l10n.otpTitle,
          subtitle: subtitle,
          titleTrailing: const OtpEditNumberLink(),
          buttonLabel: l10n.otpConfirmAction,
          isLoading: state is OtpVerifying,
          onButtonPressed:
              _code.length == _otpLength &&
                  state is! OtpVerifying &&
                  state is! OtpResending &&
                  state is! OtpVerified
              ? () => _verify(context)
              : null,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: AutofillGroup(
                  child: ZaytonaOtpInput(
                    controller: _controller,
                    focusNode: _focusNode,
                    length: _otpLength,
                    onChanged: _onCodeChanged,
                    error: state is OtpError,
                  ),
                ),
              ),
              SizedBox(height: ZaytonaSpacing.space7),
              OtpResendRow(
                secondsLeft: _secondsLeft,
                isResending: state is OtpResending,
                onResend: () => _onResendPressed(state),
              ),
              SizedBox(height: ZaytonaSpacing.space4),
              OtpChannelPicker(
                value: _channel,
                onChanged: (v) => setState(() => _channel = v),
                hasEmail: hasEmail,
              ),
            ],
          ),
        );
      },
    );
  }
}

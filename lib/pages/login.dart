import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../components/data.dart';
import '../theme/app_theme.dart';
import 'registration.dart';
import 'user_dashboard.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  late final AnimationController _entrance;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  bool _obscure = true;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fade = CurvedAnimation(parent: _entrance, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _entrance, curve: Curves.easeOutCubic));
    _entrance.forward();
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _entrance.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _loading = true);

    final result = await RegistrationApi.login(
      email: _emailCtrl.text.trim(),
      password: _passCtrl.text,
    );

    if (!mounted) return;
    setState(() => _loading = false);

    if (result.ok) {
  Navigator.of(context).pushReplacement(
    MaterialPageRoute(
      builder: (_) => UserDashboardPage(user: result.user),
    ),
  );
  return;
}

    await _handleLoginFailure(result);
  }

  Future<void> _handleLoginFailure(LoginResult result) async {
    if (result.isInvalidCreds) {
      await showStatusDialog(
        context,
        kind: DialogKind.error,
        title: 'Incorrect email or password',
        message:
            'That combination doesn\'t match any GraveGuard account. Check for typos, '
            'or tap "Forgot password?" if you need help.',
        primaryLabel: 'Try again',
      );
      return;
    }

    if (result.isPending) {
      await _showStatusPopup(
        title: 'Still under review',
        message:
            'Your registration is queued with our records team. We\'ll email you the '
            'decision as soon as it\'s ready — usually within 1–3 business days.',
        reference: result.referenceNo,
        icon: Icons.hourglass_top_rounded,
        buttonLabel: 'Go back',
        extraAction: result.referenceNo == null
            ? null
            : _ExtraAction(
                label: 'Check status now',
                onTap: () => _refreshStatus(result.referenceNo!),
              ),
      );
      return;
    }

    if (result.isRejected) {
      await _showStatusPopup(
        title: 'Registration was not approved',
        message: result.reviewNote?.isNotEmpty == true
            ? result.reviewNote!
            : 'Our team reviewed your submission and could not approve it. '
                'The most common reasons are unclear ID photos or a document that '
                'didn\'t match your name. You can register again with clearer documents.',
        reference: result.referenceNo,
        icon: Icons.report_gmailerrorred_rounded,
        buttonLabel: 'Close',
      );
      return;
    }

    if (result.isCancelled) {
      await _showStatusPopup(
        title: 'Registration was cancelled',
        message:
            'This registration was cancelled before it was approved. If this was '
            'unexpected, contact our records team with your reference number and '
            'we\'ll help you get set up.',
        reference: result.referenceNo,
        icon: Icons.cancel_rounded,
        buttonLabel: 'Close',
      );
      return;
    }

    await showStatusDialog(
      context,
      kind: DialogKind.error,
      title: 'Could not sign in',
      message: result.message ?? 'Please try again in a moment.',
      primaryLabel: 'Okay',
    );
  }

  Future<void> _refreshStatus(String referenceNo) async {
    final status = await RegistrationApi.checkStatus(referenceNo);
    if (!mounted) return;

    if (status == null) {
      await showStatusDialog(
        context,
        kind: DialogKind.error,
        title: 'Could not fetch status',
        message: 'Please try again, or sign in later once you receive the email.',
        primaryLabel: 'Okay',
      );
      return;
    }

    if (status.isApproved) {
      await showStatusDialog(
        context,
        kind: DialogKind.success,
        title: 'Approved!',
        message:
            'Your account is now active. Sign in with your email and password to continue.',
        reference: status.referenceNo,
        primaryLabel: 'Sign in now',
      );
      return;
    }

    if (status.isRejected) {
      await _showStatusPopup(
        title: 'Registration was not approved',
        message: status.reviewNote?.isNotEmpty == true
            ? status.reviewNote!
            : 'Our team could not approve the documents you submitted. '
                'You can register again with clearer proof.',
        reference: status.referenceNo,
        icon: Icons.report_gmailerrorred_rounded,
        buttonLabel: 'Close',
      );
      return;
    }

    await _showStatusPopup(
      title: 'Still pending',
      message:
          'No decision yet — your registration is still in the queue. We\'ll email '
          'you as soon as it\'s reviewed.',
      reference: status.referenceNo,
      icon: Icons.hourglass_top_rounded,
      buttonLabel: 'Close',
    );
  }

  Future<void> _showStatusPopup({
    required String title,
    required String message,
    required IconData icon,
    required String buttonLabel,
    String? reference,
    _ExtraAction? extraAction,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          insetPadding: const EdgeInsets.symmetric(horizontal: 24),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 26, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.navy.withOpacity(0.08),
                  ),
                  child: Icon(icon, color: AppColors.navy, size: 34),
                ),
                const SizedBox(height: 16),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.navy,
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 13.5,
                    height: 1.5,
                  ),
                ),
                if (reference != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.offWhite,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: AppColors.navy.withOpacity(0.10)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.tag_rounded,
                            color: AppColors.textMuted, size: 16),
                        const SizedBox(width: 6),
                        Text(
                          reference,
                          style: const TextStyle(
                            color: AppColors.navy,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.navy,
                      foregroundColor: AppColors.white,
                      elevation: 4,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      buttonLabel,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
                if (extraAction != null)
                  TextButton(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      extraAction.onTap();
                    },
                    child: Text(
                      extraAction.label,
                      style: const TextStyle(
                        color: AppColors.accentRed,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openRegistration() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const RegistrationPage()),
    );
  }

  InputDecoration _fieldDecoration({
    required String label,
    required IconData icon,
    Widget? suffix,
  }) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c, width: w),
        );
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(
        color: AppColors.textMuted,
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
      ),
      floatingLabelStyle: const TextStyle(
        color: AppColors.navy,
        fontWeight: FontWeight.w800,
      ),
      prefixIcon: Icon(icon, color: AppColors.navy, size: 20),
      suffixIcon: suffix,
      filled: true,
      fillColor: AppColors.offWhite,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      enabledBorder: border(AppColors.navy.withOpacity(0.10)),
      focusedBorder: border(AppColors.navy, 1.6),
      errorBorder: border(AppColors.accentRed),
      focusedErrorBorder: border(AppColors.accentRed, 1.6),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.navyDark,
      body: Stack(
        children: [
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.navyDark, AppColors.navy],
                ),
              ),
            ),
          ),
          const Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(painter: _GridPainter()),
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              keyboardDismissBehavior:
                  ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: FadeTransition(
                    opacity: _fade,
                    child: SlideTransition(
                      position: _slide,
                      child: Column(
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: IconButton(
                              onPressed: () =>
                                  Navigator.of(context).maybePop(),
                              icon: const Icon(
                                Icons.arrow_back_rounded,
                                color: AppColors.white,
                              ),
                            ),
                          ),
                          _buildHero(),
                          const SizedBox(height: 24),
                          _buildFormCard(),
                          const SizedBox(height: 20),
                          _buildRegisterCard(),
                          const SizedBox(height: 18),
                          Text(
                            'Secure sign-in  ·  Your records stay private',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.5),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHero() {
    return Column(
      children: [
        Container(
          width: 104,
          height: 104,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.white,
            border: Border.all(color: AppColors.accentRed, width: 3),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.35),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
              BoxShadow(
                color: AppColors.accentRed.withOpacity(0.25),
                blurRadius: 30,
                spreadRadius: 2,
              ),
            ],
          ),
          child: ClipOval(
            child: Image.asset(
              'assets/images/logo.png',
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Icon(
                Icons.location_city,
                color: AppColors.navy,
                size: 40,
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(width: 28, height: 2, color: AppColors.accentRed),
            const SizedBox(width: 10),
            Text(
              'MEMBER ACCESS',
              style: TextStyle(
                color: Colors.white.withOpacity(0.75),
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 3,
              ),
            ),
            const SizedBox(width: 10),
            Container(width: 28, height: 2, color: AppColors.accentRed),
          ],
        ),
        const SizedBox(height: 12),
        const Text(
          'Welcome back',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.white,
            fontSize: 34,
            fontWeight: FontWeight.w900,
            height: 1.05,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Sign in to GraveGuard and pick up right\nwhere you left off.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white.withOpacity(0.68),
            fontSize: 13.5,
            height: 1.45,
          ),
        ),
      ],
    );
  }

  Widget _buildFormCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.30),
            blurRadius: 30,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'SIGN IN',
              style: TextStyle(
                color: AppColors.navy,
                fontSize: 13,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.8,
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              decoration: _fieldDecoration(
                label: 'Email address',
                icon: Icons.alternate_email_rounded,
              ),
              validator: (v) {
                final s = (v ?? '').trim();
                if (s.isEmpty) return 'Please enter your email';
                if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(s)) {
                  return 'Enter a valid email address';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _passCtrl,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _submit(),
              decoration: _fieldDecoration(
                label: 'Password',
                icon: Icons.lock_outline_rounded,
                suffix: IconButton(
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    color: AppColors.textMuted,
                    size: 20,
                  ),
                ),
              ),
              validator: (v) {
                if ((v ?? '').isEmpty) return 'Please enter your password';
                if (v!.length < 6) return 'At least 6 characters';
                return null;
              },
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Password recovery is coming soon.'),
                    ),
                  );
                },
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.accentRed,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                child: const Text(
                  'Forgot password?',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: _loading ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  foregroundColor: AppColors.white,
                  disabledBackgroundColor: AppColors.navy.withOpacity(0.7),
                  disabledForegroundColor: AppColors.white,
                  elevation: 6,
                  shadowColor: AppColors.navy.withOpacity(0.4),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _loading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: AppColors.white,
                        ),
                      )
                    : const Row(
                        children: [
                          Text(
                            'LOG IN',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 2,
                            ),
                          ),
                          Spacer(),
                          Icon(Icons.arrow_forward_rounded, size: 20),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRegisterCard() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _openRegistration,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.accentRed,
              AppColors.accentRed.withOpacity(0.82),
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.accentRed.withOpacity(0.45),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.18),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                'NEW HERE?',
                style: TextStyle(
                  color: AppColors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.8,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              "Don't have an account yet?",
              style: TextStyle(
                color: AppColors.white,
                fontSize: 22,
                fontWeight: FontWeight.w900,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Create a free account to manage family records, '
              'reserve plots and get schedule updates.',
              style: TextStyle(
                color: Colors.white.withOpacity(0.9),
                fontSize: 12.5,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'CREATE FREE ACCOUNT',
                        maxLines: 1,
                        style: TextStyle(
                          color: AppColors.accentRed,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.8,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 10),
                  Icon(
                    Icons.person_add_alt_1_rounded,
                    color: AppColors.accentRed,
                    size: 20,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExtraAction {
  final String label;
  final VoidCallback onTap;
  const _ExtraAction({required this.label, required this.onTap});
}

class _GridPainter extends CustomPainter {
  const _GridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 16.0;
    final paint = Paint();
    final cols = ((size.width - 20) / gap).floor();

    for (int c = 0; c <= cols; c++) {
      for (int r = 0; r * gap < size.height; r++) {
        final x = 10 + c * gap;
        final y = 10 + r * gap;
        final side = (x / size.width).clamp(0.0, 1.0);
        final wave = (math.sin((x * 0.9 + y) / 80) + 1) / 2;
        final a = (0.03 + 0.20 * math.pow(wave, 3)) * (0.25 + 0.75 * side);
        paint.color = Colors.white.withOpacity(a.toDouble());
        canvas.drawCircle(Offset(x, y), 1.3, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter old) => false;
}
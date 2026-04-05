import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class SignUpTMUHeadScreen extends StatefulWidget {
  const SignUpTMUHeadScreen({super.key});

  @override
  _SignUpTMUHeadScreenState createState() => _SignUpTMUHeadScreenState();
}

class _SignUpTMUHeadScreenState extends State<SignUpTMUHeadScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _passwordController = TextEditingController();

  String _email = '';
  String _password = '';
  String _fullName = '';
  bool _loading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  String _errorMessage = '';

  // ── Verification polling ──────────────────────────────────────
  bool _waitingForVerification = false;
  Timer? _pollTimer;
  int _resendCooldown = 0; // seconds remaining before allow resend
  Timer? _cooldownTimer;

  @override
  void dispose() {
    _passwordController.dispose();
    _pollTimer?.cancel();
    _cooldownTimer?.cancel();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────
  //  REGISTER
  // ─────────────────────────────────────────────────────────────
  Future<void> _register() async {
    final isValid = _formKey.currentState?.validate();
    if (!isValid!) return;
    _formKey.currentState?.save();

    setState(() {
      _loading = true;
      _errorMessage = '';
    });

    try {
      // 1. Create Firebase Auth account
      final cred = await _auth.createUserWithEmailAndPassword(
        email: _email.trim(),
        password: _password,
      );

      // 2. Save user doc (unverified for now)
      await _firestore.collection('users').doc(cred.user!.uid).set({
        'uid': cred.user!.uid,
        'fullName': _fullName,
        'email': _email.trim(),
        'role': 'admin',
        'verified': false,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // 3. Send verification email
      await cred.user!.sendEmailVerification();

      // 4. Switch UI to verification waiting state
      setState(() {
        _waitingForVerification = true;
        _loading = false;
      });

      _startPolling();
      _startResendCooldown();
    } on FirebaseAuthException catch (e) {
      String msg;
      switch (e.code) {
        case 'email-already-in-use':
          msg = 'This email is already registered. Try signing in.';
          break;
        case 'invalid-email':
          msg = 'Please enter a valid email address.';
          break;
        case 'weak-password':
          msg = 'Password is too weak. Use at least 6 characters.';
          break;
        case 'network-request-failed':
          msg = 'No internet connection. Check your network.';
          break;
        default:
          msg = e.message ?? 'Registration failed. Please try again.';
      }
      setState(() {
        _errorMessage = msg;
        _loading = false;
      });
    } catch (_) {
      setState(() {
        _errorMessage = 'An unexpected error occurred.';
        _loading = false;
      });
    }
  }

  // ─────────────────────────────────────────────────────────────
  //  VERIFICATION POLLING  (checks every 4 seconds)
  // ─────────────────────────────────────────────────────────────
  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
      await _checkVerified();
    });
  }

  Future<void> _checkVerified() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;
      await user.reload(); // refresh token from Firebase
      if (user.emailVerified) {
        _pollTimer?.cancel();
        _cooldownTimer?.cancel();

        // Mark verified in Firestore
        await _firestore.collection('users').doc(user.uid).update({
          'verified': true,
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Email verified! Account created successfully.'),
              backgroundColor: Colors.green,
            ),
          );
          Navigator.of(context).pop(); // back to sign-in
        }
      }
    } catch (_) {}
  }

  // ─────────────────────────────────────────────────────────────
  //  RESEND VERIFICATION EMAIL
  // ─────────────────────────────────────────────────────────────
  Future<void> _resendVerification() async {
    if (_resendCooldown > 0) return;
    try {
      await _auth.currentUser?.sendEmailVerification();
      _startResendCooldown();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Verification email resent. Check your inbox.'),
            backgroundColor: Colors.green.shade600,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not resend: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _startResendCooldown({int seconds = 60}) {
    setState(() => _resendCooldown = seconds);
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() {
        _resendCooldown--;
        if (_resendCooldown <= 0) t.cancel();
      });
    });
  }

  // ─────────────────────────────────────────────────────────────
  //  CANCEL / GO BACK
  // ─────────────────────────────────────────────────────────────
  Future<void> _cancelRegistration() async {
    _pollTimer?.cancel();
    _cooldownTimer?.cancel();
    try {
      // Delete the unverified account so it doesn't linger
      await _auth.currentUser?.delete();
    } catch (_) {}
    if (mounted) Navigator.of(context).pop();
  }

  // ─────────────────────────────────────────────────────────────
  //  UI HELPERS
  // ─────────────────────────────────────────────────────────────
  InputDecoration _inputStyle(String label, IconData icon) => InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, color: Colors.blue.shade900),
    filled: true,
    fillColor: Colors.blue.shade50,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
    contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
  );

  // ─────────────────────────────────────────────────────────────
  //  BUILD
  // ─────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.blue.shade100,
      appBar: AppBar(
        title: Text(
          _waitingForVerification ? 'Verify Your Email' : 'Create TMU Account',
        ),
        backgroundColor: Colors.blue.shade900,
        foregroundColor: Colors.white,
        // Disable back-swipe while verifying so user doesn't accidentally leave
        automaticallyImplyLeading: !_waitingForVerification,
      ),
      body:
          _waitingForVerification
              ? _buildVerificationWaiting()
              : _buildRegistrationForm(),
    );
  }

  // ══════════════════════════════════════════════════════════════
  //  REGISTRATION FORM
  // ══════════════════════════════════════════════════════════════
  Widget _buildRegistrationForm() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Card(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          elevation: 10,
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Form(
              key: _formKey,
              child: Column(
                children: [
                  Text(
                    'Join TMU',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.blue.shade900,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Full Name
                  TextFormField(
                    decoration: _inputStyle('Full Name', Icons.person),
                    textCapitalization: TextCapitalization.words,
                    validator:
                        (val) =>
                            (val == null || val.trim().isEmpty)
                                ? 'Enter your full name'
                                : null,
                    onSaved: (val) => _fullName = val!.trim(),
                  ),
                  const SizedBox(height: 15),

                  // Email
                  TextFormField(
                    decoration: _inputStyle('Email', Icons.email),
                    keyboardType: TextInputType.emailAddress,
                    validator: (val) {
                      if (val == null || val.trim().isEmpty)
                        return 'Enter your email';
                      if (!RegExp(
                        r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$',
                      ).hasMatch(val.trim()))
                        return 'Enter a valid email address';
                      return null;
                    },
                    onSaved: (val) => _email = val!.trim(),
                  ),
                  const SizedBox(height: 15),

                  // Password
                  TextFormField(
                    controller: _passwordController,
                    decoration: _inputStyle('Password', Icons.lock).copyWith(
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                        onPressed:
                            () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                      ),
                    ),
                    obscureText: _obscurePassword,
                    validator:
                        (val) =>
                            (val == null || val.length < 6)
                                ? 'Minimum 6 characters'
                                : null,
                    onSaved: (val) => _password = val!,
                  ),
                  const SizedBox(height: 15),

                  // Confirm Password
                  TextFormField(
                    decoration: _inputStyle(
                      'Confirm Password',
                      Icons.lock_outline,
                    ).copyWith(
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureConfirmPassword
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                        onPressed:
                            () => setState(
                              () =>
                                  _obscureConfirmPassword =
                                      !_obscureConfirmPassword,
                            ),
                      ),
                    ),
                    obscureText: _obscureConfirmPassword,
                    validator: (val) {
                      if (val == null || val.isEmpty)
                        return 'Please confirm your password';
                      if (val != _passwordController.text)
                        return 'Passwords do not match';
                      return null;
                    },
                  ),
                  const SizedBox(height: 20),

                  // Info banner about verification
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.blue.shade200),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline,
                          color: Colors.blue.shade700,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'After registering, a verification link will be sent '
                            'to your email. Open it to activate your account.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Colors.blue.shade800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Register button
                  _loading
                      ? const CircularProgressIndicator()
                      : SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _register,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue.shade900,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'Register',
                            style: TextStyle(color: Colors.white, fontSize: 18),
                          ),
                        ),
                      ),

                  if (_errorMessage.isNotEmpty) ...[
                    const SizedBox(height: 15),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.red.shade200),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline,
                            color: Colors.red.shade600,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage,
                              style: TextStyle(
                                color: Colors.red.shade700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════
  //  VERIFICATION WAITING SCREEN
  // ══════════════════════════════════════════════════════════════
  Widget _buildVerificationWaiting() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Animated email icon
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.blue.shade200, width: 3),
              ),
              child: Icon(
                Icons.mark_email_unread_rounded,
                size: 50,
                color: Colors.blue.shade700,
              ),
            ),
            const SizedBox(height: 24),

            Text(
              'Check Your Email',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Colors.blue.shade900,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'We sent a verification link to:',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),

            // Email badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.blue.shade900,
                borderRadius: BorderRadius.circular(30),
              ),
              child: Text(
                _email.trim(),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Steps card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.blue.withOpacity(0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  _verifyStep(
                    '1',
                    Icons.inbox_outlined,
                    'Open your email inbox (check spam/junk too).',
                  ),
                  const Divider(height: 20),
                  _verifyStep(
                    '2',
                    Icons.touch_app_outlined,
                    'Tap the verification link in the email.',
                  ),
                  const Divider(height: 20),
                  _verifyStep(
                    '3',
                    Icons.check_circle_outline,
                    'Come back here — your account activates automatically.',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Auto-detecting indicator
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.green.shade200),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.green.shade600,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Waiting for verification…',
                    style: TextStyle(
                      color: Colors.green.shade700,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),

            // Resend button with cooldown
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _resendCooldown > 0 ? null : _resendVerification,
                icon: const Icon(Icons.send_rounded, size: 18),
                label: Text(
                  _resendCooldown > 0
                      ? 'Resend in ${_resendCooldown}s'
                      : 'Resend Verification Email',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue.shade900,
                  disabledBackgroundColor: Colors.grey.shade300,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Cancel / go back
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _cancelRegistration,
                icon: Icon(
                  Icons.arrow_back,
                  size: 18,
                  color: Colors.red.shade600,
                ),
                label: Text(
                  'Cancel Registration',
                  style: TextStyle(
                    color: Colors.red.shade600,
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: Colors.red.shade300),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 16),
            Text(
              'Cancelling will delete this account so you can start fresh.',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade400),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _verifyStep(String num, IconData icon, String text) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.blue.shade900,
          shape: BoxShape.circle,
        ),
        child: Text(
          num,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      const SizedBox(width: 10),
      Icon(icon, size: 20, color: Colors.blue.shade400),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          text,
          style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
        ),
      ),
    ],
  );
}

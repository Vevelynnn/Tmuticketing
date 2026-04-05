import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'tmu_tf.dart';

class SignInTFScreen extends StatefulWidget {
  const SignInTFScreen({super.key});

  @override
  _SignInTFScreenState createState() => _SignInTFScreenState();
}

class _SignInTFScreenState extends State<SignInTFScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  final _formKey = GlobalKey<FormState>();

  String _email = '';
  String _password = '';
  bool _loading = false;
  String _errorMessage = '';
  bool _obscurePassword = true;

  /// 🔥 FORGOT PASSWORD
  Future<void> _forgotPassword() async {
    if (_email.isEmpty) {
      setState(() => _errorMessage = "Enter your email first");
      return;
    }

    try {
      await _auth.sendPasswordResetEmail(email: _email.trim());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Reset link sent to your email")),
      );
    } catch (e) {
      setState(() => _errorMessage = "Failed to send reset email");
    }
  }

  /// 🔥 LOGIN
  Future<void> _submit() async {
    final isValid = _formKey.currentState?.validate();
    if (!isValid!) return;

    _formKey.currentState?.save();

    setState(() {
      _loading = true;
      _errorMessage = '';
    });

    try {
      final userCred = await _auth.signInWithEmailAndPassword(
        email: _email.trim(),
        password: _password,
      );

      final uid = userCred.user!.uid;

      final doc = await _firestore.collection('users').doc(uid).get();

      /// ❌ NO RECORD
      if (!doc.exists) {
        await _auth.signOut();
        setState(() => _errorMessage = "User record not found");
        return;
      }

      final data = doc.data()!;

      /// 🔍 DEBUG
      print("USER ROLE: ${data['role']}");

      final isActive = data['isActive'] ?? true;
      final role = (data['role'] ?? '').toString().trim().toLowerCase();

      /// ❌ BLOCK IF DEACTIVATED
      if (isActive == false) {
        await _auth.signOut();
        setState(() => _errorMessage = "Your account has been deactivated");
        return;
      }

      /// ❌ ROLE CHECK (FIXED)
      if (role != 'traffic enforcer') {
        await _auth.signOut();
        setState(() => _errorMessage = "Access denied");
        return;
      }

      /// ✅ SUCCESS
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const TMUTFDashboard()),
        );
      }
    } on FirebaseAuthException catch (e) {
      String msg;

      switch (e.code) {
        case 'user-not-found':
          msg = 'No account found';
          break;
        case 'wrong-password':
          msg = 'Incorrect password';
          break;
        case 'invalid-email':
          msg = 'Invalid email';
          break;
        case 'user-disabled':
          msg = 'Account disabled';
          break;
        default:
          msg = e.message ?? 'Login failed';
      }

      setState(() => _errorMessage = msg);
    } catch (e) {
      setState(() => _errorMessage = 'Unexpected error occurred');
    } finally {
      setState(() => _loading = false);
    }
  }

  /// 🎨 INPUT STYLE (ENCODER STYLE)
  InputDecoration _inputDecoration(
    String label,
    IconData icon, {
    Widget? suffix,
  }) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: Colors.grey.shade700),
      suffixIcon: suffix,
      filled: true,
      fillColor: Colors.grey.shade100,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Traffic Enforcer Sign In'),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black),
        titleTextStyle: const TextStyle(
          color: Colors.black,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Card(
            elevation: 8,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: Colors.grey.shade300),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    const Icon(Icons.traffic, size: 70, color: Colors.black87),
                    const SizedBox(height: 10),

                    const Text(
                      'Welcome Back!',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 25),

                    /// EMAIL
                    TextFormField(
                      decoration: _inputDecoration('Email', Icons.email),
                      validator: (v) => v!.isEmpty ? 'Enter email' : null,
                      onChanged: (v) => _email = v,
                      onSaved: (v) => _email = v!,
                    ),

                    const SizedBox(height: 15),

                    /// PASSWORD
                    TextFormField(
                      obscureText: _obscurePassword,
                      decoration: _inputDecoration(
                        'Password',
                        Icons.lock,
                        suffix: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_off
                                : Icons.visibility,
                            color: Colors.grey.shade700,
                          ),
                          onPressed: () {
                            setState(() {
                              _obscurePassword = !_obscurePassword;
                            });
                          },
                        ),
                      ),
                      validator: (v) => v!.isEmpty ? 'Enter password' : null,
                      onSaved: (v) => _password = v!,
                    ),

                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _forgotPassword,
                        child: const Text("Forgot Password?"),
                      ),
                    ),

                    const SizedBox(height: 20),

                    _loading
                        ? const CircularProgressIndicator()
                        : SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: _submit,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green.shade700,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'Sign In',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ),

                    if (_errorMessage.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          _errorMessage,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

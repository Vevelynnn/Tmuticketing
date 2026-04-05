import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'encoder.dart';
import 'tmu_head.dart';
import 'tmu_tf.dart';
import 'sign_in_screen.dart';

class RoleRedirector extends StatelessWidget {
  const RoleRedirector({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    // 🔒 EXTRA SAFETY
    if (user == null) {
      return const SignInScreen();
    }

    final uid = user.uid;

    return StreamBuilder<DocumentSnapshot>(
      stream:
          FirebaseFirestore.instance
              .collection('users')
              .doc(uid)
              .snapshots(), // 🔥 REAL-TIME LISTENER
      builder: (context, snapshot) {
        // ⏳ LOADING
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        // ❌ NO DATA
        if (!snapshot.hasData || !snapshot.data!.exists) {
          FirebaseAuth.instance.signOut();
          return const SignInScreen();
        }

        final data = snapshot.data!.data() as Map<String, dynamic>;

        // 🔥 DEBUG (OPTIONAL)
        // print("ROLE: ${data['role']}");
        // print("isActive: ${data['isActive']}");

        /// 🔥 CHECK ACTIVE STATUS
        final isActive = data['isActive'] ?? true;

        if (isActive == false) {
          FirebaseAuth.instance.signOut();

          return const SignInScreen(
            key: ValueKey("deactivated"), // 🔥 SHOW MESSAGE
          );
        }

        /// 🔥 SAFE ROLE HANDLING (FIXED)
        final role = data['role']?.toString().toLowerCase();

        /// 🔥 ROLE NAVIGATION
        if (role == 'encoder') {
          return const EncoderDashboard();
        } else if (role == 'admin') {
          return const TmuHeadDashboard();
        } else if (role == 'traffic_enforcer') {
          return const TMUTFDashboard();
        } else {
          // ❌ UNKNOWN ROLE
          FirebaseAuth.instance.signOut();
          return const SignInScreen();
        }
      },
    );
  }
}

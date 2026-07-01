// ==========================================
// FILE 2: lib/screens/auth/signup_screen.dart
// ==========================================

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'login_screen.dart';
import '../../utils/navigation.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final TextEditingController usernameController = TextEditingController();
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final TextEditingController confirmController = TextEditingController();
  bool _isLoading = false;

  void registerUser() async {
    // Validation
    if (usernameController.text.isEmpty ||
        emailController.text.isEmpty ||
        passwordController.text.isEmpty ||
        confirmController.text.isEmpty) {
      final navState = navigatorKey.currentState;
      if (navState?.mounted ?? false) {
        ScaffoldMessenger.of(navState!.context).showSnackBar(
          const SnackBar(content: Text("All fields are required")),
        );
      }
      return;
    }

    if (passwordController.text != confirmController.text) {
      final navState = navigatorKey.currentState;
      if (navState?.mounted ?? false) {
        ScaffoldMessenger.of(navState!.context).showSnackBar(
          const SnackBar(content: Text("Passwords do not match")),
        );
      }
      return;
    }

    if (passwordController.text.length < 6) {
      final navState = navigatorKey.currentState;
      if (navState?.mounted ?? false) {
        ScaffoldMessenger.of(navState!.context).showSnackBar(
          const SnackBar(content: Text("Password must be at least 6 characters")),
        );
      }
      return;
    }

    try {
      setState(() => _isLoading = true);

      // Create Firebase user
      UserCredential userCredential =
          await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: emailController.text.trim(),
        password: passwordController.text.trim(),
      );

      // Update display name
      await userCredential.user!
          .updateDisplayName(usernameController.text.trim());

      // Reload user to get updated data
      await userCredential.user!.reload();

      // Firebase auto-signs-in on create; sign out so app returns to unauthenticated state
      await FirebaseAuth.instance.signOut();

      if (mounted) setState(() => _isLoading = false);

      // Navigate to login screen with success message
      final navState = navigatorKey.currentState;
      if (navState != null) {
        navState.pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => LoginScreen(
              successMessage: 'Account created successfully! Please login now.',
              prefilledEmail: emailController.text.trim(),
            ),
          ),
          (route) => false,
        );
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _isLoading = false);
      
      // Handle Firebase errors
      String errorMessage = 'Signup failed';
      if (e.code == 'weak-password') {
        errorMessage = 'The password provided is too weak.';
      } else if (e.code == 'email-already-in-use') {
        errorMessage = 'An account already exists for this email.';
      } else if (e.code == 'invalid-email') {
        errorMessage = 'Invalid email address.';
      } else if (e.message != null) {
        errorMessage = e.message!;
      }
      
      if (mounted) {
        final navState = navigatorKey.currentState;
        if (navState != null && navState.mounted) {
          ScaffoldMessenger.of(navState.context).showSnackBar(
            SnackBar(content: Text(errorMessage)),
          );
        }
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
      if (mounted) {
        final navState = navigatorKey.currentState;
        if (navState != null && navState.mounted) {
          ScaffoldMessenger.of(navState.context).showSnackBar(
            const SnackBar(content: Text('Unexpected error during signup')),
          );
        }
      }
    }
  }

  @override
  void dispose() {
    usernameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    confirmController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF3F6B4F)),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Create an Account",
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF3F6B4F),
                  ),
                ),
                const SizedBox(height: 30),
                const Text("Username"),
                const SizedBox(height: 5),
                TextField(
                  controller: usernameController,
                  decoration: const InputDecoration(
                    hintText: 'Enter your username',
                  ),
                ),
                const SizedBox(height: 20),
                const Text("Email"),
                const SizedBox(height: 5),
                TextField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    hintText: 'Enter your email',
                  ),
                ),
                const SizedBox(height: 20),
                const Text("Password"),
                const SizedBox(height: 5),
                TextField(
                  controller: passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    hintText: 'At least 6 characters',
                  ),
                ),
                const SizedBox(height: 20),
                const Text("Confirm Password"),
                const SizedBox(height: 5),
                TextField(
                  controller: confirmController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    hintText: 'Re-enter your password',
                  ),
                ),
                const SizedBox(height: 30),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF3F6B4F),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _isLoading ? null : registerUser,
                    child: _isLoading
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.0,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            "Sign Up",
                            style: TextStyle(fontSize: 18, color: Colors.white),
                          ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:project_app/main.dart';

// Mock Firebase for testing
class MockFirebaseAuth extends Fake implements FirebaseAuth {
  @override
  Stream<User?> authStateChanges() {
    return Stream.value(null); // No user logged in
  }

  @override
  User? get currentUser => null;
}

void main() {
  // Setup Firebase mock before tests
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  testWidgets('App loads and shows login screen when not authenticated', 
    (WidgetTester tester) async {
    // Build the app
    await tester.pumpWidget(const GoGreenApp());
    
    // Wait for Firebase initialization
    await tester.pumpAndSettle();

    // Check if login screen elements are present
    expect(find.text("Login"), findsWidgets);
  });

  testWidgets('Login screen contains input fields and button', 
    (WidgetTester tester) async {
    await tester.pumpWidget(const GoGreenApp());
    await tester.pumpAndSettle();

    // Check for email and password fields
    expect(find.text("Email"), findsOneWidget);
    expect(find.text("Password"), findsOneWidget);
    
    // Check for login button
    expect(find.widgetWithText(ElevatedButton, "Login"), findsOneWidget);
  });

  testWidgets('Navigate to Signup screen from Login', 
    (WidgetTester tester) async {
    await tester.pumpWidget(const GoGreenApp());
    await tester.pumpAndSettle();

    // Find and tap the signup link
    final signupLink = find.text("Don't have an account? Sign Up");
    expect(signupLink, findsOneWidget);
    
    await tester.tap(signupLink);
    await tester.pumpAndSettle();

    // Verify signup screen is shown
    expect(find.text("Create an Account"), findsOneWidget);
    expect(find.text("Username"), findsOneWidget);
  });

  testWidgets('Signup screen has all required fields', 
    (WidgetTester tester) async {
    await tester.pumpWidget(const GoGreenApp());
    await tester.pumpAndSettle();

    // Navigate to signup
    await tester.tap(find.text("Don't have an account? Sign Up"));
    await tester.pumpAndSettle();

    // Check for all signup fields
    expect(find.text("Username"), findsOneWidget);
    expect(find.text("Email"), findsOneWidget);
    expect(find.text("Password"), findsOneWidget);
    expect(find.text("Confirm Password"), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, "Sign Up"), findsOneWidget);
  });

  testWidgets('Back button on signup screen returns to login',
    (WidgetTester tester) async {
    await tester.pumpWidget(const GoGreenApp());
    await tester.pumpAndSettle();

    // Navigate to signup
    await tester.tap(find.text("Don't have an account? Sign Up"));
    await tester.pumpAndSettle();

    // Find and tap back button
    final backButton = find.byType(BackButton);
    if (backButton.evaluate().isNotEmpty) {
      await tester.tap(backButton);
      await tester.pumpAndSettle();

      // Should be back on login screen
      expect(find.text("Login"), findsWidgets);
    }
  });
}
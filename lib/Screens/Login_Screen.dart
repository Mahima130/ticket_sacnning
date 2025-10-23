import 'package:flutter/material.dart';
import 'EventSelectionPopup.dart';
import '../Service/auth_service.dart'; // Import the API service

class LoginScreen extends StatefulWidget {
  @override
  _LoginScreenState createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _authService = AuthService(); // Create instance of API service
  bool _isLoading = false;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // UPDATED: Now calls real API instead of fake data
  void _handleLogin() async {
    String username = _usernameController.text.trim();
    String password = _passwordController.text.trim();

    if (username.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please enter username and password'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    Map<String, dynamic> result = await _authService.login(username, password);

    setState(() => _isLoading = false);

    if (result['success']) {
      // FIXED: Now accessing token and userId directly
      String token = result['token'] ?? '';
      String userId = result['userId'] ?? '';

      if (token.isNotEmpty && userId.isNotEmpty) {
        _showEventSelectionPopup(token, userId, username);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Login successful but missing credentials'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result['message'] ?? 'Login failed'),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 3),
        ),
      );
    }
  }

  void _showEventSelectionPopup(String token, String userId, String username) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return EventSelectionPopup(
          token: token,
          userId: userId,
          username: username,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        // Background Image
        decoration: BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/login-background.jpg'),
            fit: BoxFit.cover,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Logo Image
                  Container(
                    width: 330,
                    height: 120,
                    child: Image.asset(
                      'assets/images/events-logo-new.png',
                      fit: BoxFit.contain,
                    ),
                  ),
                  SizedBox(height: 40),

                  // Username Field
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.2),
                          blurRadius: 8,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: TextField(
                      controller: _usernameController,
                      style: TextStyle(
                        color: Color(0xFF69191E),
                        fontSize: 16,
                      ), // Text color #69191e
                      decoration: InputDecoration(
                        labelText: 'Username',
                        labelStyle: TextStyle(
                          color: Color(0xFF69191E), // Label color #69191e
                          fontSize: 16,
                        ),
                        hintText: 'Enter your username',
                        hintStyle: TextStyle(
                          color: Color(0xFF69191E).withOpacity(0.6),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: Color(0xFF69191E), // Border color #69191e
                            width: 2,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: Color(0xFF69191E), // Border color #69191e
                            width: 2,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: Color(0xFF69191E), // Border color #69191e
                            width: 3,
                          ),
                        ),
                        prefixIcon: Icon(
                          Icons.person,
                          color: Color(0xFF69191E), // Icon color #69191e
                          size: 24,
                        ),
                        filled: true,
                        fillColor: Colors.white, // White background
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 18,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 20),

                  // Password Field
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.2),
                          blurRadius: 8,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: TextField(
                      controller: _passwordController,
                      obscureText: true,
                      style: TextStyle(
                        color: Color(0xFF69191E),
                        fontSize: 16,
                      ), // Text color #69191e
                      decoration: InputDecoration(
                        labelText: 'Password',
                        labelStyle: TextStyle(
                          color: Color(0xFF69191E), // Label color #69191e
                          fontSize: 16,
                        ),
                        hintText: 'Enter your password',
                        hintStyle: TextStyle(
                          color: Color(0xFF69191E).withOpacity(0.6),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: Color(0xFF69191E), // Border color #69191e
                            width: 2,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: Color(0xFF69191E), // Border color #69191e
                            width: 2,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: Color(0xFF69191E), // Border color #69191e
                            width: 3,
                          ),
                        ),
                        prefixIcon: Icon(
                          Icons.lock,
                          color: Color(0xFF69191E), // Icon color #69191e
                          size: 24,
                        ),
                        filled: true,
                        fillColor: Colors.white, // White background
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 18,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 30),

                  // Sign In Button (colors reversed)
                  Container(
                    width: double.infinity,
                    height: 55,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Color(
                            0xFF69191E,
                          ).withOpacity(0.4), // Shadow color #69191e
                          blurRadius: 12,
                          offset: Offset(0, 6),
                        ),
                      ],
                    ),
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _handleLogin,
                      child: _isLoading
                          ? SizedBox(
                              height: 24,
                              width: 24,
                              child: CircularProgressIndicator(
                                color: Color(
                                  0xFFF1B845,
                                ), // Loading color #f1b845
                                strokeWidth: 3,
                              ),
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.login,
                                  color: Color(
                                    0xFFF1B845,
                                  ), // Icon color #f1b845
                                  size: 24,
                                ),
                                SizedBox(width: 10),
                                Text(
                                  'SIGN IN', // Changed from LOGIN to SIGN IN
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Color(
                                      0xFFF1B845,
                                    ), // Text color #f1b845
                                    letterSpacing: 1.5,
                                  ),
                                ),
                              ],
                            ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Color(
                          0xFF69191E,
                        ), // Button background #69191e
                        disabledBackgroundColor: Color(
                          0xFF69191E,
                        ).withOpacity(0.6),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ),
                  SizedBox(height: 20),

                  // Footer text
                  Text(
                    'Ticket Scanning System',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.7),
                      fontSize: 14,
                      fontWeight: FontWeight.w300,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

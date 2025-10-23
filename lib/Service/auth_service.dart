import 'dart:convert';
import 'package:http/http.dart' as http;

class AuthService {
  static const String baseUrl = 'https://api.events.verfigo.com/api';
  static const String loginEndpoint = '$baseUrl/Auth/login';

  Future<Map<String, dynamic>> login(String username, String password) async {
    try {
      final Map<String, dynamic> requestBody = {
        'username': username,
        'password': password,
      };

      print('🚀 Sending login request to: $loginEndpoint');
      print('📦 Request body: $requestBody');

      final response = await http.post(
        Uri.parse(loginEndpoint),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(requestBody),
      );

      print('📡 Response status code: ${response.statusCode}');
      print('📨 Response body: ${response.body}');

      if (response.statusCode == 200) {
        final Map<String, dynamic> jsonResponse = jsonDecode(response.body);

        // Check if API returned success
        if (jsonResponse['statusCode'] == '900') {
          final userData = jsonResponse['data'];
          return {
            'success': true,
            'token': userData['token'],
            'userId': userData['userId'].toString(),
            'userData': userData,
            'message': 'Login successful',
          };
        } else {
          return {
            'success': false,
            'message': jsonResponse['statusMessage'] ?? 'Login failed',
          };
        }
      } else {
        try {
          final Map<String, dynamic> errorResponse = jsonDecode(response.body);
          return {
            'success': false,
            'message': errorResponse['message'] ?? 'Login failed',
          };
        } catch (e) {
          return {
            'success': false,
            'message': 'Server error: ${response.statusCode}',
          };
        }
      }
    } catch (e) {
      print('❌ Error during login: $e');
      return {'success': false, 'message': 'Connection error: ${e.toString()}'};
    }
  }
}

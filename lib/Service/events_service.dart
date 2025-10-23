import 'dart:convert';
import 'package:http/http.dart' as http;
import '../Model/Event.dart';

class EventsService {
  static const String baseUrl = 'https://api.events.verfigo.com/api';
  static const String eventsEndpoint = '$baseUrl/Events/CurrentEvents';

  Future<Map<String, dynamic>> getCurrentEvents(String token) async {
    try {
      print('═══════════════════════════════════════');
      print('📅 FETCHING EVENTS');
      print('═══════════════════════════════════════');
      print('📍 API Endpoint: $eventsEndpoint');
      print('🔑 Token: ${token.substring(0, 20)}...');
      print('═══════════════════════════════════════');

      final response = await http.get(
        Uri.parse(eventsEndpoint),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      print('═══════════════════════════════════════');
      print('📡 RESPONSE RECEIVED');
      print('═══════════════════════════════════════');
      print('📊 Status Code: ${response.statusCode}');
      print('📨 Response Body: ${response.body}');
      print('═══════════════════════════════════════');

      if (response.statusCode == 200) {
        final dynamic jsonResponse = jsonDecode(response.body);

        List<Event> events = [];

        if (jsonResponse is List) {
          events = jsonResponse.map((json) => Event.fromJson(json)).toList();
        } else if (jsonResponse is Map<String, dynamic>) {
          final List<dynamic> eventsList =
              jsonResponse['data'] ??
              jsonResponse['events'] ??
              jsonResponse['items'] ??
              [];
          events = eventsList.map((json) => Event.fromJson(json)).toList();
        }

        print('✅ SUCCESS: Parsed ${events.length} events');

        for (var event in events) {
          print('   📌 Event: ${event.name} (ID: ${event.id})');
          print('      Date: ${event.date ?? "No date"}');
          print('      Location: ${event.location ?? "No location"}');
        }

        return {
          'success': true,
          'data': events,
          'message': 'Events fetched successfully',
        };
      } else if (response.statusCode == 401) {
        print('🔒 UNAUTHORIZED (401)');
        return {
          'success': false,
          'message': 'Session expired. Please login again.',
        };
      } else if (response.statusCode == 404) {
        print('❌ NOT FOUND (404)');
        return {'success': false, 'message': 'Events not found'};
      } else {
        print('❌ ERROR: Status ${response.statusCode}');
        try {
          final Map<String, dynamic> errorResponse = jsonDecode(response.body);
          return {
            'success': false,
            'message': errorResponse['message'] ?? 'Failed to fetch events',
          };
        } catch (e) {
          return {
            'success': false,
            'message': 'Server error: ${response.statusCode}',
          };
        }
      }
    } catch (e) {
      print('═══════════════════════════════════════');
      print('❌ EXCEPTION CAUGHT');
      print('═══════════════════════════════════════');
      print('Error: $e');
      print('Error Type: ${e.runtimeType}');
      print('═══════════════════════════════════════');

      return {'success': false, 'message': 'Connection error: ${e.toString()}'};
    }
  }
}

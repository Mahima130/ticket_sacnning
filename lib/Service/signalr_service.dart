import 'package:signalr_netcore/signalr_client.dart';
import 'dart:async';
import 'dart:convert';

class SignalRService {
  static const String hubUrl = 'https://api.events.verfigo.com/attendanceHub';

  HubConnection? _hubConnection;
  bool _isConnected = false;

  final StreamController<Map<String, dynamic>> _attendanceUpdateController =
      StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get attendanceUpdateStream =>
      _attendanceUpdateController.stream;

  bool get isConnected => _isConnected;

  /// ✅ Connect to SignalR Hub
  Future<bool> connect(String token, String eventId) async {
    try {
      print(' Connecting to SignalR hub...');

      _hubConnection = HubConnectionBuilder()
          .withUrl(
            hubUrl,
            options: HttpConnectionOptions(
              accessTokenFactory: () => Future.value(token),
              transport: HttpTransportType.WebSockets,
              skipNegotiation: true,
            ),
          )
          .withAutomaticReconnect(retryDelays: [0, 2000, 5000, 10000, 30000])
          .build();

      _setupListeners();

      await _hubConnection!.start();
      _isConnected = true;
      print(' SignalR connected successfully!');
      return true;
    } catch (e) {
      print(' SignalR connection error: $e');
      _isConnected = false;
      return false;
    }
  }

  /// 🧠 Setup backend event listeners
  void _setupListeners() {
    if (_hubConnection == null) return;

    _hubConnection!.on('AttendanceUpdated', (args) {
      print('📨 AttendanceUpdated: $args');
      _handleIncomingData(args);
    });

    _hubConnection!.on('ReceiveAttendanceUpdate', (args) {
      print('📨 ReceiveAttendanceUpdate: $args');
      _handleIncomingData(args);
    });

    // onreconnecting expects a named Exception? parameter too
    _hubConnection!.onreconnecting(({Exception? error}) {
      print('⚠ Reconnecting... ${error?.toString()}');
      _isConnected = false;
    });

    // onreconnected expects a named String? parameter
    _hubConnection!.onreconnected(({String? connectionId}) {
      print(' Reconnected. connectionId: $connectionId');
      _isConnected = true;
    });

    // onclose requires the named Exception? param
    _hubConnection!.onclose(({Exception? error}) {
      print(' Connection closed: ${error?.toString()}');
      _isConnected = false;
    });
  }

  /// 🧾 Parse & push incoming data
  void _handleIncomingData(List<Object?>? args) {
    if (args == null || args.isEmpty) return;

    try {
      final data = args[0];

      // ✅ DEBUG: Print what SignalR actually sends
      print('🔍 ===== SignalR RAW DATA =====');
      print('🔍 Data Type: ${data.runtimeType}');
      print('🔍 Data Content: $data');

      Map<String, dynamic> parsed = _processData(data);

      // ✅ DEBUG: Check for customer fields
      print(
        '🔍 Has customerName? ${parsed.containsKey('customerName') || parsed.containsKey('CustomerName')}',
      );
      print(
        '🔍 Has voucherNo? ${parsed.containsKey('voucherNo') || parsed.containsKey('VoucherNo')}',
      );
      print('🔍 Has booking object? ${parsed.containsKey('booking')}');
      print('🔍 ===========================');

      _attendanceUpdateController.add(parsed);
    } catch (e) {
      print('❌ Error processing data: $e');
    }
  }

  Map<String, dynamic> _processData(dynamic data) {
    if (data is Map<String, dynamic>) return data;

    if (data is String) {
      try {
        return Map<String, dynamic>.from(jsonDecode(data));
      } catch (e) {
        return {'raw': data, 'timestamp': DateTime.now().toIso8601String()};
      }
    }

    return {'raw': data, 'timestamp': DateTime.now().toIso8601String()};
  }

  /// 🔌 Disconnect safely
  Future<void> disconnect() async {
    if (_hubConnection == null) return;
    try {
      await _hubConnection!.stop();
      _isConnected = false;
      print('SignalR disconnected');
    } catch (e) {
      print('Error disconnecting: $e');
    }
  }

  /// 🧹 Dispose everything
  void dispose() {
    disconnect();
    _attendanceUpdateController.close();
  }
}

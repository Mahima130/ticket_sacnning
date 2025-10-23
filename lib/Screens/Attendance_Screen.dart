import 'package:flutter/material.dart';
import 'QRScannerScreen.dart';
import 'EventSelectionPopup.dart';
import 'package:ticket_scanning/Service/attendance_service.dart';
import 'package:ticket_scanning/Service/signalr_service.dart';
import 'package:ticket_scanning/Service/events_service.dart';
import 'package:ticket_scanning/Screens/Login_Screen.dart';
import 'dart:async';

class AttendanceScreen extends StatefulWidget {
  final String eventId;
  final String eventName;
  final String token;
  final String userId;
  final SignalRService signalRService;

  AttendanceScreen({
    required this.eventId,
    required this.eventName,
    required this.token,
    required this.userId,
    required this.signalRService,
  });

  @override
  _AttendanceScreenState createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  bool isLoading = true;
  List<Map<String, dynamic>> attendanceList = [];
  int totalScanned = 0;
  int totalGuestsArrived = 0;

  late final SignalRService _signalRService;
  StreamSubscription? _signalRSubscription;
  bool _isSignalRConnected = false;

  String? _eventImageUrl;
  Map<String, dynamic>? _eventInfo;
  final EventsService _eventsService = EventsService();

  @override
  void initState() {
    super.initState();
    _signalRService = widget.signalRService;
    _initializeScreen();
  }

  @override
  void dispose() {
    _signalRSubscription?.cancel();
    super.dispose();
  }

  Future<void> _initializeScreen() async {
    await _fetchEventImage();
    await _connectSignalR();
    await _fetchAttendanceData();
  }

  Future<void> _fetchEventImage() async {
    try {
      print('🖼️ Fetching event image for Event ID: ${widget.eventId}');

      final response = await _eventsService.getCurrentEvents(widget.token);

      if (response['success'] && response['data'] != null) {
        final events = response['data'] as List;

        try {
          final currentEvent = events.firstWhere(
            (event) => event.id.toString() == widget.eventId,
          );

          if (mounted) {
            setState(() {
              _eventImageUrl = currentEvent.imageUrl;
            });
            print('✅ Event image URL loaded: $_eventImageUrl');
          }
        } catch (e) {
          print('⚠️ Event not found in list with ID: ${widget.eventId}');
        }
      } else {
        print('❌ Failed to fetch events: ${response['message']}');
      }
    } catch (e) {
      print('❌ Error fetching event image: $e');
    }
  }

  Future<void> _connectSignalR() async {
    try {
      print('🔌 Connecting to SignalR...');

      if (_signalRService.isConnected) {
        print('✅ SignalR already connected');
        setState(() => _isSignalRConnected = true);
      } else {
        final connected = await _signalRService.connect(
          widget.token,
          widget.eventId,
        );

        if (connected && mounted) {
          setState(() => _isSignalRConnected = true);
        }
      }

      if (_isSignalRConnected && mounted) {
        _signalRSubscription = _signalRService.attendanceUpdateStream.listen(
          (update) {
            print('📨 SignalR Update received: $update');
            _handleSignalRUpdate(update);
          },
          onError: (error) {
            print('❌ SignalR Stream Error: $error');
          },
        );
      }
    } catch (e) {
      print('❌ SignalR connection error: $e');
      if (mounted) {
        setState(() => _isSignalRConnected = false);
      }
    }
  }

  void _handleSignalRUpdate(Map<String, dynamic> update) {
    final updateEventId =
        update['EventId']?.toString() ?? update['eventId']?.toString();
    if (updateEventId != null && updateEventId != widget.eventId) {
      return;
    }

    final statusCode = update['StatusCode'] ?? update['statusCode'] ?? '';

    if (statusCode == '903' ||
        update['type'] == 'already_scanned' ||
        update['already_scanned'] == true) {
      _showSnackBar('Duplicate scan detected on another device', Colors.orange);
      return;
    }

    final hasCustomerDetails =
        (update.containsKey('customerName') &&
            update['customerName'] != null) ||
        (update.containsKey('CustomerName') &&
            update['CustomerName'] != null) ||
        (update.containsKey('booking') &&
            update['booking'] != null &&
            (update['booking']['customerName'] != null ||
                update['booking']['CustomerName'] != null));

    if (hasCustomerDetails) {
      _processAndAddAttendee(update);
    } else {
      final qrKey = update['QRKey'] ?? update['qrKey'];
      if (qrKey != null) {
        _fetchAndAddAttendeeByQR(qrKey, update);
      } else {
        _fetchAttendanceData();
      }
    }
  }

  Future<void> _fetchAndAddAttendeeByQR(
    String qrKey,
    Map<String, dynamic> originalUpdate,
  ) async {
    try {
      final bookingData = await AttendanceService.getBookingForPayment(
        token: widget.token,
        qrKey: qrKey,
      );

      if (bookingData['success'] && bookingData['data'] != null) {
        if (!mounted) return;

        final enrichedUpdate = {
          ...originalUpdate,
          'customerName': bookingData['data']['customerName'],
          'voucherNo': bookingData['data']['voucherNo'],
          'customerContactNo': bookingData['data']['customerContactNo'],
          'booking': {
            'customerName': bookingData['data']['customerName'],
            'CustomerName': bookingData['data']['customerName'],
            'voucherNo': bookingData['data']['voucherNo'],
            'VoucherNo': bookingData['data']['voucherNo'],
            'customerContactNo': bookingData['data']['customerContactNo'],
            'CustomerContactNo': bookingData['data']['customerContactNo'],
            'id': bookingData['data']['bookingId'],
            'Id': bookingData['data']['bookingId'],
          },
        };

        _processAndAddAttendee(enrichedUpdate);
      } else {
        await _fetchAttendanceData();
      }
    } catch (e) {
      await _fetchAttendanceData();
    }
  }

  void _processAndAddAttendee(Map<String, dynamic> update) {
    final newAttendee = _formatAttendeeData(update);
    if (newAttendee == null) return;
    if (!mounted) return;

    setState(() {
      final bookingId =
          update['BookingId']?.toString() ?? update['bookingId']?.toString();
      final qrKey = update['QRKey'] ?? update['qrKey'];

      final exists = attendanceList.any((a) {
        return (bookingId != null && a['bookingId'] == bookingId) ||
            (qrKey != null && a['qrKey'] == qrKey) ||
            (a['name'] == newAttendee['name'] &&
                a['ticket'] == newAttendee['ticket'] &&
                a['name'] != 'Unknown');
      });

      if (!exists) {
        attendanceList.insert(0, newAttendee);
        totalScanned = attendanceList.length;
        _calculateTotalGuests();
        _showSnackBar('✓ ${newAttendee['name']} checked in', Colors.green);
      }
    });
  }

  Map<String, dynamic>? _formatAttendeeData(Map<String, dynamic> data) {
    try {
      String customerName = 'Unknown';
      String voucherNo = 'N/A';
      String? arrivedOn;
      String? contactNo;
      int guestAttending = 1;

      if (data.containsKey('customerName') ||
          data.containsKey('CustomerName')) {
        customerName =
            data['customerName'] ?? data['CustomerName'] ?? 'Unknown';
        voucherNo = data['voucherNo'] ?? data['VoucherNo'] ?? 'N/A';
        contactNo = data['customerContactNo'] ?? data['CustomerContactNo'];
        arrivedOn = data['arrivedOn'] ?? data['ArrivedOn'];
        guestAttending = data['guestAttending'] ?? data['GuestAttending'] ?? 1;
      } else if (data.containsKey('booking')) {
        var booking = data['booking'];
        customerName =
            booking['customerName'] ?? booking['CustomerName'] ?? 'Unknown';
        voucherNo = booking['voucherNo'] ?? booking['VoucherNo'] ?? 'N/A';
        contactNo =
            booking['customerContactNo'] ?? booking['CustomerContactNo'];
        arrivedOn = data['arrivedOn'] ?? data['ArrivedOn'];
        guestAttending = data['guestAttending'] ?? data['GuestAttending'] ?? 1;
      } else {
        customerName =
            data['CustomerName'] ??
            data['attendeeName'] ??
            data['name'] ??
            'Unknown';
        voucherNo =
            data['VoucherNo'] ?? data['ticketCode'] ?? data['ticket'] ?? 'N/A';
        arrivedOn = data['ArrivedOn'] ?? data['scannedAt'] ?? data['timestamp'];
        contactNo = data['CustomerContactNo'] ?? data['customerContactNo'];
        guestAttending = data['GuestAttending'] ?? data['guestAttending'] ?? 1;
      }

      return {
        'name': customerName,
        'ticket': voucherNo,
        'time': _formatTime(arrivedOn),
        'contactNo': contactNo ?? 'N/A',
        'bookingId': data['BookingId'] ?? data['bookingId'],
        'qrKey': data['QRKey'] ?? data['qrKey'],
        'guestAttending': guestAttending,
      };
    } catch (e) {
      return null;
    }
  }

  String _formatTime(dynamic timestamp) {
    if (timestamp == null) return TimeOfDay.now().format(context);
    try {
      final dateTime = timestamp is String
          ? DateTime.parse(timestamp)
          : timestamp as DateTime;
      return '${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
    } catch (e) {
      return TimeOfDay.now().format(context);
    }
  }

  void _calculateTotalGuests() {
    totalGuestsArrived = 0;
    for (var attendee in attendanceList) {
      totalGuestsArrived += (attendee['guestAttending'] as int?) ?? 1;
    }
  }

  Future<void> _fetchAttendanceData() async {
    setState(() => isLoading = true);
    try {
      final response = await AttendanceService.getBookings(
        widget.eventId,
        widget.token,
      );

      print('📊 API Response: ${response['data']}');

      if (response['success'] && mounted) {
        final data = response['data'];

        if (data is Map && data.containsKey('eventInfo')) {
          _eventInfo = data['eventInfo'];
          print('🎫 Event Info: $_eventInfo');
        }

        List<Map<String, dynamic>> tempList = [];

        if (data is List) {
          for (var item in data) {
            final formatted = _formatAttendeeData(item);
            if (formatted != null) tempList.add(formatted);
          }
        } else if (data is Map) {
          List? itemsToProcess;
          if (data.containsKey('arrivals'))
            itemsToProcess = data['arrivals'];
          else if (data.containsKey('bookings'))
            itemsToProcess = data['bookings'];
          else if (data.containsKey('attendees'))
            itemsToProcess = data['attendees'];
          else if (data.containsKey('customerArrivals'))
            itemsToProcess = data['customerArrivals'];
          else if (data.containsKey('data')) {
            var nestedData = data['data'];
            if (nestedData is List) itemsToProcess = nestedData;
          }

          if (itemsToProcess != null) {
            for (var item in itemsToProcess) {
              final formatted = _formatAttendeeData(item);
              if (formatted != null) tempList.add(formatted);
            }
          }
        }

        setState(() {
          attendanceList = tempList;
          totalScanned = attendanceList.length;
          _calculateTotalGuests();
          isLoading = false;
        });
      } else {
        setState(() => isLoading = false);
        _showSnackBar(response['message'] ?? 'Failed to load data', Colors.red);
      }
    } catch (e) {
      setState(() => isLoading = false);
      _showSnackBar('Error: $e', Colors.red);
    }
  }

  void _showSnackBar(String message, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: Duration(seconds: 3),
      ),
    );
  }

  void _changeEvent() {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext context) {
        return EventSelectionPopup(
          token: widget.token,
          userId: widget.userId,
          username: '',
        );
      },
    );
  }

  void _openScanner() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => QRScannerScreen(
          eventId: widget.eventId,
          eventName: widget.eventName,
          token: widget.token,
          userId: widget.userId,
          signalRService: _signalRService,
        ),
      ),
    );
    if (result == true) await _fetchAttendanceData();
  }

  void _logout() {
    _signalRSubscription?.cancel();
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => LoginScreen()),
      (Route<dynamic> route) => false,
    );
  }

  void _showPowerOffDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Column(
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: Color(0xFF69191E).withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.power_settings_new,
                  size: 40,
                  color: Color(0xFF69191E),
                ),
              ),
              SizedBox(height: 16),
              Text(
                'Sign Out',
                style: TextStyle(
                  color: Color(0xFF69191E),
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                ),
              ),
            ],
          ),
          content: Text(
            'Are you sure you want to exit the application?',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey[700], fontSize: 14),
          ),
          actions: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Color(0xFF69191E),
                      side: BorderSide(color: Color(0xFF69191E)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: Text(
                      'CANCEL',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      _logout();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Color(0xFF69191E),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: EdgeInsets.symmetric(vertical: 12),
                      elevation: 2,
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Text(
                          'EXIT',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFF1B845),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        _showPowerOffDialog();
        return false;
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Color(0xFF69191E),
          leading: IconButton(
            icon: Container(
              padding: EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Color(0xFFF1B845).withOpacity(0.2),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.refresh, color: Color(0xFFF1B845), size: 22),
            ),
            onPressed: _fetchAttendanceData,
          ),
          title: Text(
            'Attendance',
            style: TextStyle(
              color: Color(0xFFF1B845),
              fontWeight: FontWeight.bold,
            ),
          ),
          actions: [
            // Change Event Button
            IconButton(
              icon: Container(
                padding: EdgeInsets.all(6),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(0xFFF1B845).withOpacity(0.3),
                      Color(0xFF69191E).withOpacity(0.5),
                    ],
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Color(0xFFF1B845).withOpacity(0.5),
                    width: 1.5,
                  ),
                ),
                child: Icon(
                  Icons.event_note,
                  color: Color(0xFFF1B845),
                  size: 22,
                ),
              ),
              onPressed: _changeEvent,
              tooltip: 'Change Event',
            ),
            // Sign Out Button
            IconButton(
              icon: Container(
                padding: EdgeInsets.all(6),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(0xFFF1B845).withOpacity(0.3),
                      Color(0xFF69191E).withOpacity(0.5),
                    ],
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Color(0xFFF1B845).withOpacity(0.5),
                    width: 1.5,
                  ),
                ),
                child: Icon(
                  Icons.power_settings_new,
                  color: Color(0xFFF1B845),
                  size: 22,
                ),
              ),
              onPressed: _showPowerOffDialog,
              tooltip: 'Sign Out',
            ),
            SizedBox(width: 8),
          ],
        ),
        body: Column(
          children: [
            // Event Banner Image
            Container(
              width: double.infinity,
              height: 180,
              decoration: BoxDecoration(
                color: Color(0xFF69191E).withOpacity(0.1),
                border: Border(
                  bottom: BorderSide(
                    color: Color(0xFF69191E).withOpacity(0.2),
                    width: 1,
                  ),
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Image with proper alignment
                  _eventImageUrl != null && _eventImageUrl!.isNotEmpty
                      ? ClipRect(
                          child: Align(
                            alignment: Alignment.topCenter,
                            heightFactor: 1.0,
                            child: Image.network(
                              _eventImageUrl!,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              alignment: Alignment.topCenter,
                              errorBuilder: (context, error, stackTrace) {
                                return _buildPlaceholderBanner(showError: true);
                              },
                              loadingBuilder:
                                  (context, child, loadingProgress) {
                                    if (loadingProgress == null) return child;
                                    return Center(
                                      child: CircularProgressIndicator(
                                        color: Color(0xFF69191E),
                                      ),
                                    );
                                  },
                            ),
                          ),
                        )
                      : _buildPlaceholderBanner(showError: false),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withOpacity(0.6),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 8,
                    left: 12,
                    right: 12,
                    child: Text(
                      widget.eventName,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        shadows: [
                          Shadow(
                            color: Colors.black.withOpacity(0.7),
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),

            // Stats row - Only Total Scanned and Guest Arrived
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(bottom: BorderSide(color: Colors.grey.shade300)),
              ),
              child: Row(
                children: [
                  // Total Scanned
                  Expanded(
                    child: _buildStatCard(
                      label: 'Total Scanned',
                      value: totalScanned.toString(),
                      color: Color(0xFF69191E),
                    ),
                  ),
                  SizedBox(width: 12),

                  // Guest Arrived
                  Expanded(
                    child: _buildStatCard(
                      label: 'Guest Arrived',
                      value: totalGuestsArrived.toString(),
                      color: Colors.green,
                    ),
                  ),
                ],
              ),
            ),

            // Table Header
            Container(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.grey[50],
                border: Border(bottom: BorderSide(color: Colors.grey.shade400)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    child: Text(
                      'S.No',
                      style: TextStyle(
                        color: Color(0xFF69191E),
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: Text(
                      'Name',
                      style: TextStyle(
                        color: Color(0xFF69191E),
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: Text(
                      'Voucher ID',
                      style: TextStyle(
                        color: Color(0xFF69191E),
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  SizedBox(width: 8),
                  Container(
                    width: 60,
                    child: Text(
                      'Time',
                      style: TextStyle(
                        color: Color(0xFF69191E),
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),

            // Attendance List
            Expanded(
              child: isLoading
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircularProgressIndicator(color: Color(0xFF69191E)),
                          SizedBox(height: 16),
                          Text(
                            'Loading attendance...',
                            style: TextStyle(
                              color: Color(0xFF69191E),
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    )
                  : Stack(
                      children: [
                        // Content area (either list or empty state)
                        attendanceList.isEmpty
                            ? Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.qr_code_scanner,
                                      size: 80,
                                      color: Colors.grey.shade400,
                                    ),
                                    SizedBox(height: 20),
                                    Text(
                                      'No scans yet',
                                      style: TextStyle(
                                        fontSize: 18,
                                        color: Colors.grey.shade600,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    SizedBox(height: 8),
                                    Text(
                                      'Scan your first ticket to get started',
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: Colors.grey.shade500,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : ListView.builder(
                                padding: EdgeInsets.only(bottom: 80),
                                itemCount: attendanceList.length,
                                itemBuilder: (context, index) {
                                  final attendee = attendanceList[index];
                                  final serialNo =
                                      attendanceList.length - index;
                                  return _buildTableRow(
                                    attendee,
                                    serialNo,
                                    index,
                                  );
                                },
                              ),

                        // Fixed "Scan Next" Button at bottom - ALWAYS VISIBLE
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          child: Container(
                            height: 80,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              border: Border(
                                top: BorderSide(
                                  color: Colors.grey.shade300,
                                  width: 1,
                                ),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black12,
                                  blurRadius: 4,
                                  offset: Offset(0, -2),
                                ),
                              ],
                            ),
                            child: Padding(
                              padding: EdgeInsets.all(12),
                              child: Center(
                                child: Container(
                                  width: 180,
                                  child: ElevatedButton.icon(
                                    onPressed: _openScanner,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Color(0xFF69191E),
                                      foregroundColor: Colors.white,
                                      padding: EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      elevation: 4,
                                      shadowColor: Color(
                                        0xFF69191E,
                                      ).withOpacity(0.3),
                                    ),
                                    icon: Icon(
                                      Icons.qr_code_scanner,
                                      color: Color(0xFFF1B845),
                                      size: 20,
                                    ),
                                    label: Text(
                                      'SCAN TICKET',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFFF1B845),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard({
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      height: 60,
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3), width: 1.5),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                color: color,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(width: 10),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: color,
              height: 1.0,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildPlaceholderBanner({bool showError = false}) {
    return Container(
      color: Color(0xFF69191E).withOpacity(0.1),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              showError ? Icons.broken_image : Icons.image,
              size: 40,
              color: showError
                  ? Colors.orange.withOpacity(0.5)
                  : Color(0xFF69191E).withOpacity(0.3),
            ),
            SizedBox(height: 8),
            Text(
              showError ? 'Image not found (404)' : 'Event Banner',
              style: TextStyle(
                color: showError
                    ? Colors.orange.withOpacity(0.7)
                    : Color(0xFF69191E).withOpacity(0.5),
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (showError)
              Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'Image file not uploaded',
                  style: TextStyle(color: Colors.grey, fontSize: 11),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTableRow(
    Map<String, dynamic> attendee,
    int serialNo,
    int index,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: index % 2 == 0 ? Colors.white : Colors.grey[50],
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              child: Text(
                serialNo.toString(),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF69191E),
                ),
                textAlign: TextAlign.center,
              ),
            ),
            SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: Text(
                attendee['name'] ?? 'Unknown',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: Colors.grey[800],
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: Text(
                attendee['ticket']?.toString() ?? 'N/A',
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFF69191E),
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            SizedBox(width: 8),
            Container(
              width: 60,
              child: Text(
                attendee['time'] ?? 'N/A',
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w500,
                  fontFamily: 'Monospace',
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

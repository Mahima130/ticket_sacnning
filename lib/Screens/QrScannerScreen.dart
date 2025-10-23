// lib/screens/qr_scanner_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:ticket_scanning/Service/attendance_service.dart';
import 'package:ticket_scanning/Service/signalr_service.dart';

class QRScannerScreen extends StatefulWidget {
  final String eventId;
  final String eventName;
  final String token;
  final String userId;
  final SignalRService signalRService;

  QRScannerScreen({
    required this.eventId,
    required this.eventName,
    required this.token,
    required this.userId,
    required this.signalRService,
  });

  @override
  _QRScannerScreenState createState() => _QRScannerScreenState();
}

class _QRScannerScreenState extends State<QRScannerScreen>
    with SingleTickerProviderStateMixin {
  late MobileScannerController controller;
  bool isProcessing = false;
  bool isFlashOn = false;
  bool _isControllerInitialized = false;
  bool _isDialogOpen = false;

  // Event info from API
  Map<String, dynamic>? _eventInfo;
  bool _isEventInfoLoaded = false;

  // Form controllers
  final TextEditingController _balanceAmountController =
      TextEditingController();
  final TextEditingController _collectorNameController =
      TextEditingController();
  final TextEditingController _guestAttendingController =
      TextEditingController();

  // Collector suggestions
  List<String> _collectorSuggestions = [];
  bool _loadingCollectors = false;

  // Guest attending validation
  bool _guestAttendingError = false;
  String _guestAttendingErrorMessage = '';

  // Debounce/lock to prevent multiple dialog opens
  Timer? _scanCooldownTimer;

  // Animation for scan box
  late AnimationController _glowController;
  late Animation<double> _glowAnimation;

  @override
  void initState() {
    super.initState();
    _initializeCameraWithErrorHandling();
    _ensureSignalRConnection();
    _fetchEventInfo();

    _glowController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 1200),
    );
    _glowAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _glowController, curve: Curves.easeInOut),
    );
    _glowController.repeat(reverse: true);
  }

  Future<void> _initializeCameraWithErrorHandling() async {
    try {
      controller = MobileScannerController(
        detectionSpeed: DetectionSpeed.normal,
        facing: CameraFacing.back,
        torchEnabled: false,
        returnImage: false,
      );

      await Future.delayed(Duration(milliseconds: 500));

      if (mounted) {
        setState(() {
          _isControllerInitialized = true;
        });
        print('✅ Camera initialized successfully');
      }
    } catch (e) {
      print('❌ Camera initialization failed: $e');
      if (mounted) {
        _showCameraErrorDialog();
      }
    }
  }

  void _showCameraErrorDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.camera_alt_outlined, color: Colors.red, size: 32),
            SizedBox(width: 10),
            Text('Camera Error', style: TextStyle(color: Color(0xFF69191E))),
          ],
        ),
        content: Text(
          'Unable to access camera. Please check:\n\n'
          '• Camera permissions are granted\n'
          '• Camera is not being used by another app\n'
          '• Device camera is working properly',
          style: TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pop(context);
            },
            child: Text('GO BACK', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _initializeCameraWithErrorHandling();
            },
            style: ElevatedButton.styleFrom(backgroundColor: Color(0xFF69191E)),
            child: Text('RETRY', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _ensureSignalRConnection() async {
    if (!widget.signalRService.isConnected) {
      print('🔄 SignalR not connected, attempting to connect...');
      await widget.signalRService.connect(widget.token, widget.eventId);
    } else {
      print('✅ SignalR already connected');
    }
  }

  Future<void> _fetchEventInfo() async {
    try {
      print('📡 Fetching event info for event: ${widget.eventId}');

      final response = await AttendanceService.getBookings(
        widget.eventId,
        widget.token,
      );

      if (response['success'] && response['data'] != null) {
        final data = response['data'];

        var eventInfo = data['eventInfo'] ?? data['EventInfo'];

        if (eventInfo != null) {
          setState(() {
            _eventInfo = eventInfo;
            _isEventInfoLoaded = true;
          });

          print('✅ Event Info Loaded: $_eventInfo');

          var eventType = _eventInfo!['EventType'] ?? _eventInfo!['eventType'];
          var seatProvision =
              _eventInfo!['SeatProvision'] ?? _eventInfo!['seatProvision'];
          var pax = _eventInfo!['PAX'] ?? _eventInfo!['pax'];
          var noOfGuest =
              _eventInfo!['NoOfGuestAllowed'] ??
              _eventInfo!['noOfGuestAllowed'];

          print('📋 Event Type: $eventType');
          print('📋 Seat Provision: $seatProvision');
          print('📋 PAX: $pax');
          print('📋 NoOfGuestAllowed: $noOfGuest');
        } else {
          print('⚠️ Event info not found in response');
        }
      } else {
        print('⚠️ Failed to fetch event info: ${response['message']}');
      }
    } catch (e) {
      print('❌ Error fetching event info: $e');
    }
  }

  @override
  void dispose() {
    _balanceAmountController.dispose();
    _collectorNameController.dispose();
    _guestAttendingController.dispose();
    _glowController.dispose();
    if (_isControllerInitialized) {
      try {
        controller.dispose();
      } catch (e) {
        print('Error disposing controller: $e');
      }
    }
    _scanCooldownTimer?.cancel();
    super.dispose();
  }

  void _goBack() {
    Navigator.of(context).pop(false);
  }

  Future<bool> _onWillPop() async {
    _goBack();
    return false;
  }

  void _handleScannedData(BarcodeCapture capture) {
    if (isProcessing || _isDialogOpen) return;

    final barcodes = capture.barcodes;
    if (barcodes.isEmpty) return;

    final raw = barcodes.first.rawValue;
    if (raw == null) return;

    String qrKey = raw.trim();

    if (qrKey.isEmpty) {
      _showErrorDialog('QR code is empty');
      return;
    }

    if (qrKey.toLowerCase().startsWith('qrkey:')) {
      qrKey = qrKey.substring(6).trim();
      print('🔧 Stripped prefix, extracted GUID: $qrKey');
    }

    if (!AttendanceService.isValidGuid(qrKey)) {
      _showErrorDialog(
        'Invalid QR code format.\n\nExpected: GUID format\nReceived: ${qrKey.length > 50 ? qrKey.substring(0, 50) + "..." : qrKey}',
      );
      return;
    }

    if (_scanCooldownTimer != null && _scanCooldownTimer!.isActive) {
      print('⏳ Scan cooldown active, ignoring duplicate scan.');
      return;
    }

    _scanCooldownTimer = Timer(Duration(seconds: 2), () {});

    setState(() => isProcessing = true);

    _checkTicketAndProceed(qrKey);
  }

  Future<void> _checkTicketAndProceed(String qrKey) async {
    try {
      print('🎫 Checking ticket status for QR: $qrKey');

      final bookingResponse = await AttendanceService.getBookingForPayment(
        token: widget.token,
        qrKey: qrKey,
      );

      if (!mounted) return;

      print('📦 Booking Response: $bookingResponse');

      if (bookingResponse['success']) {
        var bookingData = bookingResponse['data'];

        bool alreadyMarked = bookingData['alreadyMarked'] ?? false;

        print('🔍 Already Marked Flag: $alreadyMarked');

        if (alreadyMarked) {
          var arrivalInfo = bookingData['arrivalInfo'];
          setState(() => isProcessing = false);
          _showAlreadyScannedDialog({
            'message': 'Attendance already marked for this booking',
            'customerName': bookingData['customerName'],
            'arrivedOn': bookingData['arrivedOn'],
            'voucherNo': bookingData['voucherNo'],
            'eventName': bookingData['eventName'],
            'paymentCollectedBy':
                arrivalInfo?['paymentCollectedBy'] ??
                arrivalInfo?['PaymentCollectedBy'],
            'balanceAmountPaid':
                arrivalInfo?['balanceAmountPaid'] ??
                arrivalInfo?['BalanceAmountPaid'],
          }, qrKey);
          return;
        }

        bool isPaidEvent =
            _eventInfo?['EventType'] == 'Paid' ||
            _eventInfo?['eventType'] == 'Paid';

        print(
          '💰 Event Type: ${_eventInfo?['EventType']} | Is Paid: $isPaidEvent',
        );

        // ✅ ALWAYS show dialog (both paid and free events)
        if (isPaidEvent) {
          print('✅ Paid event - showing payment dialog');
          _showPaymentDialog(qrKey, bookingData);
        } else {
          print('✅ Free event - showing guest details dialog');
          _showFreeEventDialog(qrKey, bookingData);
        }
      } else {
        setState(() => isProcessing = false);
        _showErrorDialog(
          bookingResponse['message'] ?? 'Failed to fetch booking details',
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() => isProcessing = false);
        _showErrorDialog('Error checking ticket: $error');
      }
    }
  }

  int? _getMaxGuestAllowed() {
    if (_eventInfo == null) return null;

    if (_eventInfo!['SeatProvision'] == 'Table Number Wise' ||
        _eventInfo!['seatProvision'] == 'Table Number Wise') {
      final pax = _eventInfo!['PAX'] ?? _eventInfo!['pax'];
      if (pax != null) {
        return int.tryParse(pax.toString());
      }
    }

    final noOfGuests =
        _eventInfo!['NoOfGuestAllowed'] ?? _eventInfo!['noOfGuestAllowed'];
    if (noOfGuests != null) {
      return int.tryParse(noOfGuests.toString());
    }

    return null;
  }

  String _getGuestAllowedText() {
    if (_eventInfo == null) return 'N/A';

    if (_eventInfo!['SeatProvision'] == 'Table Number Wise' ||
        _eventInfo!['seatProvision'] == 'Table Number Wise') {
      final pax = _eventInfo!['PAX'] ?? _eventInfo!['pax'];
      return pax?.toString() ?? 'N/A';
    }

    final noOfGuests =
        _eventInfo!['NoOfGuestAllowed'] ?? _eventInfo!['noOfGuestAllowed'];
    return noOfGuests?.toString() ?? 'N/A';
  }

  void _showFreeEventDialog(String qrKey, Map<String, dynamic>? booking) {
    if (booking == null) {
      _showErrorDialog('Unable to fetch booking details for this QR code.');
      setState(() => isProcessing = false);
      return;
    }

    _isDialogOpen = true;

    print('🎟️ Free Event Dialog - Raw booking data: $booking');

    String customerName =
        booking['customerName'] ??
        booking['CustomerName'] ??
        booking['name'] ??
        booking['Name'] ??
        'Unknown Customer';

    String guestAllowed = _getGuestAllowedText();
    _guestAttendingController.clear(); // Start with empty field
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              insetPadding: EdgeInsets.symmetric(
                horizontal: MediaQuery.of(context).size.width * 0.05,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              backgroundColor: Colors.white,
              titlePadding: EdgeInsets.zero,
              title: Container(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Color(0xFF69191E).withOpacity(0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.person, color: Color(0xFF69191E)),
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            customerName,
                            style: TextStyle(
                              color: Color(0xFF69191E),
                              fontWeight: FontWeight.bold,
                              fontSize: 20,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.green.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.green, width: 1.5),
                      ),
                      child: Text(
                        widget.eventName,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.green[800],
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),

                    SizedBox(height: 16),

                    // Guest Details Section
                    Container(
                      padding: EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey.withOpacity(0.03),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Column(
                        children: [
                          // Replace the Row containing guest details (around line 760-850)
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Guest Allowed', // Changed from 'Guests Attending'
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                        color: Colors.grey[800],
                                      ),
                                    ),
                                    SizedBox(height: 6),
                                    Container(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.blue.withOpacity(0.05),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: Colors.blue.withOpacity(0.2),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.start,
                                        children: [
                                          Icon(
                                            Icons.people_outline,
                                            color: Colors.blue[800],
                                            size: 18,
                                          ),
                                          SizedBox(width: 30),
                                          Text(
                                            guestAllowed,
                                            style: TextStyle(
                                              fontSize: 16,
                                              color: Colors.blue[800],
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Guests Attending', // Changed from 'Allowed'
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                        color: Colors.grey[800],
                                      ),
                                    ),
                                    SizedBox(height: 6),
                                    TextField(
                                      controller: _guestAttendingController,
                                      autofocus: false,
                                      keyboardType: TextInputType.number,
                                      style: TextStyle(fontSize: 13),
                                      onTap: () {
                                        _guestAttendingController.selection =
                                            TextSelection(
                                              baseOffset: 0,
                                              extentOffset:
                                                  _guestAttendingController
                                                      .text
                                                      .length,
                                            );
                                      },
                                      onChanged: (value) {
                                        // Clear error when user starts typing
                                        if (_guestAttendingError) {
                                          setDialogState(() {
                                            _guestAttendingError = false;
                                            _guestAttendingErrorMessage = '';
                                          });
                                        }

                                        if (value.isNotEmpty) {
                                          int? entered = int.tryParse(value);
                                          int? maxAllowed = int.tryParse(
                                            guestAllowed,
                                          );
                                          if (entered != null &&
                                              maxAllowed != null &&
                                              entered > maxAllowed) {
                                            _guestAttendingController.text =
                                                maxAllowed.toString();
                                            _guestAttendingController
                                                    .selection =
                                                TextSelection.fromPosition(
                                                  TextPosition(
                                                    offset:
                                                        _guestAttendingController
                                                            .text
                                                            .length,
                                                  ),
                                                );
                                          }
                                        }
                                      },
                                      decoration: InputDecoration(
                                        hintText: 'Enter number',
                                        hintStyle: TextStyle(
                                          fontSize: 12,
                                          color: _guestAttendingError
                                              ? Colors.red[300]
                                              : Colors.grey[600],
                                        ),
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 8,
                                        ),

                                        // Keep width: 1.5 for all borders (consistent sizing)
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                          borderSide: BorderSide(
                                            color: _guestAttendingError
                                                ? Colors.red
                                                : Colors.grey.shade400,
                                            width:
                                                1.5, // ← Consistent width prevents layout shift
                                          ),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                          borderSide: BorderSide(
                                            color: _guestAttendingError
                                                ? Colors.red
                                                : Colors.grey.shade400,
                                            width: 1.5, // ← Same width always
                                          ),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                          borderSide: BorderSide(
                                            color: _guestAttendingError
                                                ? Colors.red
                                                : Color(0xFF69191E),
                                            width: 1.5, // ← Same width always
                                          ),
                                        ),
                                        errorBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                          borderSide: BorderSide(
                                            color: Colors.red,
                                            width: 1.5, // ← Same width always
                                          ),
                                        ),
                                        focusedErrorBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                          borderSide: BorderSide(
                                            color: Colors.red,
                                            width: 1.5, // ← Same width always
                                          ),
                                        ),

                                        prefixIcon: Icon(
                                          Icons.people_outline,
                                          color: _guestAttendingError
                                              ? Colors.red
                                              : Color(0xFF69191E),
                                          size: 18,
                                        ),

                                        // Light red background when error
                                        filled: _guestAttendingError,
                                        fillColor: _guestAttendingError
                                            ? Colors.red.withOpacity(0.05)
                                            : null,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                    setState(() {
                      isProcessing = false;
                      _isDialogOpen = false;
                    });
                  },
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  ),
                  child: Text(
                    'CANCEL',
                    style: TextStyle(
                      color: Colors.grey[700],
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
                ElevatedButton(
                  onPressed: () {
                    String guestStr = _guestAttendingController.text.trim();

                    // Validate guest attending is not empty
                    if (guestStr.isEmpty) {
                      setDialogState(() {
                        _guestAttendingError = true;
                        _guestAttendingErrorMessage =
                            ''; // No text, just red border
                      });

                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Please enter number of guests attending',
                          ),
                          backgroundColor: Colors.red,
                          behavior: SnackBarBehavior.floating,
                          duration: Duration(seconds: 2),
                        ),
                      );
                      return;
                    }

                    int? guestAttending = int.tryParse(guestStr);

                    if (guestAttending == null || guestAttending < 1) {
                      setDialogState(() {
                        _guestAttendingError = true;
                        _guestAttendingErrorMessage =
                            ''; // No text, just red border
                      });

                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Please enter a valid number'),
                          backgroundColor: Colors.red,
                          duration: Duration(seconds: 2),
                        ),
                      );
                      return;
                    }

                    // Validate against max allowed
                    int? maxAllowed = int.tryParse(guestAllowed);
                    if (maxAllowed != null && guestAttending > maxAllowed) {
                      setDialogState(() {
                        _guestAttendingError = true;
                        _guestAttendingErrorMessage =
                            ''; // No text, just red border
                      });

                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Maximum $maxAllowed guests allowed'),
                          backgroundColor: Colors.red,
                          behavior: SnackBarBehavior.floating,
                          duration: Duration(seconds: 2),
                        ),
                      );
                      return;
                    }

                    // Clear error state
                    setState(() {
                      _guestAttendingError = false;
                      _guestAttendingErrorMessage = '';
                    });

                    Navigator.pop(context);
                    _isDialogOpen = false;

                    // Mark arrival with guest count for free event
                    _processScannedData(
                      qrKey,
                      balanceAmountPaid: 0.0,
                      collectorName: '',
                      guestAttending: guestAttending,
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Color(0xFF69191E),
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    'CONFIRM ENTRY',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    ).then((_) {
      setState(() {
        _isDialogOpen = false;
        isProcessing = false;
      });
    });
  }

  void _showPaymentDialog(String qrKey, Map<String, dynamic>? booking) {
    if (booking == null) {
      _showErrorDialog('Unable to fetch booking details for this QR code.');
      setState(() => isProcessing = false);
      return;
    }

    _isDialogOpen = true;

    print('💳 Payment Dialog - Raw booking data: $booking');

    String customerName =
        booking['customerName'] ??
        booking['CustomerName'] ??
        booking['name'] ??
        booking['Name'] ??
        'Unknown Customer';

    double balanceAmount = 0.0;
    try {
      var balanceValue =
          booking['balanceAmount'] ??
          booking['balancedAmount'] ??
          booking['BalancedAmount'] ??
          booking['BalanceAmount'] ??
          0;
      if (balanceValue is String)
        balanceAmount = double.tryParse(balanceValue) ?? 0.0;
      else if (balanceValue is num)
        balanceAmount = balanceValue.toDouble();
    } catch (e) {
      print('❌ Error parsing balance amount: $e');
    }

    double advanceAmount = 0.0;
    try {
      var adv = booking['advanceAmount'] ?? booking['AdvanceAmount'] ?? 0;
      if (adv is String)
        advanceAmount = double.tryParse(adv) ?? 0.0;
      else if (adv is num)
        advanceAmount = adv.toDouble();
    } catch (e) {
      print('❌ Error parsing advance amount: $e');
    }

    double ticketAmount = 0.0;

    if (_eventInfo != null) {
      var tableCharge =
          _eventInfo!['TableCharge'] ?? _eventInfo!['tableCharge'];
      if (tableCharge != null && tableCharge != 0) {
        if (tableCharge is String) {
          ticketAmount = double.tryParse(tableCharge) ?? 0.0;
        } else if (tableCharge is num) {
          ticketAmount = tableCharge.toDouble();
        }
        if (ticketAmount > 0) {
          print('📊 Table Charge from Event Info: ₹$ticketAmount');
        }
      }
    }

    if (ticketAmount == 0.0 && _eventInfo != null) {
      var ticketCharge =
          _eventInfo!['TicketAmount'] ?? _eventInfo!['ticketAmount'];
      if (ticketCharge != null && ticketCharge != 0) {
        if (ticketCharge is String) {
          ticketAmount = double.tryParse(ticketCharge) ?? 0.0;
        } else if (ticketCharge is num) {
          ticketAmount = ticketCharge.toDouble();
        }
        if (ticketAmount > 0) {
          print('📊 Ticket Amount from Event Info: ₹$ticketAmount');
        }
      }
    }

    if (ticketAmount == 0.0) {
      var tkt = booking['ticketAmount'] ?? booking['TicketAmount'];
      var tableChg = booking['tableCharge'] ?? booking['TableCharge'];

      var amountValue = tkt ?? tableChg ?? 0;

      if (amountValue is String) {
        ticketAmount = double.tryParse(amountValue) ?? 0.0;
      } else if (amountValue is num) {
        ticketAmount = amountValue.toDouble();
      }
      if (ticketAmount > 0) {
        print('📊 Amount from Booking: ₹$ticketAmount');
      }
    }

    String displayAmount = ticketAmount.toStringAsFixed(0);
    print('💰 Total Amount (Ticket/Table): ₹$displayAmount');

    String guestAllowed = _getGuestAllowedText();

    _balanceAmountController.text = balanceAmount > 0
        ? balanceAmount.toStringAsFixed(0)
        : '';
    _collectorNameController.clear();
    _guestAttendingController.clear(); // Start with empty field

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              backgroundColor: Colors.white,
              titlePadding: EdgeInsets.zero,
              title: Container(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Color(0xFF69191E).withOpacity(0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.person, color: Color(0xFF69191E)),
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            customerName,
                            style: TextStyle(
                              color: Color(0xFF69191E),
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          SizedBox(height: 2),
                          Text(
                            booking['eventName'] ??
                                booking['EventName'] ??
                                widget.eventName,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[700],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: balanceAmount > 0
                            ? Colors.orange.withOpacity(0.06)
                            : Colors.green.withOpacity(0.06),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: balanceAmount > 0
                              ? Colors.orange
                              : Colors.green,
                          width: 1.5,
                        ),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Total Amount',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey[600],
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    SizedBox(height: 4),
                                    Text(
                                      '₹$displayAmount',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.grey[800],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Advance Amount',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey[600],
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    SizedBox(height: 4),
                                    Text(
                                      '₹${advanceAmount.toStringAsFixed(0)}',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.grey[800],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 12),

                          // Replace the problematic Row with this code:
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: balanceAmount > 0
                                  ? Colors.orange.withOpacity(0.1)
                                  : Colors.green.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Balance Amount',
                                  style: TextStyle(
                                    fontSize: 13, // Increased font size
                                    color: Colors.grey[700],
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                SizedBox(width: 8), // Reduced gap
                                Text(
                                  '₹${balanceAmount.toStringAsFixed(0)}',
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    color: balanceAmount > 0
                                        ? Colors.orange[800]
                                        : Colors.green[800],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    SizedBox(height: 12),
                    Container(
                      padding: EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey.withOpacity(0.03),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Balance Paid',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                        color: Colors.grey[800],
                                      ),
                                    ),
                                    SizedBox(height: 6),
                                    TextField(
                                      controller: _balanceAmountController,
                                      keyboardType:
                                          TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                      style: TextStyle(fontSize: 13),
                                      decoration: InputDecoration(
                                        hintText: 'Amount',
                                        hintStyle: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey[600],
                                        ),
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 8,
                                        ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                          borderSide: BorderSide(
                                            color: Colors.grey.shade400,
                                          ),
                                        ),
                                        prefix: Padding(
                                          padding: EdgeInsets.only(right: 4),
                                          child: Text(
                                            '₹',
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: Colors.grey[700],
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Collected By',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                        color: Colors.grey[800],
                                      ),
                                    ),
                                    SizedBox(height: 6),
                                    Container(
                                      height: 44,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: Colors.grey.shade400,
                                        ),
                                      ),
                                      child: Autocomplete<String>(
                                        optionsBuilder:
                                            (
                                              TextEditingValue textEditingValue,
                                            ) async {
                                              if (textEditingValue
                                                  .text
                                                  .isEmpty) {
                                                return [];
                                              }

                                              setDialogState(
                                                () => _loadingCollectors = true,
                                              );

                                              final suggestions =
                                                  await AttendanceService.getPaymentCollectors(
                                                    token: widget.token,
                                                    query:
                                                        textEditingValue.text,
                                                  );

                                              setDialogState(() {
                                                _collectorSuggestions =
                                                    suggestions;
                                                _loadingCollectors = false;
                                              });

                                              return suggestions;
                                            },
                                        onSelected: (String selection) {
                                          setDialogState(() {
                                            _collectorNameController.text =
                                                selection;
                                          });
                                        },
                                        fieldViewBuilder:
                                            (
                                              BuildContext context,
                                              TextEditingController
                                              textEditingController,
                                              FocusNode focusNode,
                                              VoidCallback onFieldSubmitted,
                                            ) {
                                              return TextField(
                                                controller:
                                                    textEditingController,
                                                focusNode: focusNode,
                                                style: TextStyle(fontSize: 12),
                                                decoration: InputDecoration(
                                                  hintText: 'Search',
                                                  hintStyle: TextStyle(
                                                    fontSize: 12,
                                                    color: Colors.grey[600],
                                                  ),
                                                  isDense: true,
                                                  border: InputBorder.none,
                                                  contentPadding:
                                                      EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 12,
                                                      ),
                                                  prefixIcon: Icon(
                                                    Icons.person_outline,
                                                    color: Color(0xFF69191E),
                                                    size: 18,
                                                  ),
                                                  prefixIconConstraints:
                                                      BoxConstraints(
                                                        minWidth: 36,
                                                        minHeight: 36,
                                                      ),
                                                  suffixIcon: _loadingCollectors
                                                      ? SizedBox(
                                                          width: 32,
                                                          height: 32,
                                                          child: Padding(
                                                            padding:
                                                                EdgeInsets.all(
                                                                  8,
                                                                ),
                                                            child: CircularProgressIndicator(
                                                              strokeWidth: 2,
                                                              valueColor:
                                                                  AlwaysStoppedAnimation<
                                                                    Color
                                                                  >(
                                                                    Color(
                                                                      0xFF69191E,
                                                                    ),
                                                                  ),
                                                            ),
                                                          ),
                                                        )
                                                      : null,
                                                ),
                                              );
                                            },
                                        optionsViewBuilder:
                                            (
                                              BuildContext context,
                                              AutocompleteOnSelected<String>
                                              onSelected,
                                              Iterable<String> options,
                                            ) {
                                              return Align(
                                                alignment: Alignment.topLeft,
                                                child: Material(
                                                  elevation: 4.0,
                                                  child: Container(
                                                    width: 250,
                                                    color: Colors.white,
                                                    child: ListView.builder(
                                                      padding: EdgeInsets.zero,
                                                      shrinkWrap: true,
                                                      itemCount: options.length,
                                                      itemBuilder:
                                                          (
                                                            BuildContext
                                                            context,
                                                            int index,
                                                          ) {
                                                            final String
                                                            option = options
                                                                .elementAt(
                                                                  index,
                                                                );
                                                            return InkWell(
                                                              onTap: () {
                                                                onSelected(
                                                                  option,
                                                                );
                                                              },
                                                              child: Padding(
                                                                padding:
                                                                    EdgeInsets.symmetric(
                                                                      horizontal:
                                                                          12,
                                                                      vertical:
                                                                          10,
                                                                    ),
                                                                child: Text(
                                                                  option,
                                                                  style: TextStyle(
                                                                    fontSize:
                                                                        12,
                                                                    color: Colors
                                                                        .grey[800],
                                                                  ),
                                                                ),
                                                              ),
                                                            );
                                                          },
                                                    ),
                                                  ),
                                                ),
                                              );
                                            },
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 12),
                          // Replace the Row containing guest details (around line 1350-1450)
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Guest Allowed', // Changed from 'Guests Attending'
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                        color: Colors.grey[800],
                                      ),
                                    ),
                                    SizedBox(height: 6),
                                    Container(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.blue.withOpacity(0.05),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: Colors.blue.withOpacity(0.2),
                                        ),
                                      ),
                                      child: Center(
                                        child: Text(
                                          guestAllowed,
                                          style: TextStyle(
                                            fontSize: 16,
                                            color: Colors.blue[800],
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Guests Attending', // Changed from 'Allowed'
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                        color: Colors.grey[800],
                                      ),
                                    ),
                                    SizedBox(height: 6),
                                    TextField(
                                      controller: _guestAttendingController,
                                      autofocus: true,
                                      keyboardType: TextInputType.number,
                                      style: TextStyle(fontSize: 13),
                                      onTap: () {
                                        // ← ADD THIS BLOCK
                                        _guestAttendingController.selection =
                                            TextSelection(
                                              baseOffset: 0,
                                              extentOffset:
                                                  _guestAttendingController
                                                      .text
                                                      .length,
                                            );
                                      },
                                      onChanged: (value) {
                                        // Add validation
                                        if (value.isNotEmpty) {
                                          int? entered = int.tryParse(value);
                                          int? maxAllowed = int.tryParse(
                                            guestAllowed,
                                          );
                                          if (entered != null &&
                                              maxAllowed != null &&
                                              entered > maxAllowed) {
                                            _guestAttendingController.text =
                                                maxAllowed.toString();
                                            _guestAttendingController
                                                    .selection =
                                                TextSelection.fromPosition(
                                                  TextPosition(
                                                    offset:
                                                        _guestAttendingController
                                                            .text
                                                            .length,
                                                  ),
                                                );
                                          }
                                        }
                                      },
                                      decoration: InputDecoration(
                                        hintText: 'Enter number',
                                        hintStyle: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey[600],
                                        ),
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 8,
                                        ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                          borderSide: BorderSide(
                                            color: Colors.grey.shade400,
                                          ),
                                        ),
                                        prefixIcon: Icon(
                                          Icons.people_outline,
                                          color: Color(0xFF69191E),
                                          size: 18,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                    setState(() {
                      isProcessing = false;
                      _isDialogOpen = false;
                    });
                  },
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  ),
                  child: Text(
                    'CANCEL',
                    style: TextStyle(
                      color: Colors.grey[700],
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
                ElevatedButton(
                  onPressed: () {
                    String balPaidStr = _balanceAmountController.text.trim();
                    double? balPaid;
                    if (balPaidStr.isNotEmpty) {
                      balPaid = double.tryParse(balPaidStr);
                    }

                    String collectorName = _collectorNameController.text.trim();

                    String guestStr = _guestAttendingController.text.trim();

                    // Validate guest attending is not empty
                    if (guestStr.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Please enter number of guests attending',
                          ),
                          backgroundColor: Colors.red,
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                      return;
                    }

                    int? guestAttending = int.tryParse(guestStr);

                    if (guestAttending == null || guestAttending < 1) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Please enter a valid number'),
                          backgroundColor: Colors.red,
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                      return;
                    }

                    Navigator.pop(context);
                    _isDialogOpen = false;
                    _processScannedData(
                      qrKey,
                      balanceAmountPaid: balPaid,
                      collectorName: collectorName,
                      guestAttending: guestAttending,
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Color(0xFF69191E),
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    'Confirm Entry',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    ).then((_) {
      setState(() {
        _isDialogOpen = false;
        isProcessing = false;
      });
    });
  }

  Future<void> _processScannedData(
    String qrKey, {
    double? balanceAmountPaid,
    String? collectorName,
    int? guestAttending,
  }) async {
    try {
      print('📱 Processing QR Key: $qrKey');
      print('👥 Guest Attending: $guestAttending');

      final apiResponse = await AttendanceService.markArrival(
        token: widget.token,
        qrKey: qrKey,
        eventId: widget.eventId,
        userId: widget.userId,
        balanceAmountPaid: balanceAmountPaid,
        paymentCollectedBy: collectorName,
        guestAttending: guestAttending,
      );

      if (!mounted) return;

      print('📊 API Response: $apiResponse');

      final statusCode = apiResponse['statusCode'] ?? '';

      if (apiResponse['success'] && statusCode == '900') {
        _showSuccessDialog(apiResponse['data'], qrKey);
      } else if (statusCode == '903') {
        _showAlreadyScannedDialog(apiResponse['data'], qrKey);
      } else if (statusCode == '902') {
        setState(() => isProcessing = false);
        _showErrorDialog(apiResponse['message'] ?? 'Booking not found');
      } else if (statusCode == '901') {
        setState(() => isProcessing = false);
        _showErrorDialog(apiResponse['message'] ?? 'Invalid request');
      } else {
        setState(() => isProcessing = false);
        _showErrorDialog(apiResponse['message'] ?? 'Failed to process ticket');
      }
    } catch (e) {
      print('❌ Error processing ticket: $e');
      if (mounted) {
        setState(() => isProcessing = false);
        _showErrorDialog('Error: $e');
      }
    }
  }

  void _showSuccessDialog(Map<String, dynamic>? data, String qrKey) {
    print('🎉 Success Dialog Data: $data');

    String customerName =
        data?['customerName'] ??
        data?['booking']?['customerName'] ??
        data?['booking']?['CustomerName'] ??
        'Unknown';

    String? contactNo =
        data?['customerContactNo'] ?? data?['booking']?['customerContactNo'];

    String? voucherNo = data?['voucherNo'] ?? data?['booking']?['voucherNo'];

    String? eventName = data?['eventName'] ?? data?['booking']?['eventName'];

    var arrival = data?['arrival'] ?? data?['Arrival'] ?? {};
    String? balanceAmountPaid;
    String? paymentCollectedBy;
    String? guestAttending;

    if (arrival != null) {
      var paidAmount =
          arrival['balanceAmountPaid'] ?? arrival['BalanceAmountPaid'];
      if (paidAmount != null && paidAmount > 0) {
        balanceAmountPaid = '₹${paidAmount.toStringAsFixed(0)}';
      }
      paymentCollectedBy =
          arrival['paymentCollectedBy'] ?? arrival['PaymentCollectedBy'];

      var guests = arrival['guestAttending'] ?? arrival['GuestAttending'];
      if (guests != null) {
        guestAttending = guests.toString();
      }
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: MediaQuery.of(context).size.width * 0.05,
          vertical: 20,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: Colors.white,
        title: Row(
          children: [
            Container(
              padding: EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.check_circle, color: Colors.green, size: 32),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Entry Successful!',
                style: TextStyle(color: Color(0xFF69191E), fontSize: 20),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: double
              .maxFinite, // ✅ ADDED THIS - Makes dialog use full available width
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Event Name Container
              Container(
                width: double.infinity,
                padding: EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green, width: 1.5),
                ),
                child: Text(
                  eventName ?? widget.eventName,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.green[800],
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              SizedBox(height: 12),

              // Details Container
              Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildInfoRow('Name:', customerName),
                    if (contactNo != null && contactNo.isNotEmpty)
                      _buildInfoRow('Contact No:', contactNo),
                    if (voucherNo != null && voucherNo.isNotEmpty)
                      _buildInfoRow('Voucher Id:', voucherNo),
                    if (balanceAmountPaid != null)
                      _buildInfoRow('Amount Collected:', balanceAmountPaid),
                    if (paymentCollectedBy != null &&
                        paymentCollectedBy.isNotEmpty)
                      _buildInfoRow('Collected By:', paymentCollectedBy),
                    if (guestAttending != null)
                      _buildInfoRow('No.of Guests:', guestAttending),
                    Divider(height: 20),
                    Row(
                      children: [
                        Icon(
                          Icons.access_time,
                          size: 16,
                          color: Color(0xFF69191E),
                        ),
                        SizedBox(width: 6),
                        Text(
                          '${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year} - ${TimeOfDay.now().format(context)}',
                          style: TextStyle(
                            color: Color(0xFF69191E),
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pop(context, true);
            },
            child: Text('DONE', style: TextStyle(color: Color(0xFF69191E))),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              setState(() => isProcessing = false);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Color(0xFF69191E)),
            child: Text(
              'SCAN NEXT',
              style: TextStyle(color: Color(0xFFF1B845)),
            ),
          ),
        ],
      ),
    );
  }

  void _showAlreadyScannedDialog(Map<String, dynamic>? data, String qrKey) {
    print('⚠️ Already Scanned Dialog Data: $data');

    String message =
        data?['message'] ?? 'Attendance already marked for this booking';
    String? customerName =
        data?['customerName'] ?? data?['booking']?['customerName'];
    String? arrivedOn = data?['arrivedOn'] ?? data?['scannedAt'];

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: MediaQuery.of(context).size.width * 0.05,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: Colors.white,
        title: Row(
          children: [
            Container(
              padding: EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.warning_amber_rounded,
                color: Colors.orange,
                size: 32,
              ),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Already Scanned',
                style: TextStyle(color: Colors.orange, fontSize: 20),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.06),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message,
                    style: TextStyle(fontSize: 15, color: Colors.grey[800]),
                  ),
                  SizedBox(height: 12),
                  if (customerName != null)
                    _buildInfoRow('Customer:', customerName),
                  if (arrivedOn != null)
                    _buildInfoRow('Arrived:', _formatDateTime(arrivedOn)),
                ],
              ),
            ),
            SizedBox(height: 10),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pop(context, false);
            },
            child: Text('GO BACK', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              setState(() => isProcessing = false);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            child: Text('SCAN NEXT', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.error, color: Colors.red, size: 32),
            SizedBox(width: 10),
            Text('Error', style: TextStyle(color: Color(0xFF69191E))),
          ],
        ),
        content: Text(message, style: TextStyle(fontSize: 16)),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pop(context);
            },
            child: Text('GO BACK', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              setState(() => isProcessing = false);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Color(0xFF69191E)),
            child: Text(
              'TRY AGAIN',
              style: TextStyle(color: Color(0xFFF1B845)),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(String timestamp) {
    try {
      final dateTime = DateTime.parse(timestamp);
      final time = TimeOfDay.fromDateTime(dateTime);
      return '${dateTime.day}/${dateTime.month}/${dateTime.year} - ${time.format(context)}';
    } catch (e) {
      return timestamp;
    }
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Color(0xFF69191E),
              ),
            ),
          ),
          Expanded(
            child: Text(value, style: TextStyle(color: Colors.grey[700])),
          ),
        ],
      ),
    );
  }

  void _toggleFlash() async {
    if (_isControllerInitialized) {
      await controller.toggleTorch();
      setState(() => isFlashOn = !isFlashOn);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scanBoxSize = 280.0;

    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            if (_isControllerInitialized)
              MobileScanner(
                controller: controller,
                onDetect: _handleScannedData,
                fit: BoxFit.cover,
              )
            else
              Container(
                color: Colors.black,
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(color: Color(0xFFF1B845)),
                      SizedBox(height: 20),
                      Text(
                        'Initializing Camera...',
                        style: TextStyle(color: Colors.white, fontSize: 16),
                      ),
                    ],
                  ),
                ),
              ),

            if (_isControllerInitialized) _buildScannerOverlay(scanBoxSize),

            _buildTopBar(),

            Positioned(
              bottom: 90,
              left: 0,
              right: 0,
              child: Column(
                children: [
                  Text(
                    'Position QR code within frame',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Scan will happen automatically',
                    style: TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),

            if (isProcessing)
              Container(
                color: Colors.black.withOpacity(0.7),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(color: Color(0xFFF1B845)),
                      SizedBox(height: 16),
                      Text(
                        'Validating ticket...',
                        style: TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildScannerOverlay(double scanBoxSize) {
    return Stack(
      children: [
        Positioned.fill(
          child: Container(color: Colors.black.withOpacity(0.65)),
        ),
        Center(
          child: Container(
            width: scanBoxSize,
            height: scanBoxSize,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Color(0xFFF1B845), width: 3.0),
            ),
            child: Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Container(color: Colors.transparent),
                ),
                AnimatedBuilder(
                  animation: _glowController,
                  builder: (context, child) {
                    return Positioned(
                      top: (_glowController.value * scanBoxSize),
                      left: 0,
                      right: 0,
                      child: Container(
                        height: 2,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.transparent,
                              Color(0xFFF1B845),
                              Colors.transparent,
                            ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Color(0xFFF1B845).withOpacity(0.6),
                              blurRadius: 4,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                CustomPaint(
                  painter: _ScannerCornerPainter(),
                  size: Size(scanBoxSize, scanBoxSize),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTopBar() {
    return SafeArea(
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.black.withOpacity(0.65), Colors.transparent],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Row(
          children: [
            Container(
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: IconButton(
                onPressed: _goBack,
                icon: Icon(Icons.arrow_back, color: Colors.white),
              ),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Scan Ticket',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    widget.eventName,
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: isFlashOn
                    ? Color(0xFFF1B845).withOpacity(0.28)
                    : Colors.white.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: IconButton(
                onPressed: _toggleFlash,
                icon: Icon(
                  isFlashOn ? Icons.flash_on : Icons.flash_off,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScannerCornerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cornerLength = 30.0;
    final cornerWidth = 5.0;
    final cornerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = cornerWidth
      ..strokeCap = StrokeCap.round
      ..color = Color(0xFFF1B845);

    canvas.drawLine(Offset(0, cornerLength), Offset(0, 0), cornerPaint);
    canvas.drawLine(Offset(0, 0), Offset(cornerLength, 0), cornerPaint);

    canvas.drawLine(
      Offset(size.width - cornerLength, 0),
      Offset(size.width, 0),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(size.width, 0),
      Offset(size.width, cornerLength),
      cornerPaint,
    );

    canvas.drawLine(
      Offset(0, size.height - cornerLength),
      Offset(0, size.height),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(0, size.height),
      Offset(cornerLength, size.height),
      cornerPaint,
    );

    canvas.drawLine(
      Offset(size.width - cornerLength, size.height),
      Offset(size.width, size.height),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(size.width, size.height - cornerLength),
      Offset(size.width, size.height),
      cornerPaint,
    );
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => false;
}

import 'dart:convert';
import 'package:http/http.dart' as http;

class AttendanceService {
  static const String baseUrl = 'https://api.events.verfigo.com/api/Attendance';

  /// Fetch event information and check for duplicate QR key
  /// ✅ NEW: This replaces getBookingForPayment with better logic
  static Future<Map<String, dynamic>> checkQRKeyAndEventInfo({
    required String token,
    required String qrKey,
    required String eventId,
  }) async {
    try {
      print('🔍 Checking QR Key and Event Info - QR: $qrKey, Event: $eventId');

      final encodedQRKey = Uri.encodeComponent(qrKey);
      // ✅ CORRECTED: Use the proper endpoint with qrKey parameter
      final url = Uri.parse('$baseUrl/bookings/$eventId?qrKey=$encodedQRKey');

      print('🔗 API URL: $url');

      final response = await http.get(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      print('📊 Response Status: ${response.statusCode}');
      print('📦 Response Body: ${response.body}');

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        // Check status code from API
        final statusCode = data['StatusCode'] ?? data['statusCode'] ?? '';
        final message = data['message'] ?? data['Message'] ?? '';

        print('🔍 Status Code: $statusCode');
        print('🔍 Message: $message');

        // Handle different status codes
        if (statusCode == '902') {
          // Event not found
          return {
            'success': false,
            'statusCode': '902',
            'message': message.isNotEmpty ? message : 'Event not found',
            'data': null,
          };
        } else if (statusCode == '901') {
          // Invalid request
          return {
            'success': false,
            'statusCode': '901',
            'message': message.isNotEmpty ? message : 'Invalid request',
            'data': null,
          };
        }

        // Check for duplicate
        var duplicateCheck = data['DuplicateCheck'] ?? data['duplicateCheck'];

        if (duplicateCheck != null && duplicateCheck is Map) {
          String dupStatusCode =
              duplicateCheck['StatusCode'] ??
              duplicateCheck['statusCode'] ??
              '';

          if (dupStatusCode == '903') {
            // Duplicate found
            print('⚠️ Duplicate QR Key detected');

            return {
              'success': false,
              'statusCode': '903',
              'isDuplicate': true,
              'message':
                  duplicateCheck['StatusMessage'] ?? 'QR code already scanned',
              'data': {
                'bookingId':
                    duplicateCheck['BookingId'] ?? duplicateCheck['bookingId'],
                'eventId':
                    duplicateCheck['EventId'] ?? duplicateCheck['eventId'],
                'alreadyMarkedOn':
                    duplicateCheck['AlreadyMarkedOn'] ??
                    duplicateCheck['alreadyMarkedOn'],
              },
            };
          }
        }

        // Extract event info
        var eventInfo = data['eventInfo'] ?? data['EventInfo'] ?? {};

        if (eventInfo.isEmpty) {
          return {
            'success': false,
            'statusCode': '901',
            'message': 'Event information not found',
            'data': null,
          };
        }

        print('✅ Event Info Loaded: $eventInfo');

        String eventType =
            eventInfo['EventType'] ?? eventInfo['eventType'] ?? 'Free';
        String seatProvision =
            eventInfo['SeatProvision'] ?? eventInfo['seatProvision'] ?? '';

        bool isPaidEvent = eventType.toLowerCase() == 'paid';

        print('💰 Event Type: $eventType | Is Paid: $isPaidEvent');
        print('🪑 Seat Provision: $seatProvision');

        // Determine guest allowed based on seat provision
        int guestAllowed = 1;

        if (seatProvision == 'Table Number Wise') {
          // Use PAX for table-wise
          var pax = eventInfo['PAX'] ?? eventInfo['pax'];
          if (pax != null) {
            guestAllowed = int.tryParse(pax.toString()) ?? 1;
          }
        } else {
          // Use NoOfGuestAllowed for seat-wise or unlimited
          var noOfGuests =
              eventInfo['NoOfGuestAllowed'] ?? eventInfo['noOfGuestAllowed'];
          if (noOfGuests != null) {
            guestAllowed = int.tryParse(noOfGuests.toString()) ?? 1;
          }
        }

        print('👥 Guests Allowed: $guestAllowed');

        return {
          'success': true,
          'statusCode': '900',
          'isPaidEvent': isPaidEvent,
          'isDuplicate': false,
          'data': {
            'eventInfo': eventInfo,
            'eventType': eventType,
            'seatProvision': seatProvision,
            'guestAllowed': guestAllowed,
            'ticketAmount':
                eventInfo['TicketAmount'] ?? eventInfo['ticketAmount'] ?? 0,
            'tableCharge': eventInfo['TableCharge'] ?? eventInfo['tableCharge'],
            'tableNo': eventInfo['TableNo'] ?? eventInfo['tableNo'],
            'pax': eventInfo['PAX'] ?? eventInfo['pax'],
            'noOfGuestAllowed':
                eventInfo['NoOfGuestAllowed'] ?? eventInfo['noOfGuestAllowed'],
          },
          'message': 'Event information fetched successfully',
        };
      } else if (response.statusCode == 404) {
        return {
          'success': false,
          'statusCode': '902',
          'message': 'Event not found',
          'data': null,
        };
      } else {
        return {
          'success': false,
          'statusCode': '901',
          'message': 'Failed to fetch event info: ${response.statusCode}',
          'data': null,
        };
      }
    } catch (e) {
      print('❌ Error in checkQRKeyAndEventInfo: $e');
      return {
        'success': false,
        'statusCode': '901',
        'message': 'Error checking QR key: $e',
        'data': null,
      };
    }
  }

  // /// Fetch specific booking details by QR key for payment dialog
  // /// ✅ UPDATED: Now properly uses GetBookingByQRKey endpoint
  // static Future<Map<String, dynamic>> getBookingForPayment({
  //   required String token,
  //   required String qrKey,
  // }) async {
  //   try {
  //     print('💰 Fetching booking for payment - QR: $qrKey');
  //
  //     final encodedQRKey = Uri.encodeComponent(qrKey);
  //     final url = Uri.parse('$baseUrl/GetBookingByQRKey?qrKey=$encodedQRKey');
  //
  //     print('🔗 API URL: $url');
  //
  //     final response = await http.get(
  //       url,
  //       headers: {
  //         'Content-Type': 'application/json',
  //         'Authorization': 'Bearer $token',
  //       },
  //     );
  //
  //     print('📊 Response Status: ${response.statusCode}');
  //     print('📦 Response Body: ${response.body}');
  //
  //     if (response.statusCode == 400) {
  //       return {
  //         'success': false,
  //         'statusCode': '901',
  //         'message': 'Invalid QR Key',
  //         'data': null,
  //       };
  //     }
  //
  //     if (response.statusCode == 404) {
  //       return {
  //         'success': false,
  //         'statusCode': '902',
  //         'message': 'No booking found for this QR code',
  //         'data': null,
  //       };
  //     }
  //
  //     if (response.statusCode == 200) {
  //       final data = json.decode(response.body);
  //
  //       print('🔍 Full API Response: $data');
  //       print('🔍 Response keys: ${data.keys.toList()}');
  //
  //       // ✅ Extract booking object
  //       final booking = data['booking'] ?? {};
  //       print('📦 Booking object: $booking');
  //
  //       // ✅ Check if already marked
  //       bool alreadyMarked =
  //           booking['AlreadyMarked'] ?? booking['alreadyMarked'] ?? false;
  //       print('🔍 Already Marked: $alreadyMarked');
  //
  //       // ✅ Extract customer details
  //       String customerName =
  //           booking['CustomerName'] ??
  //           booking['customerName'] ??
  //           'Unknown Customer';
  //
  //       // ✅ Extract balance amount
  //       double balanceAmount = 0.0;
  //       var balanceValue =
  //           booking['BalancedAmount'] ?? booking['balancedAmount'] ?? 0;
  //
  //       if (balanceValue is String) {
  //         balanceAmount = double.tryParse(balanceValue) ?? 0.0;
  //       } else if (balanceValue is num) {
  //         balanceAmount = balanceValue.toDouble();
  //       }
  //
  //       // ✅ Extract advance amount
  //       double advanceAmount = 0.0;
  //       var adv = booking['AdvanceAmount'] ?? booking['advanceAmount'] ?? 0;
  //       if (adv is String) {
  //         advanceAmount = double.tryParse(adv) ?? 0.0;
  //       } else if (adv is num) {
  //         advanceAmount = adv.toDouble();
  //       }
  //
  //       // ✅ Extract ticket amount OR table charge
  //       double ticketAmount = 0.0;
  //       var tkt = booking['TicketAmount'] ?? booking['ticketAmount'];
  //       var tableChg = booking['TableCharge'] ?? booking['tableCharge'];
  //
  //       // Priority: Use ticketAmount if available, otherwise use tableCharge
  //       var amountValue = tkt ?? tableChg ?? 0;
  //
  //       if (amountValue is String) {
  //         ticketAmount = double.tryParse(amountValue) ?? 0.0;
  //       } else if (amountValue is num) {
  //         ticketAmount = amountValue.toDouble();
  //       }
  //
  //       print(
  //         '✅ Extracted - Customer: "$customerName", Balance: ₹$balanceAmount, Total Amount: ₹$ticketAmount',
  //       );
  //
  //       // ✅ Extract arrival info
  //       var arrivalInfo = booking['ArrivalInfo'] ?? booking['arrivalInfo'];
  //       var arrivedOn = arrivalInfo?['ArrivedOn'] ?? arrivalInfo?['arrivedOn'];
  //       var paymentCollectedBy =
  //           arrivalInfo?['PaymentCollectedBy'] ??
  //           arrivalInfo?['paymentCollectedBy'];
  //       var balanceAmountPaid =
  //           arrivalInfo?['BalanceAmountPaid'] ??
  //           arrivalInfo?['balanceAmountPaid'];
  //
  //       print('🔍 ArrivalInfo: $arrivalInfo');
  //       print('🔍 ArrivedOn: $arrivedOn');
  //
  //       return {
  //         'success': true,
  //         'statusCode': alreadyMarked ? '903' : '900',
  //         'data': {
  //           'customerName': customerName,
  //           'balanceAmount': balanceAmount,
  //           'customerContactNo':
  //               booking['CustomerContactNo'] ??
  //               booking['customerContactNo'] ??
  //               '',
  //           'voucherNo': booking['VoucherNo'] ?? booking['voucherNo'] ?? '',
  //           'advanceAmount': advanceAmount,
  //           'ticketAmount': ticketAmount,
  //           'eventName': booking['EventName'] ?? booking['eventName'] ?? '',
  //           'alreadyMarked': alreadyMarked,
  //           'arrivedOn': arrivedOn,
  //           'arrivalInfo': arrivalInfo,
  //           'paymentCollectedBy': paymentCollectedBy,
  //           'balanceAmountPaid': balanceAmountPaid,
  //         },
  //         'message': 'Booking details fetched successfully',
  //       };
  //     } else {
  //       return {
  //         'success': false,
  //         'statusCode': '901',
  //         'message': 'Failed to fetch booking details: ${response.statusCode}',
  //         'data': null,
  //       };
  //     }
  //   } catch (e) {
  //     print('❌ Error in getBookingForPayment: $e');
  //     return {
  //       'success': false,
  //       'message': 'Error fetching booking details: $e',
  //       'data': null,
  //     };
  //   }
  // }
  //
  //

  /// Fetch specific booking details by QR key for payment dialog
  /// ✅ FIXED: Properly includes tableCharge from event info
  static Future<Map<String, dynamic>> getBookingForPayment({
    required String token,
    required String qrKey,
  }) async {
    try {
      print('💰 Fetching booking for payment - QR: $qrKey');

      final encodedQRKey = Uri.encodeComponent(qrKey);
      final url = Uri.parse('$baseUrl/GetBookingByQRKey?qrKey=$encodedQRKey');

      print('🔗 API URL: $url');

      final response = await http.get(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      print('📊 Response Status: ${response.statusCode}');
      print('📦 Response Body: ${response.body}');

      if (response.statusCode == 400) {
        return {
          'success': false,
          'statusCode': '901',
          'message': 'Invalid QR Key',
          'data': null,
        };
      }

      if (response.statusCode == 404) {
        return {
          'success': false,
          'statusCode': '902',
          'message': 'No booking found for this QR code',
          'data': null,
        };
      }

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        print('🔍 Full API Response: $data');
        print('🔍 Response keys: ${data.keys.toList()}');

        // ✅ Extract booking object
        final booking = data['booking'] ?? {};
        print('📦 Booking object: $booking');

        // ✅ Check if already marked
        bool alreadyMarked =
            booking['AlreadyMarked'] ?? booking['alreadyMarked'] ?? false;
        print('🔍 Already Marked: $alreadyMarked');

        // ✅ Extract customer details
        String customerName =
            booking['CustomerName'] ??
            booking['customerName'] ??
            'Unknown Customer';

        // ✅ Extract balance amount
        double balanceAmount = 0.0;
        var balanceValue =
            booking['BalancedAmount'] ?? booking['balancedAmount'] ?? 0;

        if (balanceValue is String) {
          balanceAmount = double.tryParse(balanceValue) ?? 0.0;
        } else if (balanceValue is num) {
          balanceAmount = balanceValue.toDouble();
        }

        // ✅ Extract advance amount
        double advanceAmount = 0.0;
        var adv = booking['AdvanceAmount'] ?? booking['advanceAmount'] ?? 0;
        if (adv is String) {
          advanceAmount = double.tryParse(adv) ?? 0.0;
        } else if (adv is num) {
          advanceAmount = adv.toDouble();
        }

        // ✅ FIXED: Extract ticket amount OR table charge from booking
        double ticketAmount = 0.0;
        var tkt = booking['TicketAmount'] ?? booking['ticketAmount'];
        var tableChg = booking['TableCharge'] ?? booking['tableCharge'];

        // Priority: Use ticketAmount if available, otherwise use tableCharge
        var amountValue = tkt ?? tableChg ?? 0;

        if (amountValue is String) {
          ticketAmount = double.tryParse(amountValue) ?? 0.0;
        } else if (amountValue is num) {
          ticketAmount = amountValue.toDouble();
        }

        print(
          '✅ Extracted - Customer: "$customerName", Balance: ₹$balanceAmount, Ticket/Table Amount: ₹$ticketAmount',
        );

        // ✅ Extract arrival info
        var arrivalInfo = booking['ArrivalInfo'] ?? booking['arrivalInfo'];
        var arrivedOn = arrivalInfo?['ArrivedOn'] ?? arrivalInfo?['arrivedOn'];
        var paymentCollectedBy =
            arrivalInfo?['PaymentCollectedBy'] ??
            arrivalInfo?['paymentCollectedBy'];
        var balanceAmountPaid =
            arrivalInfo?['BalanceAmountPaid'] ??
            arrivalInfo?['balanceAmountPaid'];

        print('🔍 ArrivalInfo: $arrivalInfo');
        print('🔍 ArrivedOn: $arrivedOn');

        // ✅ Return booking data including tableCharge and ticketAmount
        return {
          'success': true,
          'statusCode': alreadyMarked ? '903' : '900',
          'data': {
            'customerName': customerName,
            'balanceAmount': balanceAmount,
            'customerContactNo':
                booking['CustomerContactNo'] ??
                booking['customerContactNo'] ??
                '',
            'voucherNo': booking['VoucherNo'] ?? booking['voucherNo'] ?? '',
            'advanceAmount': advanceAmount,
            'ticketAmount':
                ticketAmount, // ✅ This could be either ticket or table charge
            'tableCharge': tableChg ?? 0.0, // ✅ Explicitly include table charge
            'eventName': booking['EventName'] ?? booking['eventName'] ?? '',
            'alreadyMarked': alreadyMarked,
            'arrivedOn': arrivedOn,
            'arrivalInfo': arrivalInfo,
            'paymentCollectedBy': paymentCollectedBy,
            'balanceAmountPaid': balanceAmountPaid,
          },
          'message': 'Booking details fetched successfully',
        };
      } else {
        return {
          'success': false,
          'statusCode': '901',
          'message': 'Failed to fetch booking details: ${response.statusCode}',
          'data': null,
        };
      }
    } catch (e) {
      print('❌ Error in getBookingForPayment: $e');
      return {
        'success': false,
        'message': 'Error fetching booking details: $e',
        'data': null,
      };
    }
  }

  // Mark arrival when QR code is scanned
  static Future<Map<String, dynamic>> markArrival({
    required String token,
    required String qrKey,
    required String eventId,
    required String userId,
    double? balanceAmountPaid,
    String? paymentCollectedBy,
    int? guestAttending,
  }) async {
    try {
      print('🎫 Marking arrival - QRKey: $qrKey, EventId: $eventId');
      print('👥 Guest Attending: ${guestAttending ?? 1}');

      // ✅ Try endpoint WITHOUT eventId in path first (based on backend code)
      final url = Uri.parse('$baseUrl/MarkArrival');
      print('🔗 Full URL: $url');

      final Map<String, dynamic> requestBody = {
        'QRKey': qrKey,
        'UserId': int.parse(userId),
        'BalanceAmountPaid': balanceAmountPaid ?? 0,
        'PaymentCollectedBy': paymentCollectedBy ?? '',
        'GuestAttending': guestAttending ?? 1,
      };

      final body = json.encode(requestBody);

      print('📤 POST Request to: $url');
      print('📤 Request body: $body');

      print('📤 POST Request to: $url');
      print('📤 Request body: $body');

      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: body,
      );

      print('📊 HTTP Response Status: ${response.statusCode}');
      print('📦 Response Body: ${response.body}');

      // ✅ Handle 404 specifically
      if (response.statusCode == 404) {
        return {
          'success': false,
          'status': 404,
          'statusCode': '902',
          'message': 'Endpoint not found. Please check API configuration.',
          'data': null,
        };
      }

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        final statusCode = data['StatusCode'] ?? data['statusCode'] ?? '';
        final message = data['message'] ?? data['Message'] ?? '';

        print('🔍 Custom StatusCode: $statusCode');
        print('🔍 Message: $message');

        switch (statusCode) {
          case '900': // SUCCESS
            var eventInfo = data['eventInfo'] ?? {};
            var bookingData = data['booking'] ?? {};
            var arrivalData = data['arrival'] ?? {};

            print('✅ SUCCESS - Booking Data: $bookingData');
            print('✅ SUCCESS - Arrival Data: $arrivalData');

            return {
              'success': true,
              'status': 900,
              'statusCode': '900',
              'data': {
                'customerName':
                    bookingData['customerName'] ??
                    bookingData['CustomerName'] ??
                    'Unknown',
                'customerContactNo':
                    bookingData['customerContactNo'] ??
                    bookingData['CustomerContactNo'] ??
                    '',
                'eventName':
                    bookingData['eventName'] ?? bookingData['EventName'] ?? '',
                'voucherNo':
                    bookingData['voucherNo'] ?? bookingData['VoucherNo'] ?? '',
                'referencedBy':
                    bookingData['referencedBy'] ??
                    bookingData['ReferencedBy'] ??
                    '',
                'advanceAmount':
                    bookingData['advanceAmount'] ??
                    bookingData['AdvanceAmount'] ??
                    0,
                'balancedAmount':
                    bookingData['balancedAmount'] ??
                    bookingData['BalancedAmount'] ??
                    0,
                'ticketAmount':
                    bookingData['ticketAmount'] ??
                    bookingData['TicketAmount'] ??
                    0,
                'bookingId': bookingData['id'] ?? bookingData['Id'] ?? 0,
                'eventId':
                    bookingData['eventId'] ?? bookingData['EventId'] ?? 0,
                'arrivedOn':
                    arrivalData['arrivedOn'] ??
                    arrivalData['ArrivedOn'] ??
                    DateTime.now().toIso8601String(),
                'balanceAmountPaid':
                    arrivalData['balanceAmountPaid'] ??
                    arrivalData['BalanceAmountPaid'] ??
                    0,
                'paymentCollectedBy':
                    arrivalData['paymentCollectedBy'] ??
                    arrivalData['PaymentCollectedBy'] ??
                    '',
                'guestAttending':
                    arrivalData['guestAttending'] ??
                    arrivalData['GuestAttending'] ??
                    1,
                'ticketCode': qrKey,
                'timestamp':
                    arrivalData['arrivedOn'] ??
                    arrivalData['ArrivedOn'] ??
                    DateTime.now().toIso8601String(),
                'eventInfo': eventInfo,
                'arrival': arrivalData,
                'booking': bookingData,
              },
              'message': message.isNotEmpty
                  ? message
                  : 'Arrival marked successfully',
            };

          case '903': // DUPLICATE FOUND
            var bookingData = data['Booking'] ?? data['booking'] ?? {};

            print('⚠️ DUPLICATE - Booking Data: $bookingData');

            return {
              'success': false,
              'status': 903,
              'statusCode': '903',
              'already_scanned': true,
              'message': message.isNotEmpty
                  ? message
                  : 'Attendance already marked',
              'data': {
                'message': message,
                'customerName':
                    bookingData['customerName'] ??
                    bookingData['CustomerName'] ??
                    'Unknown',
                'customerContactNo':
                    bookingData['customerContactNo'] ??
                    bookingData['CustomerContactNo'] ??
                    '',
                'voucherNo':
                    bookingData['voucherNo'] ?? bookingData['VoucherNo'] ?? '',
                'eventName':
                    bookingData['eventName'] ?? bookingData['EventName'] ?? '',
                'bookingId': bookingData['id'] ?? bookingData['Id'] ?? 0,
                'scannedAt':
                    bookingData['arrivedOn'] ?? bookingData['ArrivedOn'] ?? '',
                'arrivedOn':
                    bookingData['arrivedOn'] ?? bookingData['ArrivedOn'] ?? '',
                'booking': bookingData,
              },
            };

          case '902': // NOT FOUND
            return {
              'success': false,
              'status': 902,
              'statusCode': '902',
              'message': message.isNotEmpty ? message : 'Booking not found',
              'data': null,
            };

          case '901': // INVALID
            return {
              'success': false,
              'status': 901,
              'statusCode': '901',
              'message': message.isNotEmpty ? message : 'Invalid request',
              'data': data['Data'],
            };

          default: // UNKNOWN STATUS CODE
            return {
              'success': false,
              'status': 999,
              'statusCode': statusCode,
              'message': message.isNotEmpty
                  ? message
                  : 'Unknown response from server',
              'data': data['Data'],
            };
        }
      } else {
        return {
          'success': false,
          'status': response.statusCode,
          'statusCode': '901',
          'message': 'HTTP Error: ${response.statusCode}',
          'data': null,
        };
      }
    } catch (e) {
      print('❌ Error in markArrival: $e');
      return {
        'success': false,
        'status': 500,
        'statusCode': '901',
        'message': 'Network error: $e',
        'data': null,
      };
    }
  }

  /// Fetch all bookings for an event
  static Future<Map<String, dynamic>> getBookings(
    String eventId,
    String token,
  ) async {
    try {
      print('📡 Fetching bookings for event: $eventId');
      final url = Uri.parse('$baseUrl/bookings/$eventId');

      final response = await http.get(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      print('📊 Response Status: ${response.statusCode}');
      print('📦 Response Body: ${response.body}');

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        // Check status code from API
        final statusCode = data['StatusCode'] ?? data['statusCode'] ?? '';
        print('🔍 Status Code from API: $statusCode');

        // Handle different status codes
        if (statusCode == '902') {
          return {
            'success': false,
            'statusCode': '902',
            'message': data['message'] ?? data['Message'] ?? 'Event not found',
            'data': null,
          };
        } else if (statusCode == '901') {
          return {
            'success': false,
            'statusCode': '901',
            'message': data['Error'] ?? 'Invalid request',
            'data': null,
          };
        }

        // Status code 900 or empty means success
        // Extract arrivals with GuestAttending field
        if (data.containsKey('arrivals') && data['arrivals'] is List) {
          List<dynamic> arrivals = data['arrivals'];

          print('👥 Processing ${arrivals.length} arrivals');

          // Ensure each arrival has GuestAttending field
          for (var arrival in arrivals) {
            if (!arrival.containsKey('GuestAttending') &&
                !arrival.containsKey('guestAttending')) {
              print('⚠️ Missing GuestAttending in arrival: ${arrival['Id']}');
              arrival['guestAttending'] = 1; // Default to 1
            } else {
              print(
                '✅ Arrival ${arrival['Id'] ?? 'N/A'} has ${arrival['GuestAttending'] ?? arrival['guestAttending']} guests',
              );
            }
          }
        }

        return {'success': true, 'statusCode': '900', 'data': data};
      } else if (response.statusCode == 404) {
        return {
          'success': false,
          'statusCode': '902',
          'message': 'Event not found',
          'data': null,
        };
      } else {
        return {
          'success': false,
          'statusCode': '901',
          'message': 'Failed to fetch bookings: ${response.statusCode}',
          'data': null,
        };
      }
    } catch (e) {
      print('❌ Error in getBookings: $e');
      return {
        'success': false,
        'statusCode': '901',
        'message': 'Error fetching bookings: $e',
        'data': null,
      };
    }
  }

  /// Fetch payment collectors based on search query
  static Future<List<String>> getPaymentCollectors({
    required String token,
    required String query,
  }) async {
    try {
      if (query.isEmpty) {
        return [];
      }

      print('🔍 Fetching payment collectors for query: $query');

      final encodedQuery = Uri.encodeComponent(query);
      final url = Uri.parse(
        'https://api.events.verfigo.com/api/AutoSuggest/PaymentCollectors?search=$encodedQuery',
      );

      print('🔗 API URL: $url');

      final response = await http.get(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      print('📊 Response Status: ${response.statusCode}');
      print('📦 Response Body: ${response.body}');

      if (response.statusCode == 200) {
        // Parse the response as a list of strings
        final List<dynamic> data = json.decode(response.body);
        final collectors = data.cast<String>().toList();

        print('✅ Found ${collectors.length} collectors');
        return collectors;
      } else {
        print('⚠️ Failed to fetch collectors: ${response.statusCode}');
        return [];
      }
    } catch (e) {
      print('❌ Error in getPaymentCollectors: $e');
      return [];
    }
  }

  /// Helper method to validate if a string is a valid GUID
  static bool isValidGuid(String value) {
    final guidPattern = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    );
    return guidPattern.hasMatch(value);
  }
}

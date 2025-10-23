import 'package:flutter/material.dart';
import 'package:ticket_scanning/Screens/Attendance_Screen.dart';
import 'package:ticket_scanning/Service/signalr_service.dart';
import '../Service/events_service.dart';
import '../Model/Event.dart';

class EventSelectionPopup extends StatefulWidget {
  final String token;
  final String userId;
  final String username;

  EventSelectionPopup({
    required this.token,
    required this.userId,
    required this.username,
  });

  @override
  _EventSelectionPopupState createState() => _EventSelectionPopupState();
}

class _EventSelectionPopupState extends State<EventSelectionPopup> {
  final _eventsService = EventsService();
  String? selectedEventId;
  String? selectedEventName;
  bool isLoading = true;
  List<Event> events = [];
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    _fetchEvents();
  }

  Future<void> _fetchEvents() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    Map<String, dynamic> result = await _eventsService.getCurrentEvents(
      widget.token,
    );

    if (result['success']) {
      List<Event> fetchedEvents = result['data'] as List<Event>;

      setState(() {
        events = fetchedEvents;
        isLoading = false;
      });

      print('✅ Loaded ${events.length} events');

      // Auto-select if only one event exists
      if (events.length == 1) {
        setState(() {
          selectedEventId = events[0].id.toString();
          selectedEventName = events[0].name;
        });
        print('🎯 Auto-selected single event: ${events[0].name}');
      }
    } else {
      setState(() {
        isLoading = false;
        errorMessage = result['message'];
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result['message'] ?? 'Failed to load events'),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 3),
        ),
      );
    }
  }

  void _autoNavigateToSingleEvent(Event event) {
    // Small delay to ensure smooth transition
    Future.delayed(Duration(milliseconds: 300), () {
      if (mounted) {
        final signalRService = SignalRService();
        Navigator.of(context).pop();
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (context) => AttendanceScreen(
              eventId: event.id.toString(),
              eventName: event.name,
              token: widget.token,
              userId: widget.userId,
              signalRService: signalRService,
            ),
          ),
        );
      }
    });
  }

  void _handleEventSelection() {
    if (selectedEventId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please select an event'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final signalRService = SignalRService();
    Navigator.of(context).pop();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (context) => AttendanceScreen(
          eventId: selectedEventId!,
          eventName: selectedEventName!,
          token: widget.token,
          userId: widget.userId,
          signalRService: signalRService,
        ),
      ),
    );
  }

  void _closePopup() {
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: EdgeInsets.symmetric(
        horizontal: screenWidth * 0.05,
        vertical: screenHeight * 0.05,
      ),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: screenHeight * 0.3,
            minWidth: screenWidth * 0.8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header with Close and Refresh in corners
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Color(0xFF69191e).withOpacity(0.05),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Close button - Left corner
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black12,
                              blurRadius: 4,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: IconButton(
                          onPressed: _closePopup,
                          icon: Icon(
                            Icons.close_rounded,
                            color: Color(0xFF69191e),
                            size: 18,
                          ),
                          padding: EdgeInsets.zero,
                          tooltip: 'Close',
                        ),
                      ),
                    ),

                    // Title - Center
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.event_rounded,
                          color: Color(0xFF69191e),
                          size: 28,
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Select Event',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF69191e),
                          ),
                        ),
                      ],
                    ),

                    // Refresh button - Right corner
                    Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black12,
                              blurRadius: 4,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: IconButton(
                          onPressed: isLoading ? null : _fetchEvents,
                          icon: isLoading
                              ? SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Color(0xFF69191e),
                                  ),
                                )
                              : Icon(
                                  Icons.refresh_rounded,
                                  color: Color(0xFF69191e),
                                  size: 18,
                                ),
                          padding: EdgeInsets.zero,
                          tooltip: 'Refresh events',
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Content Area
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Loading, Error, or Dropdown
                      if (isLoading)
                        Center(
                          child: Padding(
                            padding: EdgeInsets.all(30),
                            child: Column(
                              children: [
                                CircularProgressIndicator(
                                  color: Color(0xFF69191e),
                                  strokeWidth: 3,
                                ),
                                SizedBox(height: 12),
                                Text(
                                  'Loading events...',
                                  style: TextStyle(
                                    color: Colors.grey[600],
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else if (errorMessage != null)
                        Column(
                          children: [
                            Container(
                              padding: EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.red.withOpacity(0.05),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: Colors.red.withOpacity(0.2),
                                ),
                              ),
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.error_outline_rounded,
                                    color: Colors.red,
                                    size: 40,
                                  ),
                                  SizedBox(height: 10),
                                  Text(
                                    errorMessage!,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Colors.red,
                                      fontSize: 13,
                                    ),
                                  ),
                                  SizedBox(height: 12),
                                  ElevatedButton.icon(
                                    onPressed: _fetchEvents,
                                    icon: Icon(Icons.refresh_rounded, size: 16),
                                    label: Text('Try Again'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Color(0xFF69191e),
                                      foregroundColor: Colors.white,
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 10,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        )
                      else if (events.isEmpty)
                        Column(
                          children: [
                            Container(
                              padding: EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: Colors.grey.withOpacity(0.05),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.event_busy_rounded,
                                    color: Colors.grey,
                                    size: 40,
                                  ),
                                  SizedBox(height: 10),
                                  Text(
                                    'No Events Available',
                                    style: TextStyle(
                                      color: Colors.grey,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  SizedBox(height: 6),
                                  Text(
                                    'There are no active events at the moment.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Colors.grey[600],
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        )
                      else
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Event Dropdown
                            Container(
                              padding: EdgeInsets.symmetric(horizontal: 16),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                border: Border.all(
                                  color: Colors.grey.shade300,
                                  width: 1.5,
                                ),
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black12,
                                    blurRadius: 4,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  isExpanded: true,
                                  hint: Text(
                                    'Select an event...',
                                    style: TextStyle(
                                      color: Colors.grey[600],
                                      fontSize: 14,
                                    ),
                                  ),
                                  value: selectedEventId,
                                  icon: Icon(
                                    Icons.arrow_drop_down_rounded,
                                    color: Color(0xFF69191e),
                                  ),
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Colors.black87,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  items: events.map((event) {
                                    return DropdownMenuItem<String>(
                                      value: event.id.toString(),
                                      child: Padding(
                                        padding: EdgeInsets.symmetric(
                                          vertical: 6,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              event.name,
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 14,
                                              ),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            if (event.displayInfo.isNotEmpty)
                                              Padding(
                                                padding: EdgeInsets.only(
                                                  top: 2,
                                                ),
                                                child: Text(
                                                  event.displayInfo,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    color: Color(
                                                      0xFF69191E,
                                                    ).withOpacity(0.7),
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: (String? newValue) {
                                    setState(() {
                                      selectedEventId = newValue;
                                      selectedEventName = events
                                          .firstWhere(
                                            (event) =>
                                                event.id.toString() == newValue,
                                          )
                                          .name;
                                    });
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),

                      SizedBox(height: 16),

                      // Continue Button
                      if (!isLoading &&
                          events.isNotEmpty &&
                          errorMessage == null)
                        ElevatedButton(
                          onPressed: selectedEventId == null
                              ? null
                              : _handleEventSelection,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: selectedEventId == null
                                ? Colors.grey
                                : Color(0xFF69191E),
                            foregroundColor: Colors.white,
                            padding: EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            elevation: 2,
                            shadowColor: Color(0xFF69191E).withOpacity(0.3),
                          ),
                          child: Text(
                            'CONTINUE',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFf1b845),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

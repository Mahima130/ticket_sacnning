import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'Screens/Login_Screen.dart';
import 'Screens/Attendance_Screen.dart';
import 'Screens/QRScannerScreen.dart';
import 'Screens/EventSelectionPopup.dart';

void main() async {
  // ✅ Ensures all bindings are initialized before setting orientations
  WidgetsFlutterBinding.ensureInitialized();

  // ✅ Lock to portrait mode only
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  runApp(TicketScanningApp());
}

class TicketScanningApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ticket Scanning',
      theme: ThemeData(
        primaryColor: const Color(0xFF69191E),
        colorScheme: const ColorScheme.light(
          primary: Color(0xFF69191E),
          secondary: Color(0xFFF1B845),
        ),
        scaffoldBackgroundColor: Colors.white,
      ),

      // ✅ Starting screen
      home: LoginScreen(),

      // ✅ Route configuration
      onGenerateRoute: (RouteSettings settings) {
        switch (settings.name) {
          case '/login':
            return MaterialPageRoute(builder: (context) => LoginScreen());
          default:
            return null;
        }
      },
    );
  }
}

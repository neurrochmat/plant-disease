import 'package:flutter/material.dart';
import 'pages/home_page.dart';
import 'services/history_service.dart';
import 'services/tflite_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final TfliteService _tfliteService = TfliteService();
  final HistoryService _historyService = HistoryService();
  bool _initialized = false;
  String _loadingMessage = 'Menginisialisasi sistem...';

  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    try {
      setState(() => _loadingMessage = 'Memuat model AI deteksi tanaman...');
      await _tfliteService.loadModel();
      setState(() => _initialized = true);
    } catch (e) {
      setState(() => _loadingMessage = 'Gagal memuat model: $e');
    }
  }

  @override
  void dispose() {
    _tfliteService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PlantDoc AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF10B981),
          primary: const Color(0xFF10B981),
          secondary: const Color(0xFF0F3E22),
          surface: Colors.white,
          background: const Color(0xFFFAFAFA),
        ),
        fontFamily: 'Roboto',
      ),
      home: _initialized
          ? HomePage(
              tfliteService: _tfliteService,
              historyService: _historyService,
            )
          : Scaffold(
              backgroundColor: const Color(0xFF0F3E22),
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 40.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.12),
                          shape: BoxShape.circle,
                        ),
                        padding: const EdgeInsets.all(24),
                        child: const Icon(
                          Icons.spa_rounded,
                          color: Colors.white,
                          size: 64,
                        ),
                      ),
                      const SizedBox(height: 36),
                      const Text(
                        'PlantDoc AI',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Diagnosis Penyakit Tanaman Instan',
                        style: TextStyle(
                          color: const Color(0xFFD1FAE5),
                          fontSize: 14,
                          letterSpacing: 0.2,
                        ),
                      ),
                      const SizedBox(height: 48),
                      const SizedBox(
                        width: 40,
                        height: 40,
                        child: CircularProgressIndicator(
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          strokeWidth: 3,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        _loadingMessage,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: const Color(0xFFECFDF5),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

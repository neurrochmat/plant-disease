import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/history_service.dart';

class ResultPage extends StatelessWidget {
  final HistoryItem item;
  final HistoryService historyService;
  final VoidCallback onDeleted;

  const ResultPage({
    super.key,
    required this.item,
    required this.historyService,
    required this.onDeleted,
  });

  Map<String, dynamic> _getDiseaseDetails(String className) {
    switch (className) {
      case 'healthy':
        return {
          'title': 'Daun Sehat',
          'subtitle': 'Kondisi Tanaman Prima',
          'color': const Color(0xFF10B981),
          'icon': Icons.check_circle_rounded,
          'description': 'Tanaman Anda terlihat sehat dan tidak menunjukkan gejala penyakit karat (rust) atau kudis (scab) apel. Pertumbuhan daun tampak normal dan hijau subur.',
          'recommendations': [
            'Pertahankan penyiraman secara berkala di area akar tanaman (jangan merendam daun).',
            'Pastikan tanaman mendapat asupan sinar matahari minimal 6-8 jam per hari.',
            'Lakukan pembersihan gulma di sekitar batang secara rutin untuk mencegah sarang serangga.',
            'Lakukan pemupukan organik ringan setiap 1-2 bulan sekali untuk menyokong nutrisi.'
          ]
        };
      case 'rust':
        return {
          'title': 'Karat Apel',
          'subtitle': 'Terinfeksi Gymnosporangium',
          'color': const Color(0xFFF59E0B),
          'icon': Icons.warning_amber_rounded,
          'description': 'Daun terinfeksi jamur Karat Apel. Penyakit ini ditandai dengan bintik-bintik oranye cerah seperti karat besi di permukaan atas daun dan struktur seperti cangkir di bawah daun.',
          'recommendations': [
            'Pangkas segera dahan dan daun yang bergejala bintik karat untuk menghentikan spora.',
            'Singkirkan tanaman inang alternatif seperti pohon cedar/juniper liar dalam radius 1 km.',
            'Semprotkan fungisida organik berbahan sulfur atau tembaga di pagi hari.',
            'Hindari penyiraman overhead (menyiram dari atas daun) karena air mempercepat penyebaran spora.'
          ]
        };
      case 'scab':
        return {
          'title': 'Kudis Apel',
          'subtitle': 'Terinfeksi Venturia Inaequalis',
          'color': const Color(0xFFEF4444),
          'icon': Icons.cancel_outlined,
          'description': 'Daun menunjukkan gejala Kudis Apel. Penyakit jamur ini menghasilkan bercak cokelat zaitun hingga hitam beludru pada daun, membuat daun mengerut dan akhirnya rontok prematur.',
          'recommendations': [
            'Kumpulkan seluruh daun rontok di bawah pohon, lalu bakar atau buang jauh dari kebun.',
            'Lakukan pruning (pemangkasan dahan) agar sinar matahari menembus ke bagian dalam pohon.',
            'Gunakan semprotan fungisida sistemik (seperti Difenokonazol) sesuai instruksi pabrik.',
            'Lakukan pemupukan seimbang (terutama nitrogen) untuk merangsang tumbuhnya tunas daun baru yang sehat.'
          ]
        };
      case 'multiple_diseases':
        return {
          'title': 'Komplikasi Penyakit',
          'subtitle': 'Infeksi Karat & Kudis Bersamaan',
          'color': const Color(0xFF8B5CF6),
          'icon': Icons.error_outline_rounded,
          'description': 'Daun terinfeksi lebih dari satu jenis penyakit secara bersamaan (kombinasi karat dan kudis). Imunitas tanaman sedang melemah, membuat jamur patogen mudah berkembang biak secara agresif.',
          'recommendations': [
            'Isolasi pohon apel tersebut dan pangkas bagian yang terinfeksi paling parah.',
            'Aplikasikan fungisida berspektrum luas secara berkala (misalnya seminggu sekali) selama masa pemulihan.',
            'Berikan pupuk tambahan kaya nutrisi mikro dan asam amino untuk merangsang antibodi alami tanaman.',
            'Jaga kebersihan alat pemangkas dengan mendisinfeksinya menggunakan alkohol setelah dipakai.'
          ]
        };
      default:
        return {
          'title': className,
          'subtitle': 'Diagnosis Tidak Dikenal',
          'color': Colors.grey,
          'icon': Icons.help_outline_rounded,
          'description': 'Hasil klasifikasi model AI tidak dapat didefinisikan dalam profil penyakit standar.',
          'recommendations': ['Periksa kondisi tanaman secara manual.', 'Konsultasikan dengan ahli tanaman terdekat.']
        };
    }
  }

  String _getReadableLabel(String key) {
    switch (key) {
      case 'healthy':
        return 'Sehat';
      case 'rust':
        return 'Karat Apel (Rust)';
      case 'scab':
        return 'Kudis Apel (Scab)';
      case 'multiple_diseases':
        return 'Komplikasi';
      default:
        return key;
    }
  }

  @override
  Widget build(BuildContext context) {
    final details = _getDiseaseDetails(item.detectedClass);
    final themeColor = details['color'] as Color;

    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Color(0xFF1E293B)),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Hasil Diagnosis',
          style: TextStyle(
            color: Color(0xFF1E293B),
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Hapus Catatan'),
                  content: const Text('Apakah Anda yakin ingin menghapus hasil diagnosis ini?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Batal'),
                    ),
                    TextButton(
                      onPressed: () async {
                        await historyService.deleteRecord(item.id);
                        onDeleted();
                        if (context.mounted) {
                          Navigator.pop(context); // Close dialog
                          Navigator.pop(context); // Close result page
                        }
                      },
                      child: const Text(
                        'Hapus',
                        style: TextStyle(color: Colors.red),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image Preview Card
            Hero(
              tag: 'img_${item.id}',
              child: Container(
                height: 250,
                width: double.infinity,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.08),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    )
                  ],
                  image: DecorationImage(
                    image: FileImage(File(item.imagePath)),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Primary Diagnosis Card
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.grey.withOpacity(0.08)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.02),
                    blurRadius: 15,
                    offset: const Offset(0, 5),
                  )
                ],
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: themeColor.withOpacity(0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          details['icon'] as IconData,
                          color: themeColor,
                          size: 32,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              details['title'] as String,
                              style: TextStyle(
                                color: themeColor,
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              details['subtitle'] as String,
                              style: TextStyle(
                                color: Colors.grey[500],
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: themeColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          '${(item.confidence * 100).toStringAsFixed(1)}%',
                          style: TextStyle(
                            color: themeColor,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const Divider(),
                  const SizedBox(height: 12),
                  Text(
                    details['description'] as String,
                    style: TextStyle(
                      color: Colors.grey[700],
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Dipindai pada: ${DateFormat('dd MMMM yyyy, HH:mm').format(item.dateTime)}',
                      style: TextStyle(
                        color: Colors.grey[400],
                        fontSize: 11,
                      ),
                    ),
                  )
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Class Probabilities Breakdown Card
            const Text(
              'Analisis Akurasi Kelas',
              style: TextStyle(
                color: Color(0xFF1E293B),
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.grey.withOpacity(0.08)),
              ),
              child: Column(
                children: item.scores.entries.map((entry) {
                  final double val = entry.value;
                  final String key = entry.key;
                  final label = _getReadableLabel(key);
                  
                  // Use same colors as the badges
                  Color barColor;
                  switch (key) {
                    case 'healthy':
                      barColor = const Color(0xFF10B981);
                      break;
                    case 'rust':
                      barColor = const Color(0xFFF59E0B);
                      break;
                    case 'scab':
                      barColor = const Color(0xFFEF4444);
                      break;
                    case 'multiple_diseases':
                      barColor = const Color(0xFF8B5CF6);
                      break;
                    default:
                      barColor = Colors.grey;
                  }

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              label,
                              style: const TextStyle(
                                color: Color(0xFF1E293B),
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${(val * 100).toStringAsFixed(1)}%',
                              style: TextStyle(
                                color: Colors.grey[600],
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: LinearProgressIndicator(
                            value: val,
                            minHeight: 8,
                            backgroundColor: Colors.grey[100],
                            valueColor: AlwaysStoppedAnimation<Color>(barColor),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 24),

            // Recommendations Card
            const Text(
              'Rekomendasi Penanganan',
              style: TextStyle(
                color: Color(0xFF1E293B),
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.grey.withOpacity(0.08)),
              ),
              child: Column(
                children: (details['recommendations'] as List<String>).map((rec) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16.0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          margin: const EdgeInsets.only(top: 2),
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: themeColor.withOpacity(0.12),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.check_rounded,
                            color: themeColor,
                            size: 14,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            rec,
                            style: TextStyle(
                              color: Colors.grey[700],
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

class OpenScanScheduleButton extends StatelessWidget {
  static const buttonKey = Key('open-scan-schedule-button');

  final WidgetBuilder destinationBuilder;

  const OpenScanScheduleButton({super.key, required this.destinationBuilder});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        key: buttonKey,
        onPressed: () {
          Navigator.of(context)
              .push(MaterialPageRoute(builder: destinationBuilder));
        },
        icon: const Icon(Icons.document_scanner_outlined),
        label: const Text('Scan Jadwal dari Foto'),
      ),
    );
  }
}

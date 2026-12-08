import 'package:flutter/material.dart';

import '../services/citizen_location.dart';
import '../services/device_location.dart';

Future<bool> locateCitizen(
  BuildContext context,
  CitizenLocation location,
) async {
  if (location.locating) return false;
  final position = await location.locate();
  if (!context.mounted) return false;
  final issue = location.issue;
  if (issue == null) return position != null;
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Mi ubicación'),
      content: Text(issue.message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Entendido'),
        ),
        if (issue.action != LocationAction.retry)
          TextButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await openLocationSettings(issue.action);
            },
            child: const Text('Abrir Ajustes'),
          ),
      ],
    ),
  );
  return false;
}

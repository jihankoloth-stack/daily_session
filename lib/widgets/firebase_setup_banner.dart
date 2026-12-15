import 'package:flutter/material.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:provider/provider.dart';

class FirebaseSetupBanner extends StatelessWidget {
  const FirebaseSetupBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AppAuthProvider>();
    if (auth.isFirebaseReady) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF59E0B)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded, color: Color(0xFFB45309)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              auth.firebaseSetupError ??
                  'Firebase is not configured yet. Add google-services.json or run `flutterfire configure`.',
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF78350F),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

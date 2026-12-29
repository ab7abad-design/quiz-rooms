import 'package:flutter_embed_unity/flutter_embed_unity.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/tint_text.dart';

/// Hosts the Unity War scene inside the existing Quiz Rooms Flutter app.
class WarGameScreen extends StatelessWidget {
  const WarGameScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TintText('Quiz Rooms War'),
      ),
      body: SafeArea(
        child: EmbedUnity(
          onMessageFromUnity: (String message) {
            debugPrint('[Quiz Rooms War] Unity: $message');
          },
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'profiles/profile_store.dart';
import 'screens/chat_screen.dart';
import 'settings/settings_store.dart';
import 'state/chat_controller.dart';
import 'state/conversation_store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final settingsStore = SettingsStore();
  final conversation = ConversationStore();
  final profileStore = ProfileStore(settingsStore: settingsStore);
  await settingsStore.load();
  await conversation.load();
  await profileStore.load();

  final chatController = ChatController(
    settingsStore: settingsStore,
    conversation: conversation,
  );

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsStore>.value(value: settingsStore),
        ChangeNotifierProvider<ConversationStore>.value(value: conversation),
        ChangeNotifierProvider<ChatController>.value(value: chatController),
        ChangeNotifierProvider<ProfileStore>.value(value: profileStore),
      ],
      child: const JarvisApp(),
    ),
  );
}

class JarvisApp extends StatelessWidget {
  const JarvisApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'J.A.R.V.I.S.',
      debugShowCheckedModeBanner: false,
      theme: JarvisTheme.build(),
      home: const ChatScreen(),
    );
  }
}

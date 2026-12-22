import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'data/family_storage.dart';
import 'data/member_folders.dart';
import 'data/old_database.dart';
import 'family/family_screen.dart';
import 'family/family_store.dart';
import 'splash/splash_screen.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = MemberFolders(getApplicationDocumentsDirectory);
  runApp(
    SwasthyaOneApp(
      storage: storage,
      prepare: () => moveOutOfOldDatabase(storage),
    ),
  );
}

class SwasthyaOneApp extends StatefulWidget {
  const SwasthyaOneApp({
    super.key,
    required this.storage,
    required this.prepare,
  });

  final FamilyStorage storage;

  /// Runs before [storage] is first read.
  final Future<void> Function() prepare;

  @override
  State<SwasthyaOneApp> createState() => _SwasthyaOneAppState();
}

class _SwasthyaOneAppState extends State<SwasthyaOneApp> {
  late final _family = FamilyStore(widget.storage);
  bool _ready = false;

  /// Everything that must be ready before the first real screen appears. The
  /// loading screen waits for all of it.
  late final List<StartupTask> _startupTasks = [
    () async {
      await widget.prepare();
      await _family.load();
    },
  ];

  @override
  void dispose() {
    _family.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SwasthyaOne',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: ColoredBox(
        color: AppColors.mist,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 500),
          child: _ready
              ? FamilyScreen(store: _family)
              : SplashScreen(
                  tasks: _startupTasks,
                  onFinished: () => setState(() => _ready = true),
                ),
        ),
      ),
    );
  }
}

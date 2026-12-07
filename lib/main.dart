import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'data/firestore_repository.dart';
import 'data/memory_repository.dart';
import 'data/repository.dart';
import 'firebase_options.dart';
import 'logic/money.dart';
import 'models/models.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/household_setup_screen.dart';
import 'services/notifier.dart';
import 'theme.dart';

/// `flutter run --dart-define=DEMO=true` fuerza el modo demo.
const forceDemo = bool.fromEnvironment('DEMO');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  var demo = forceDemo;
  if (!demo) {
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    } catch (e) {
      debugPrint('Firebase no disponible ($e). Arrancando en modo demo.');
      demo = true;
    }
  }
  final Repository repo = demo ? MemoryRepository(withDemoData: true) : FirestoreRepository();
  if (demo && repo is MemoryRepository) await _demoLook(repo);
  Notifier? notifier;
  if (!demo) {
    final local = LocalNotifier();
    await local.init();
    notifier = local;
  }
  runApp(GastosApp(
    repo: repo,
    demo: demo,
    notifier: notifier,
    push: demo ? null : PushRegistration(repo),
  ));
}

class GastosApp extends StatefulWidget {
  const GastosApp({super.key, required this.repo, this.demo = false, this.notifier, this.push});
  final Repository repo;
  final bool demo;

  /// Avisos del sistema; sin él (demo y tests) no se muestran.
  final Notifier? notifier;

  /// Registro para avisos push (solo con Firebase).
  final PushRegistration? push;

  @override
  State<GastosApp> createState() => _GastosAppState();
}

class _GastosAppState extends State<GastosApp> {
  late final Stream<AppUser?> _userStream = widget.repo.watchUser();
  HouseholdState? _state;

  @override
  void dispose() {
    _state?.dispose();
    super.dispose();
  }

  HouseholdState _stateFor(AppUser user) {
    final s = _state;
    if (s != null && s.user.id == user.id && s.user.householdId == user.householdId) {
      return s..updateUser(user);
    }
    s?.dispose();
    widget.push?.register(user.id);
    return _state = HouseholdState(
      widget.repo,
      user,
      notifier: widget.notifier,
      // Con avisos push, lo de la pareja llega solo por push (sin duplicados).
      partnerAlerts: widget.push == null,
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AppUser?>(
      stream: _userStream,
      builder: (context, snap) {
        final waiting = snap.connectionState == ConnectionState.waiting;
        final user = snap.data;
        final prefs = user?.prefs ?? const UserPrefs();
        moneyShowDecimals = prefs.showDecimals;

        final Widget home;
        if (waiting) {
          home = const Scaffold(body: Center(child: CircularProgressIndicator()));
        } else if (user == null) {
          home = const AuthScreen();
        } else if (user.householdId == null) {
          home = HouseholdSetupScreen(user: user);
        } else {
          home = HouseholdScope(
            state: _stateFor(user),
            child: HomeScreen(key: ValueKey('${user.id}/${user.householdId}')),
          );
        }

        return RepoScope(
          repo: widget.repo,
          demo: widget.demo,
          user: user,
          child: MaterialApp(
            title: 'Gastos en Pareja',
            debugShowCheckedModeBanner: false,
            locale: const Locale('es', 'AR'),
            supportedLocales: const [Locale('es', 'AR'), Locale('es')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: _theme(prefs, Brightness.light),
            darkTheme: _theme(prefs, Brightness.dark),
            themeMode: themeModeOf(prefs.theme.name),
            home: home,
          ),
        );
      },
    );
  }
}

ThemeData _theme(UserPrefs p, Brightness b) => buildTheme(
      p.palette,
      b,
      colors: byName(LookColors.values, p.lookColors, LookColors.classic),
      fonts: byName(LookFonts.values, p.lookFonts, LookFonts.classic),
      layout: byName(LookLayout.values, p.lookLayout, LookLayout.classic),
    );

/// En la demo web se puede abrir con un estilo puesto, para mostrarlo:
/// `?look=mosaico&theme=dark` (look = nombre de un estilo listo).
Future<void> _demoLook(MemoryRepository repo) async {
  if (!kIsWeb) return;
  final q = Uri.base.queryParameters;
  final preset = lookPresets.where((p) => p.layout.name == q['look']).firstOrNull;
  final theme = ThemePref.values.where((t) => t.name == q['theme']).firstOrNull;
  if (preset == null && theme == null) return;
  await repo.savePrefs(UserPrefs(
    theme: theme ?? ThemePref.system,
    lookColors: (preset?.colors ?? LookColors.classic).name,
    lookFonts: (preset?.fonts ?? LookFonts.classic).name,
    lookLayout: (preset?.layout ?? LookLayout.classic).name,
  ));
}

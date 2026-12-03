import 'package:flutter/material.dart';
import 'api.dart';
import 'design.dart';
import 'auth_screen.dart';
import 'home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TroApp());
}

class TroApp extends StatefulWidget {
  final Session? session;
  const TroApp({super.key, this.session});
  @override
  State<TroApp> createState() => _TroAppState();
}

class _TroAppState extends State<TroApp> {
  late final Session session;
  final navigator = GlobalKey<NavigatorState>();
  @override
  void initState() {
    super.initState();
    session = widget.session ?? Session();
    session.addListener(changed);
    session.initialize();
  }

  void changed() {
    if (!mounted) return;
    if (session.user == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) navigator.currentState?.popUntil((r) => r.isFirst);
      });
    }
    setState(() {});
  }

  @override
  void dispose() {
    session.removeListener(changed);
    if (widget.session == null) session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: navigator,
    debugShowCheckedModeBanner: false,
    title: 'Trọ Hà Nội',
    theme: appTheme(),
    home: session.loading
        ? const Scaffold(body: Center(child: CircularProgressIndicator()))
        : session.error != null
        ? Scaffold(
            body: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(session.error!, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: session.initialize,
                        child: const Text('Thử lại'),
                      ),
                      TextButton(
                        onPressed: () {
                          session.api.token = null;
                          session.user = null;
                          session.error = null;
                          changed();
                        },
                        child: const Text('Về đăng nhập / cấu hình máy chủ'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )
        : session.user == null
        ? AuthScreen(session: session)
        : HomeScreen(key: ValueKey(session.userId), session: session),
  );
}

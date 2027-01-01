import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'diag/crash_report.dart';
import 'pages/crash_page.dart';
import 'pages/hosts_page.dart';
import 'pages/login_page.dart';
import 'pages/onboarding_page.dart';
import 'pages/sessions_page.dart';
import 'state/app_state.dart';
import 'theme/dsh_theme.dart';
import 'wear/shape.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Dart 侧任何未捕获异常都先落盘，重开即可在崩溃页看到并复制。
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    unawaited(CrashReporter.saveDart(
      details.exceptionAsString(),
      details.stack,
      kind: 'Flutter 构建/渲染异常',
    ));
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    unawaited(CrashReporter.saveDart(error, stack));
    return true;
  };

  runZonedGuarded<void>(
    () => runApp(const WearApp()),
    (Object error, StackTrace stack) => unawaited(CrashReporter.saveDart(error, stack)),
  );
}

class WearApp extends StatefulWidget {
  const WearApp({super.key});

  @override
  State<WearApp> createState() => _WearAppState();
}

class _WearAppState extends State<WearApp> with WidgetsBindingObserver {
  AppState? _state;
  String? _bootError;
  CrashReport? _lastCrash;
  bool _showCrash = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _boot();
  }

  /// 手表息屏/切走再回来，列表常常已经过期，回来就刷一次。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final AppState? app = _state;
    if (app == null) return;
    // 退出应用时是否断开连接：默认不断开（保持连接），可在设置里开启。
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      if (app.disconnectOnExit && app.phase == RemotePhase.ready) {
        app.disconnect();
      }
      return;
    }
    if (state != AppLifecycleState.resumed) return;
    if (app.phase == RemotePhase.ready) {
      app.refreshSessions();
    } else if (app.phase == RemotePhase.hostPick) {
      app.refreshHosts();
    }
  }

  Future<void> _boot() async {
    try {
      await CrashReporter.loadDeviceInfo();
      _lastCrash = await CrashReporter.readLast();
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final bool round = await ShapeController.detectRound();
      final AppState state = AppState(prefs, ShapeController(ShapeMode.auto, deviceIsRound: round));
      await state.boot();
      if (!mounted) return;
      setState(() {
        _state = state;
        // 上次是崩着退的：先把日志摊出来，让人能复制给我。
        _showCrash = _lastCrash != null;
      });
    } catch (error) {
      await CrashReporter.saveDart(error, StackTrace.current, kind: '启动失败');
      if (mounted) {
        setState(() {
          _bootError = '$error';
          _showCrash = true;
        });
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _state?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppState? state = _state;
    if (state == null) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: dshTheme(brightness: Brightness.dark, accent: AppAccent.mist),
        home: Scaffold(
          body: _bootError == null
              ? const Center(
                  child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)),
                )
              : Padding(
                  padding: const EdgeInsets.all(4),
                  child: CrashPage(stored: '启动失败：$_bootError'),
                ),
        ),
      );
    }

    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[state, state.shape]),
      builder: (BuildContext context, _) {
        return WearShape(
          controller: state.shape,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            title: 'DSH Go Watch',
            theme: dshTheme(brightness: state.brightness, accent: state.accent).copyWith(
              // 界面动画默认关闭；开启后页面过渡用淡入上推。
              pageTransitionsTheme: state.animationsEnabled
                  ? const PageTransitionsTheme(builders: <TargetPlatform, PageTransitionsBuilder>{
                      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
                      TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
                    })
                  : const PageTransitionsTheme(builders: <TargetPlatform, PageTransitionsBuilder>{
                      TargetPlatform.android: _NoTransitionsBuilder(),
                      TargetPlatform.iOS: _NoTransitionsBuilder(),
                    }),
            ),
            home: _showCrash
                ? CrashPage(
                    stored: _lastCrash?.text ?? _bootError,
                    onContinue: () => setState(() => _showCrash = false),
                  )
                : (!state.onboarded ? OnboardingPage(state: state) : _Router(state: state)),
            builder: (BuildContext context, Widget? child) {
              // 文字继承下来的下划线会被真机渲染成双黄线，这里统一抹平。
              final MediaQueryData mq = MediaQuery.of(context);
              return DefaultTextStyle.merge(
                style: const TextStyle(decoration: TextDecoration.none),
                child: MediaQuery(
                  data: mq.copyWith(textScaler: TextScaler.linear(state.textScale)),
                  child: child ?? const SizedBox.shrink(),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _Router extends StatelessWidget {
  const _Router({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (BuildContext context, _) {
        return switch (state.phase) {
          RemotePhase.booting => const Scaffold(
              body: Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))),
            ),
          RemotePhase.needLogin || RemotePhase.loggingIn => Scaffold(body: LoginPage(state: state)),
          RemotePhase.hostPick || RemotePhase.connecting || RemotePhase.failed =>
            Scaffold(body: HostsPage(state: state)),
          RemotePhase.ready =>
            Scaffold(body: state.browsingHosts ? HostsPage(state: state) : SessionsPage(state: state)),
        };
      },
    );
  }
}

/// 关闭界面动画时使用的无过渡构建器（零时长）。
class _NoTransitionsBuilder extends PageTransitionsBuilder {
  const _NoTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return child;
  }
}

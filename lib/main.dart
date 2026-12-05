import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // إخفاء شريط الحالة والأزرار السفلية
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  // تثبيت الشاشة بالوضع الأفقي المناسب للشاشات
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: MaqamWebView(),
  ));
}

class MaqamWebView extends StatefulWidget {
  const MaqamWebView({super.key});

  @override
  State<MaqamWebView> createState() => _MaqamWebViewState();
}

class _MaqamWebViewState extends State<MaqamWebView> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF000000))
      ..loadFlutterAsset('assets/index.html');

    // السماح بالتشغيل التلقائي للفيديو داخل أندرويد
    if (_controller.platform is AndroidWebViewController) {
      AndroidWebViewController.enableDebugging(false);
      (_controller.platform as AndroidWebViewController)
          .setMediaPlaybackRequiresUserGesture(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: WebViewWidget(controller: _controller),
    );
  }
}

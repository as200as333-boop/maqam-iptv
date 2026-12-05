import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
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
  bool _fs = false;

  @override
  void initState() {
    super.initState();

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF07080C))
      ..addJavaScriptChannel(
        'FlutterFs',
        onMessageReceived: (m) => _setFs(m.message == '1'),
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            _controller.runJavaScript('''
              (function(){
                var pw=document.getElementById('pw');
                if(!pw||window.__fsObs)return;
                window.__fsObs=1;
                var last=null;
                function chk(){
                  var f=pw.classList.contains('fs');
                  if(f!==last){last=f;FlutterFs.postMessage(f?'1':'0');}
                }
                new MutationObserver(chk).observe(pw,{attributes:true,attributeFilter:['class']});
                chk();
              })();
            ''');
          },
          onWebResourceError: (e) => debugPrint('WebView error: ${e.description}'),
        ),
      )
      ..loadFlutterAsset('assets/index.html');

    final platform = controller.platform;
    if (platform is AndroidWebViewController) {
      AndroidWebViewController.enableDebugging(false);
      platform.setMediaPlaybackRequiresUserGesture(false);
    }

    _controller = controller;
  }

  void _setFs(bool on) {
    if (!mounted || on == _fs) return;
    setState(() => _fs = on);
    if (on) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.of(context).padding;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (_fs) {
          await _controller.runJavaScript('if(typeof fsT==="function")fsT()');
        } else if (await _controller.canGoBack()) {
          await _controller.goBack();
        } else {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF07080C),
        body: Padding(
          padding: _fs ? EdgeInsets.zero : insets,
          child: WebViewWidget(controller: _controller),
        ),
      ),
    );
  }
}

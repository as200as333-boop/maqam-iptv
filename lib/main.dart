import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: MaqamApp(),
  ));
}

class MaqamApp extends StatefulWidget {
  const MaqamApp({super.key});

  @override
  State<MaqamApp> createState() => _MaqamAppState();
}

class _MaqamAppState extends State<MaqamApp> {
  late final WebViewController _webController;
  late final Player _player;
  late final VideoController _videoController;

  String? _currentStreamUrl;
  bool _isFullscreen = false;
  BoxFit _videoFit = BoxFit.contain;

  // إحداثيات مكان المشغل داخل الصفحة (أعلى شاشة القنوات)
  Rect? _playerRect;
  double _scrollY = 0;

  // إخفاء الأزرار تلقائياً في وضع ملء الشاشة
  bool _showControls = true;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    _player = Player();
    _videoController = VideoController(_player);

    _webController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent("VLC/3.0.18 LibVLC/3.0.18")
      ..setBackgroundColor(const Color(0xFF07080C))
      ..addJavaScriptChannel(
        'FlutterPlayer',
        onMessageReceived: (JavaScriptMessage message) {
          final msg = message.message.trim();
          if (msg.startsWith('RECT:')) {
            final parts = msg.substring(5).split(',');
            if (parts.length == 5) {
              setState(() {
                _playerRect = Rect.fromLTWH(
                  double.parse(parts[0]),
                  double.parse(parts[1]),
                  double.parse(parts[2]),
                  double.parse(parts[3]),
                );
                _scrollY = double.parse(parts[4]);
              });
            }
          } else if (msg == 'CLOSE') {
            _closePlayer();
          } else if (msg.startsWith('http')) {
            _playStream(msg);
          }
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (String url) {
            _webController.runJavaScript('''
              (function() {
                function sendUrl(src) {
                  if (src && src.startsWith('http') && !src.includes('blob:')) {
                    FlutterPlayer.postMessage(src);
                    updateRect();
                  }
                }
                function updateRect() {
                  const pw = document.getElementById('pw') || document.querySelector('video')?.parentElement;
                  if (pw) {
                    const r = pw.getBoundingClientRect();
                    if (r.width > 0 && r.height > 0) {
                      FlutterPlayer.postMessage('RECT:' + r.left + ',' + r.top + ',' + r.width + ',' + r.height + ',' + window.scrollY);
                    }
                  }
                }
                window.addEventListener('scroll', updateRect, {passive: true});
                window.addEventListener('resize', updateRect, {passive: true});
                setInterval(updateRect, 400);

                const origSetAttribute = Element.prototype.setAttribute;
                Element.prototype.setAttribute = function(name, value) {
                  if (this.tagName === 'VIDEO' && name === 'src') {
                    sendUrl(value);
                  }
                  return origSetAttribute.apply(this, arguments);
                };
                const videoDesc = Object.getOwnPropertyDescriptor(HTMLMediaElement.prototype, 'src');
                if (videoDesc && videoDesc.set) {
                  Object.defineProperty(HTMLMediaElement.prototype, 'src', {
                    set: function(val) {
                      sendUrl(val);
                      return videoDesc.set.call(this, val);
                    }
                  });
                }
                if (window.Hls) {
                  const origLoadSource = window.Hls.prototype.loadSource;
                  window.Hls.prototype.loadSource = function(url) {
                    sendUrl(url);
                    return origLoadSource.apply(this, arguments);
                  };
                }
              })();
            ''');
          },
        ),
      )
      ..loadFlutterAsset('assets/index.html');

    if (_webController.platform is AndroidWebViewController) {
      (_webController.platform as AndroidWebViewController)
          .setMediaPlaybackRequiresUserGesture(false);
    }
  }

  void _playStream(String url) {
    if (_currentStreamUrl == url) return;
    setState(() {
      _currentStreamUrl = url;
    });
    _player.open(
      Media(
        url,
        httpHeaders: {
          'User-Agent': 'VLC/3.0.18 LibVLC/3.0.18',
        },
      ),
    );
    // إيقاف مشغل الويب الصامت حتى لا يستهلك الإنترنت مرتين
    _webController.runJavaScript('''
      var v = document.querySelector('video');
      if (v) { v.pause(); v.removeAttribute('src'); v.load(); }
      var ov = document.getElementById('ov');
      if (ov) { ov.style.display = 'none'; }
    ''');
    _resetHideTimer();
  }

  void _enterFullscreen() {
    setState(() {
      _isFullscreen = true;
      _showControls = true;
    });
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _resetHideTimer();
  }

  void _exitFullscreen() {
    setState(() {
      _isFullscreen = false;
      _videoFit = BoxFit.contain;
    });
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
    ]);
    Future.delayed(const Duration(milliseconds: 500), () {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    });
  }

  void _toggleFit() {
    setState(() {
      _videoFit = _videoFit == BoxFit.contain ? BoxFit.fill : BoxFit.contain;
    });
    _resetHideTimer();
  }

  void _closePlayer() {
    _player.stop();
    _hideTimer?.cancel();
    setState(() {
      _currentStreamUrl = null;
      _isFullscreen = false;
    });
    _exitFullscreen();
  }

  void _resetHideTimer() {
    _hideTimer?.cancel();
    setState(() {
      _showControls = true;
    });
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _isFullscreen) {
        setState(() {
          _showControls = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final fullMode = _isFullscreen || isLandscape;

    // حساب مكان المشغل المدمج داخل الصفحة بدقة
    final topPos = _playerRect != null ? _playerRect!.top : 175.0;
    final leftPos = _playerRect != null ? _playerRect!.left : 12.0;
    final boxWidth = _playerRect != null
        ? _playerRect!.width
        : MediaQuery.of(context).size.width - 24;
    final boxHeight =
        _playerRect != null ? _playerRect!.height : (boxWidth * 9 / 16);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (fullMode) {
          _exitFullscreen();
        } else if (_currentStreamUrl != null) {
          _closePlayer();
        } else if (await _webController.canGoBack()) {
          _webController.goBack();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF07080C),
        body: SafeArea(
          top: !fullMode,
          bottom: !fullMode,
          left: !fullMode,
          right: !fullMode,
          child: Stack(
            children: [
              // 1. صفحة موقع مقام الظل (القنوات والأزرار)
              WebViewWidget(controller: _webController),

              // 2. مشغل الفيديو (مدمج داخل الصفحة في العمودي، وملء الشاشة في الأفقي)
              if (_currentStreamUrl != null && (fullMode || topPos > -boxHeight))
                Positioned(
                  top: fullMode ? 0 : topPos,
                  left: fullMode ? 0 : leftPos,
                  width: fullMode ? MediaQuery.of(context).size.width : boxWidth,
                  height:
                      fullMode ? MediaQuery.of(context).size.height : boxHeight,
                  child: GestureDetector(
                    onTap: _resetHideTimer,
                    onDoubleTap: fullMode ? _exitFullscreen : _enterFullscreen,
                    child: ClipRRect(
                      borderRadius:
                          BorderRadius.circular(fullMode ? 0 : 18),
                      child: Container(
                        color: Colors.black,
                        child: Stack(
                          children: [
                            Center(
                              child: Video(
                                controller: _videoController,
                                fit: fullMode ? _videoFit : BoxFit.contain,
                                controls: NoVideoControls,
                              ),
                            ),

                            // أزرار التحكم (تظهر في الوضع المدمج أو عند لمس الشاشة في الأفقي)
                            if (!fullMode || _showControls)
                              Positioned(

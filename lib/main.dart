import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

const _allOrientations = [
  DeviceOrientation.portraitUp,
  DeviceOrientation.portraitDown,
  DeviceOrientation.landscapeLeft,
  DeviceOrientation.landscapeRight,
];

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  SystemChrome.setPreferredOrientations(_allOrientations);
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
  Rect? _slot; // مكان خانة المشغل داخل الصفحة
  bool _fullscreen = false;
  BoxFit _videoFit = BoxFit.contain;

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
          final url = message.message.trim();
          if (url.startsWith('http')) {
            _playStream(url);
          }
        },
      )
      ..addJavaScriptChannel(
        'FlutterRect',
        onMessageReceived: (JavaScriptMessage message) {
          final p = message.message.split(',').map(double.tryParse).toList();
          if (p.length != 4 || p.contains(null)) return;
          final r = Rect.fromLTWH(p[0]!, p[1]!, p[2]!, p[3]!);
          if (r != _slot && mounted) setState(() => _slot = r);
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
                  }
                }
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

                // إرسال مكان خانة المشغل (#pw) ليوضع فيها الفيديو
                let raf = 0;
                function report() {
                  if (raf) return;
                  raf = requestAnimationFrame(function() {
                    raf = 0;
                    const pw = document.getElementById('pw');
                    if (!pw) return;
                    const r = pw.getBoundingClientRect();
                    FlutterRect.postMessage([r.left, r.top, r.width, r.height].join(','));
                  });
                }
                window.addEventListener('scroll', report, true);
                window.addEventListener('resize', report);
                setInterval(report, 400);
                report();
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
    // كتم فيديو الصفحة حتى لا يتكرر الصوت
    _webController.runJavaScript(
        "document.querySelectorAll('video').forEach(function(v){v.muted=true})");
    if (_currentStreamUrl == url) return;
    setState(() => _currentStreamUrl = url);
    _player.open(
      Media(
        url,
        httpHeaders: {'User-Agent': 'VLC/3.0.18 LibVLC/3.0.18'},
      ),
    );
  }

  void _toggleFit() {
    setState(() {
      _videoFit = _videoFit == BoxFit.contain ? BoxFit.cover : BoxFit.contain;
    });
  }

  void _enterFullscreen() {
    setState(() => _fullscreen = true);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  void _exitFullscreen() {
    setState(() => _fullscreen = false);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    Future.delayed(const Duration(milliseconds: 600), () {
      SystemChrome.setPreferredOrientations(_allOrientations);
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Widget _btn(IconData icon, String label, VoidCallback onTap) {
    return ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.black87,
        foregroundColor: const Color(0xFFD4AF37),
        side: const BorderSide(color: Color(0xFFD4AF37)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        minimumSize: const Size(0, 32),
      ),
      onPressed: onTap,
      icon: Icon(icon, size: 16),
      label: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (_fullscreen) {
          _exitFullscreen();
        } else if (await _webController.canGoBack()) {
          _webController.goBack();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF07080C),
        body: Stack(
          children: [
            SafeArea(
              child: Stack(
                children: [
                  WebViewWidget(controller: _webController),
                  // الفيديو داخل الخانة المخصصة
                  if (_currentStreamUrl != null && _slot != null && !_fullscreen)
                    Positioned(
                      left: _slot!.left,
                      top: _slot!.top,
                      width: _slot!.width,
                      height: _slot!.height,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          color: Colors.black,
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: Video(
                                  controller: _videoController,
                                  fit: _videoFit,
                                  controls: NoVideoControls,
                                ),
                              ),
                              Positioned(
                                right: 8,
                                bottom: 8,
                                child: Row(
                                  children: [
                                    _btn(Icons.aspect_ratio, 'ملء', _toggleFit),
                                    const SizedBox(width: 6),
                                    _btn(Icons.fullscreen, 'شاشة كاملة',
                                        _enterFullscreen),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // وضع الشاشة الكاملة
            if (_currentStreamUrl != null && _fullscreen)
              Positioned.fill(
                child: Container(
                  color: Colors.black,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Video(
                          controller: _videoController,
                          fit: _videoFit,
                          controls: NoVideoControls,
                        ),
                      ),
                      Positioned(
                        top: 14,
                        left: 14,
                        right: 14,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _btn(Icons.close, 'رجوع', _exitFullscreen),
                            _btn(Icons.aspect_ratio,
                                _videoFit == BoxFit.contain ? 'تمديد' : 'أصلي',
                                _toggleFit),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

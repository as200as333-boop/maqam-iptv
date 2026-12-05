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
  bool _isLandscape = false;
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
  }

  void _toggleOrientation() {
    setState(() {
      _isLandscape = !_isLandscape;
    });
    if (_isLandscape) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
    }
    Future.delayed(const Duration(seconds: 1), () {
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
  }

  void _closePlayer() {
    _player.stop();
    setState(() {
      _currentStreamUrl = null;
      _isLandscape = false;
    });
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    Future.delayed(const Duration(milliseconds: 500), () {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isCurrentlyLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (_currentStreamUrl != null) {
          _closePlayer();
        } else if (await _webController.canGoBack()) {
          _webController.goBack();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF07080C),
        body: SafeArea(
          top: !isCurrentlyLandscape,
          bottom: !isCurrentlyLandscape,
          left: !isCurrentlyLandscape,
          right: !isCurrentlyLandscape,
          child: Stack(
            children: [
              WebViewWidget(controller: _webController),
              if (_currentStreamUrl != null)
                Positioned.fill(
                  child: Container(
                    color: Colors.black,
                    child: Stack(
                      children: [
                        Center(
                          child: Video(
                            controller: _videoController,
                            fit: _videoFit,
                          ),
                        ),
                        Positioned(
                          top: 14,
                          right: 14,
                          left: 14,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.black87,
                                  foregroundColor: const Color(0xFFD4AF37),
                                  side: const BorderSide(
                                      color: Color(0xFFD4AF37)),
                                ),
                                onPressed: _closePlayer,
                                icon: const Icon(Icons.close, size: 18),
                                label: const Text("إغلاق"),
                              ),
                              Row(
                                children: [
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.black87,
                                      foregroundColor: const Color(0xFFD4AF37),
                                      side: const BorderSide(
                                          color: Color(0xFFD4AF37)),
                                    ),
                                    onPressed: _toggleFit,
                                    icon: const Icon(Icons.aspect_ratio,
                                        size: 18),
                                    label: Text(_videoFit == BoxFit.contain
                                        ? "تمديد"
                                        : "أصلي"),
                                  ),
                                  const SizedBox(width: 8),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.black87,
                                      foregroundColor: const Color(0xFFD4AF37),
                                      side: const BorderSide(
                                          color: Color(0xFFD4AF37)),
                                    ),
                                    onPressed: _toggleOrientation,
                                    icon: const Icon(Icons.screen_rotation,
                                        size: 18),
                                    label: Text(isCurrentlyLandscape
                                        ? "عمودي"
                                        : "أفقي"),
                                  ),
                                ],
                              ),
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
      ),
    );
  }
}

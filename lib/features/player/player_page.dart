import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'package:anyvids/core/db/db.dart';
import 'package:anyvids/core/scan/scanner.dart';
import 'package:anyvids/core/settings/settings.dart';

/// PiP + brightness via the native platform channel.

Duration _clampDur(Duration v, Duration min, Duration max) {
  if (v < min) return min;
  if (v > max) return max;
  return v;
}

class PlatformBridge {
  static const _ch = MethodChannel('anyvids/platform');
  static const _sessionEvents = EventChannel('anyvids/session_events');

  static Future<bool> isPipSupported() async {
    try {
      return await _ch.invokeMethod<bool>('isPipSupported') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> enterPip() async {
    try {
      await _ch.invokeMethod<void>('enterPip');
    } catch (_) {}
  }

  static Future<double> getBrightness() async {
    try {
      return await _ch.invokeMethod<double>('getBrightness') ?? 0.5;
    } catch (_) {
      return 0.5;
    }
  }

  static Future<void> setBrightness(double v) async {
    try {
      await _ch.invokeMethod<void>('setBrightness', {'value': v.clamp(0.01, 1.0)});
    } catch (_) {}
  }

  static Future<void> sessionStart() async {
    try {
      await _ch.invokeMethod<void>('sessionStart');
    } catch (_) {}
  }

  static Future<void> sessionUpdate({
    required String title,
    String artist = '',
    required bool playing,
    required int positionMs,
    required int durationMs,
    String? artPath,
  }) async {
    try {
      await _ch.invokeMethod<void>('sessionUpdate', {
        'title': title,
        'artist': artist,
        'playing': playing,
        'position': positionMs,
        'duration': durationMs,
        if (artPath != null) 'artPath': artPath,
      });
    } catch (_) {}
  }

  static Future<void> sessionStop() async {
    try {
      await _ch.invokeMethod<void>('sessionStop');
    } catch (_) {}
  }

  static Stream<Map<Object?, Object?>> sessionEvents() {
    return _sessionEvents.receiveBroadcastStream().map((e) {
      if (e is Map) return Map<Object?, Object?>.from(e);
      return <Object?, Object?>{};
    });
  }
}

class PlayerPage extends StatefulWidget {
  const PlayerPage({
    super.key,
    required this.files,
    required this.initialIndex,
  });

  final List<MediaFile> files;
  final int initialIndex;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  late final Player _player;
  late final VideoController _controller;
  late MediaFile _current;
  int _index = 0;

  bool _controlsVisible = true;
  Timer? _hideTimer;
  Timer? _saveTimer;
  Timer? _abTimer;

  // AB repeat state (null = unset)
  Duration? _abStart;
  Duration? _abEnd;

  bool _resumeDone = false;
  double? _savedVolumeBeforeMute;
  double? _prevBrightness;
  StreamSubscription? _sessionSub;
  Timer? _sessionPushTimer;

  @override
  void initState() {
    super.initState();
    MediaKit.ensureInitialized();
    _index = widget.initialIndex;
    _current = widget.files[_index];
    _player = Player();
    _controller = VideoController(_player);
    WakelockPlus.enable();
    PlatformBridge.getBrightness().then((b) {
      if (mounted) _prevBrightness = b;
    });
    _open(_current, resume: SettingsService.instance.resumeEnabled);
    // Android 13+: notification permission for media controls.
    Permission.notification.request().then((_) {});
    PlatformBridge.sessionStart();
    _sessionSub = PlatformBridge.sessionEvents().listen(_onSessionEvent);
    // Push session metadata/state on a modest cadence while playing.
    _sessionPushTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _pushSessionState();
    });

    _player.stream.error.listen((e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Playback error: $e')),
      );
    });

    // Autoplay next when finished.
    _player.stream.completed.listen((completed) {
      if (completed) _playNextIfAny();
    });

    // Save position every 5s.
    _saveTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      final pos = _player.state.position.inMilliseconds;
      final dur = _player.state.duration.inMilliseconds;
      if (dur > 0) {
        AppDatabase.instance.saveHistory(
          path: _current.path,
          positionMs: pos,
          durationMs: dur,
        );
      }
    });

    // AB repeat watcher.
    _abTimer = Timer.periodic(const Duration(milliseconds: 400), (_) {
      final s = _abStart;
      final e = _abEnd;
      if (s == null || e == null) return;
      if (_player.state.position >= e) {
        _player.seek(s);
      }
    });

    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _controlsVisible = false);
    });
  }

  Future<void> _open(MediaFile f, {required bool resume}) async {
    setState(() => _current = f);
    _abStart = null;
    _abEnd = null;
    _resumeDone = false;

    if (resume) {
      final h = await AppDatabase.instance.historyFor(f.path);
      final dur = h?['duration_ms'] ?? 0;
      final pos = h?['position_ms'] ?? 0;
      // Resume only if there is meaningful progress left.
      if (dur > 0 && pos > 3000 && pos < dur * 0.95) {
        await _player.open(Media(f.playable));
        await _player.seek(Duration(milliseconds: pos));
        _resumeDone = true;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Resumed from last position')),
          );
        }
        return;
      }
    }
    await _player.open(Media(f.playable));

    // Apply saved hardware/software decode preference.
    final hw = SettingsService.instance.hwDecodeDefault;
    await (_player.platform as NativePlayer).setProperty(
      'hwdec',
      hw ? 'auto-safe' : 'no',
    );
  }

  Future<void> _playNextIfAny() async {
    if (_index + 1 < widget.files.length) {
      final next = SettingsService.instance.autoplayNext;
      if (!next) return;
      _index += 1;
      await _open(widget.files[_index], resume: false);
    }
  }

  // ---- gestures ----

  void _showControls() {
    setState(() => _controlsVisible = true);
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _controlsVisible = false);
    });
  }

  void _onHorizontalDrag(double dx) {
    final dur = _player.state.duration;
    if (dur == Duration.zero) return;
    final delta = Duration(milliseconds: (dx * 90).round()); // ~90ms/px
    final target = _clampDur(_player.state.position + delta, Duration.zero, dur);
    _player.seek(target);
  }

  Future<void> _onVerticalLeft(double dy) async {
    final b = await PlatformBridge.getBrightness();
    final v = (b - dy / 300).clamp(0.01, 1.0);
    await PlatformBridge.setBrightness(v);
    _flashOverlay('${(v * 100).round()}%');
  }

  void _onVerticalRight(double dy) {
    final vol = (_player.state.volume - dy / 3).clamp(0.0, 100.0);
    _player.setVolume(vol);
    _flashOverlay('Volume ${vol.round()}%');
  }

  void _flashOverlay(String text) {
    _overlayText = text;
    _overlayTimer?.cancel();
    _overlayTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _overlayText = null);
    });
    setState(() {});
  }

  String? _overlayText;
  Timer? _overlayTimer;

  void _onDoubleTapSeek(bool forward) {
    final dur = _player.state.duration;
    final delta = Duration(seconds: forward ? 10 : -10);
    final target = _clampDur(_player.state.position + delta, Duration.zero, dur);
    _player.seek(target);
    _flashOverlay(forward ? '+10s' : '-10s');
  }

  void _toggleSpeedMenu() async {
    _showControls();
    final picked = await showMenu<double>(
      context: context,
      position: const RelativeRect.fromLTRB(200, 80, 16, 0),
      items: const [
        PopupMenuItem(value: 0.5, child: Text('0.5x')),
        PopupMenuItem(value: 0.75, child: Text('0.75x')),
        PopupMenuItem(value: 1.0, child: Text('1.0x')),
        PopupMenuItem(value: 1.25, child: Text('1.25x')),
        PopupMenuItem(value: 1.5, child: Text('1.5x')),
        PopupMenuItem(value: 2.0, child: Text('2.0x')),
        PopupMenuItem(value: 3.0, child: Text('3.0x')),
      ],
    );
    if (picked != null) {
      await _player.setRate(picked);
    }
  }

  void _toggleLoopMenu() async {
    _showControls();
    final picked = await showMenu<PlaylistMode>(
      context: context,
      position: const RelativeRect.fromLTRB(200, 80, 16, 0),
      items: const [
        PopupMenuItem(value: PlaylistMode.none, child: Text('No loop')),
        PopupMenuItem(value: PlaylistMode.single, child: Text('Loop this video')),
        PopupMenuItem(value: PlaylistMode.loop, child: Text('Loop playlist')),
      ],
    );
    if (picked != null) {
      await _player.setPlaylistMode(picked);
    }
  }

  void _setAbRepeat() {
    if (_abStart == null) {
      _abStart = _player.state.position;
      _abEnd = null;
      _flashOverlay('A set at ${_fmtDur(_abStart!)}');
    } else if (_abEnd == null) {
      _abEnd = _player.state.position;
      if (_abEnd! <= _abStart!) {
        _abStart = null;
        _abEnd = null;
        _flashOverlay('B must be after A - cleared');
      } else {
        _flashOverlay('AB repeat ${_fmtDur(_abStart!)} - ${_fmtDur(_abEnd!)}');
      }
    } else {
      _abStart = null;
      _abEnd = null;
      _flashOverlay('AB repeat cleared');
    }
  }

  Future<void> _showAudioTrackMenu() async {
    _showControls();
    final tracks = _player.state.tracks.audio;
    final picked = await showDialog<AudioTrack>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Audio track'),
        content: SizedBox(
          width: 280,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final t in tracks)
                ListTile(
                  dense: true,
                  title: Text(t.title?.isNotEmpty == true
                      ? t.title!
                      : 'Track ${t.id}'),
                  subtitle: t.language?.isNotEmpty == true
                      ? Text(t.language!)
                      : null,
                  onTap: () => Navigator.pop(ctx, t),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
    if (picked != null) {
      await _player.setAudioTrack(picked);
    }
  }

  Future<void> _showSubtitleMenu() async {
    _showControls();
    // Sibling subtitle files in the same folder.
    final dir = Directory(File(_current.path).parent.path);
    final subs = <String>[];
    try {
      await for (final e in dir.list()) {
        if (e is File) {
          final ext = e.path.toLowerCase();
          if (ext.endsWith('.srt') ||
              ext.endsWith('.ass') ||
              ext.endsWith('.ssa') ||
              ext.endsWith('.vtt')) {
            subs.add(e.path);
          }
        }
      }
    } catch (_) {}

    final picked = await showDialog<SubtitleTrack>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Subtitles'),
        content: SizedBox(
          width: 280,
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                dense: true,
                title: const Text('None'),
                onTap: () => Navigator.pop(ctx, SubtitleTrack.no()),
              ),
              for (final t in _player.state.tracks.subtitle)
                if (t.id != 'auto' && t.id != 'no')
                  ListTile(
                    dense: true,
                    title: Text(t.title?.isNotEmpty == true
                        ? t.title!
                        : 'Track ${t.id}'),
                    onTap: () => Navigator.pop(ctx, t),
                  ),
              for (final path in subs)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.subtitles_outlined),
                  title: Text(path.split('/').last),
                  onTap: () => Navigator.pop(
                      ctx, SubtitleTrack.uri('file://$path', title: path.split('/').last)),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
    if (picked != null) {
      await _player.setSubtitleTrack(picked);
    }
  }

  Future<void> _toggleHwSw() async {
    final now = !SettingsService.instance.hwDecodeDefault;
    await SettingsService.instance.setHwDecodeDefault(now);
    await (_player.platform as NativePlayer).setProperty(
      'hwdec',
      now ? 'auto-safe' : 'no',
    );
    _flashOverlay(now ? 'Hardware decoding' : 'Software decoding');
  }

  void _toggleMute() {
    if (_player.state.volume > 0) {
      _savedVolumeBeforeMute = _player.state.volume;
      _player.setVolume(0);
      _flashOverlay('Muted');
    } else {
      _player.setVolume(_savedVolumeBeforeMute ?? 100);
      _flashOverlay('Volume ${(_savedVolumeBeforeMute ?? 100).round()}%');
    }
  }

  String _fmtDur(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }


  void _pushSessionState() {
    final playing = _player.state.playing;
    // Only image paths are valid BitmapFactory inputs; video paths are not artwork.
    final path = _current.path;
    final lower = path.toLowerCase();
    final isImage = lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp');
    final art = (!path.startsWith('content://') && isImage) ? path : null;
    PlatformBridge.sessionUpdate(
      title: _current.name,
      artist: _current.folder.split('/').last,
      playing: playing,
      positionMs: _player.state.position.inMilliseconds,
      durationMs: _player.state.duration.inMilliseconds,
      artPath: art,
    );
  }

  void _onSessionEvent(Map<Object?, Object?> event) {
    final action = event['action'] as String?;
    if (action == null) return;
    switch (action) {
      case 'play':
        _player.play();
        break;
      case 'pause':
        _player.pause();
        break;
      case 'next':
        if (_index + 1 < widget.files.length) {
          _index += 1;
          _open(widget.files[_index], resume: false);
        }
        break;
      case 'previous':
        if (_index > 0) {
          _index -= 1;
          _open(widget.files[_index], resume: false);
        }
        break;
      case 'stop':
        _player.pause();
        break;
      case 'seek':
        final pos = event['position'];
        if (pos is num) {
          _player.seek(Duration(milliseconds: pos.toInt()));
        }
        break;
    }
    _pushSessionState();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _saveTimer?.cancel();
    _abTimer?.cancel();
    _overlayTimer?.cancel();
    _sessionPushTimer?.cancel();
    _sessionSub?.cancel();
    PlatformBridge.sessionStop();
    WakelockPlus.disable();
    _player.dispose();
    final prev = _prevBrightness;
    if (prev != null) {
      PlatformBridge.setBrightness(prev);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PopScope(
      canPop: true,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            Positioned.fill(
              child: Video(
                controller: _controller,
                controls: null, // custom overlay
              ),
            ),
            // Gesture layer.
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (_controlsVisible) {
                    setState(() => _controlsVisible = false);
                    _hideTimer?.cancel();
                  } else {
                    _showControls();
                  }
                },
                onDoubleTapDown: (d) {
                  final w = MediaQuery.sizeOf(context).width;
                  _onDoubleTapSeek(d.globalPosition.dx > w / 2);
                },
                onHorizontalDragUpdate: (d) => _onHorizontalDrag(d.delta.dx),
                onVerticalDragUpdate: (d) {
                  final w = MediaQuery.sizeOf(context).width;
                  if (d.globalPosition.dx < w / 2) {
                    _onVerticalLeft(d.delta.dy);
                  } else {
                    _onVerticalRight(d.delta.dy);
                  }
                },
                onLongPressStart: (_) {
                  _player.setRate(2.0);
                  _flashOverlay('2x speed');
                },
                onLongPressEnd: (_) {
                  _player.setRate(1.0);
                  _flashOverlay('1x speed');
                },
              ),
            ),
            // Gesture feedback overlay.
            if (_overlayText != null)
              Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(_overlayText!,
                      style: const TextStyle(color: Colors.white)),
                ),
              ),
            // Controls.
            if (_controlsVisible) ..._buildControls(theme),
            // Top bar: PiP.
            Positioned(
              top: MediaQuery.paddingOf(context).top + 4,
              right: 8,
              child: IconButton(
                icon: const Icon(Icons.picture_in_picture_alt,
                    color: Colors.white),
                onPressed: () => PlatformBridge.enterPip(),
                tooltip: 'Picture-in-picture',
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildControls(ThemeData theme) {
    final abLabel = _abStart == null
        ? 'AB'
        : (_abEnd == null ? 'A*' : 'AB*');
    return [
      // Scrim for readability.
      Positioned.fill(
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withOpacity(0.6),
                  Colors.transparent,
                  Colors.black.withOpacity(0.7),
                ],
                stops: const [0, 0.3, 1],
              ),
            ),
          ),
        ),
      ),
      // Top: title.
      Positioned(
        top: MediaQuery.paddingOf(context).top + 4,
        left: 8,
        right: 56,
        child: Text(
          _current.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white, fontSize: 16),
        ),
      ),
      // Center: prev / play-pause / next.
      Center(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            IconButton(
              icon: const Icon(Icons.skip_previous, color: Colors.white, size: 36),
              onPressed: _index > 0
                  ? () {
                      _index -= 1;
                      _open(widget.files[_index], resume: false);
                    }
                  : null,
            ),
            StreamBuilder<bool>(
              stream: _player.stream.playing,
              builder: (context, snap) {
                final playing = snap.data ?? false;
                return IconButton(
                  iconSize: 64,
                  color: Colors.white,
                  icon: Icon(playing ? Icons.pause_circle : Icons.play_circle),
                  onPressed: () => _player.playOrPause(),
                );
              },
            ),
            IconButton(
              icon: const Icon(Icons.skip_next, color: Colors.white, size: 36),
              onPressed: _index + 1 < widget.files.length
                  ? () {
                      _index += 1;
                      _open(widget.files[_index], resume: false);
                    }
                  : null,
            ),
          ],
        ),
      ),
      // Bottom: position bar + buttons.
      Positioned(
        left: 12,
        right: 12,
        bottom: MediaQuery.paddingOf(context).bottom + 8,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StreamBuilder<Duration>(
              stream: _player.stream.position,
              builder: (context, posSnap) {
                return StreamBuilder<Duration>(
                  stream: _player.stream.duration,
                  builder: (context, durSnap) {
                    final pos = posSnap.data ?? Duration.zero;
                    final dur = durSnap.data ?? Duration.zero;
                    final maxMs = dur.inMilliseconds.toDouble();
                    return Row(
                      children: [
                        Text(_fmtDur(pos),
                            style: const TextStyle(
                                color: Colors.white, fontSize: 12)),
                        Expanded(
                          child: Slider(
                            value: maxMs > 0
                                ? pos.inMilliseconds.clamp(0, maxMs.toInt()).toDouble()
                                : 0,
                            max: maxMs > 0 ? maxMs : 1,
                            onChanged: maxMs > 0
                                ? (v) => _player.seek(
                                    Duration(milliseconds: v.toInt()))
                                : null,
                          ),
                        ),
                        Text(_fmtDur(dur),
                            style: const TextStyle(
                                color: Colors.white, fontSize: 12)),
                      ],
                    );
                  },
                );
              },
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                TextButton(
                  onPressed: _toggleSpeedMenu,
                  child: StreamBuilder<double>(
                    stream: _player.stream.rate,
                    builder: (context, snap) => Text(
                      '${(snap.data ?? 1.0).toStringAsFixed(2)}x',
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.repeat,
                      color: _abStart != null ? theme.colorScheme.primary : Colors.white),
                  tooltip: 'Loop mode',
                  onPressed: _toggleLoopMenu,
                ),
                IconButton(
                  icon: Text(abLabel,
                      style: TextStyle(
                          color:
                              _abEnd != null ? theme.colorScheme.primary : Colors.white,
                          fontWeight: FontWeight.bold)),
                  tooltip: 'AB repeat',
                  onPressed: _setAbRepeat,
                ),
                IconButton(
                  icon: const Icon(Icons.audiotrack, color: Colors.white),
                  tooltip: 'Audio track',
                  onPressed: _showAudioTrackMenu,
                ),
                IconButton(
                  icon: const Icon(Icons.subtitles_outlined, color: Colors.white),
                  tooltip: 'Subtitles',
                  onPressed: _showSubtitleMenu,
                ),
                IconButton(
                  icon: const Icon(Icons.tune, color: Colors.white),
                  tooltip: 'HW/SW decode',
                  onPressed: _toggleHwSw,
                ),
                StreamBuilder<bool>(
                  stream: _player.stream.buffering,
                  builder: (context, _) => IconButton(
                    icon: const Icon(Icons.volume_up, color: Colors.white),
                    tooltip: 'Mute',
                    onPressed: _toggleMute,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ];
  }
}

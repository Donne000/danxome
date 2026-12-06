import 'dart:async';
import 'dart:math';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'common.dart';

/// Fond « réalité augmentée » : la caméra arrière filme la vraie table.
class ArBackground extends StatefulWidget {
  const ArBackground({super.key});
  @override
  State<ArBackground> createState() => _ArBackgroundState();
}

class _ArBackgroundState extends State<ArBackground> {
  CameraController? _c;
  String? _err;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) throw Exception('Aucune caméra');
      final back = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cams.first);
      final c = CameraController(back, ResolutionPreset.medium, enableAudio: false);
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _c = c);
    } catch (e) {
      if (mounted) setState(() => _err = 'Caméra indisponible. Autorise l\'accès à la caméra dans les réglages du téléphone.');
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null || !c.value.isInitialized) {
      return Container(
        color: Colors.black,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(30),
        child: _err == null
            ? const CircularProgressIndicator(color: kGold)
            : Text(_err!, textAlign: TextAlign.center, style: inter(14, color: kCream)),
      );
    }
    final ps = c.value.previewSize;
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          // l'aperçu est en paysage : on l'inverse pour le portrait
          width: ps?.height ?? 720,
          height: ps?.width ?? 1280,
          child: CameraPreview(c),
        ),
      ),
    );
  }
}

/// Inclinaison du téléphone → angle de perspective du plateau (lissé).
class TiltTracker {
  StreamSubscription? _sub;
  double value;
  final void Function(double) onChange;
  TiltTracker(this.onChange, {this.value = 0.52});

  void start() {
    _sub ??= accelerometerEventStream(samplingPeriod: SensorInterval.uiInterval).listen((e) {
      // 0 = téléphone à plat (vue du dessus), pi/2 = téléphone debout
      final pitch = atan2(e.y, e.z).clamp(0.0, pi / 2);
      final target = (pitch * 0.85).clamp(0.08, 1.15);
      value += (target - value) * 0.15;
      onChange(value);
    }, onError: (_) {});
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
  }
}

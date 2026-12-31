/// The AI models Serea needs, downloaded by Android's own download service
/// (see ModelDownloads.kt) so they keep coming when the app is closed.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum ModelState { none, running, waiting, failed, done }

/// Pinned to an exact version, so [bytes] always matches the file.
enum AiModel {
  embedding(
    'all-MiniLM-L6-v2-Q4_K_M.gguf',
    'Serea search model',
    20999104,
    'https://huggingface.co/second-state/All-MiniLM-L6-v2-Embedding-GGUF/resolve/'
        '544f204f2eaa2d71361ffc74d6df7170285b286a/all-MiniLM-L6-v2-Q4_K_M.gguf',
  ),
  chat(
    'qwen2.5-1.5b-instruct-q4_k_m.gguf',
    'Serea chat model',
    1117320736,
    'https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/'
        '91cad51170dc346986eccefdc2dd33a9da36ead9/qwen2.5-1.5b-instruct-q4_k_m.gguf',
  );

  const AiModel(this.fileName, this.title, this.bytes, this.url);
  final String fileName;
  final String title;
  final int bytes;
  final String url;
}

typedef ModelProgress = ({ModelState state, int downloaded, int reason});

/// All the models as one download. A failure shows first, so it can be
/// retried while the other model is still downloading.
class ModelDownload {
  const ModelDownload(this.state, {this.downloaded = 0, this.reason = 0});

  factory ModelDownload.of(List<ModelProgress> models) {
    final downloaded = models.fold(0, (sum, m) => sum + m.downloaded);
    for (final state in const [
      ModelState.failed,
      ModelState.running,
      ModelState.waiting,
      ModelState.none,
    ]) {
      for (final m in models) {
        if (m.state == state) {
          return ModelDownload(state, downloaded: downloaded, reason: m.reason);
        }
      }
    }
    return ModelDownload(ModelState.done, downloaded: downloaded);
  }

  final ModelState state;
  final int downloaded;

  /// Android's DownloadManager reason, or an HTTP status.
  final int reason;

  static final int total = AiModel.values.fold(0, (sum, m) => sum + m.bytes);
  bool get active => state == ModelState.running || state == ModelState.waiting;
  double get fraction => (downloaded / total).clamp(0.0, 1.0);

  /// What to tell the user while [state] is waiting or failed.
  String get message => switch ((state, reason)) {
        (ModelState.waiting, 2) => 'Waiting for the internet. It continues by itself.',
        (ModelState.waiting, 3) => 'Waiting for Wi-Fi. It continues by itself.',
        (ModelState.waiting, _) => 'Paused for a moment. It continues by itself.',
        (_, 1006) => 'There isn\'t enough free space. The models need about 1.2 GB.',
        (_, 1004 || 1008 || 1005 || 1002) =>
          'The connection was interrupted. Please try again.',
        (_, >= 400 && < 600) =>
          'The download server refused the file (error $reason). This isn\'t '
              'your internet or storage. Please try again later.',
        (_, 0) => 'The download didn\'t finish correctly. Please try again.',
        _ => 'The download stopped (error $reason). Please try again.',
      };
}

abstract final class ModelDownloads {
  static const _channel = MethodChannel('serea/android');

  static Future<Map<Object?, Object?>> _status(AiModel m) async =>
      (await _channel.invokeMapMethod<Object?, Object?>(
          'modelStatus', {'name': m.fileName, 'bytes': m.bytes}))!;

  static Future<ModelDownload> status() async {
    if (!Platform.isAndroid) return const ModelDownload(ModelState.none);
    return ModelDownload.of([
      for (final s in await Future.wait(AiModel.values.map(_status)))
        (
          state: ModelState.values.byName(s['state']! as String),
          downloaded: s['downloaded']! as int,
          reason: s['reason']! as int,
        ),
    ]);
  }

  /// Where [m] is stored, or null until it has fully downloaded.
  static Future<String?> path(AiModel m) async {
    final s = await _status(m);
    return s['state'] == 'done' ? s['path']! as String : null;
  }

  /// Starts what's missing; finished and running downloads are left alone.
  static Future<void> start() async {
    for (final m in AiModel.values) {
      await _channel.invokeMethod<void>('modelStart',
          {'name': m.fileName, 'bytes': m.bytes, 'url': m.url, 'title': m.title});
    }
  }

  /// Stops unfinished downloads. Finished models stay.
  static Future<void> cancel() async {
    for (final m in AiModel.values) {
      if (await path(m) == null) {
        await _channel.invokeMethod<void>('modelCancel', {'name': m.fileName});
      }
    }
  }
}

/// Live progress while someone is watching. The download doesn't need this.
final modelDownloadProvider = StreamProvider.autoDispose<ModelDownload>((ref) async* {
  while (true) {
    final download = await ModelDownloads.status();
    yield download;
    if (!download.active) return; // starting one refreshes this provider
    await Future<void>.delayed(const Duration(seconds: 1));
  }
});

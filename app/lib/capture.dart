import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'glasses.dart';
import 'theme.dart';

/// 眼鏡の画面を撮るボタン。いまの画面を 1 枚撮ってその場で見せるか、
/// 表示が変わるたびに自動で撮るかを選ぶ。撮った画像は、アプリの書類フォルダに PNG で残す。
/// 開発用のファームウェアの眼鏡でだけ撮れる。
class CaptureButton extends StatelessWidget {
  const CaptureButton({super.key, required this.glasses});

  final Glasses glasses;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: glasses,
      builder: (context, _) {
        final auto = glasses.autoCapture;
        return PopupMenuButton<bool>(
          tooltip: '眼鏡の画面を撮る',
          icon: Icon(
            auto ? Icons.photo_camera : Icons.photo_camera_outlined,
            color: auto ? accent : inkSoft,
          ),
          onSelected: (toggle) {
            if (toggle) {
              glasses.setAutoCapture(!auto);
              return;
            }
            showDialog<void>(
              context: context,
              builder: (_) => _CaptureDialog(shot: glasses.capture()),
            );
          },
          itemBuilder:
              (_) => [
                const PopupMenuItem(value: false, child: Text('いまの画面を撮る')),
                PopupMenuItem(
                  value: true,
                  child: Text(
                    auto
                        ? '自動で撮るのをやめる（${glasses.captured} 枚撮れた）'
                        : '表示が変わるたびに自動で撮る',
                  ),
                ),
              ],
        );
      },
    );
  }
}

class _CaptureDialog extends StatelessWidget {
  const _CaptureDialog({required this.shot});

  final Future<String?> shot;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('眼鏡の画面'),
      content: FutureBuilder<String?>(
        future: shot,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 12),
                Text('撮っています'),
              ],
            );
          }
          final error = snapshot.error;
          if (error != null) {
            return Text(
              '撮れませんでした。${error is PlatformException ? error.message : error}',
            );
          }
          final path = snapshot.data;
          if (path == null) {
            return const Text('表示が落ち着かず、撮れませんでした。表示が止まっているときに、もう一度試してください。');
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.file(File(path)),
              ),
              const SizedBox(height: 10),
              Text(
                '${path.split('/').last} に保存しました',
                style: const TextStyle(color: inkSoft, fontSize: 13),
              ),
            ],
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('閉じる'),
        ),
      ],
    );
  }
}

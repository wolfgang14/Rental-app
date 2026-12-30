import 'dart:io';
import 'package:flutter/services.dart';

class PickedAttachment {
  final String path;
  final String name;
  const PickedAttachment({required this.path, required this.name});
}

/// Strictly offline local IO bridge. No network code or cloud SDKs.
class LocalIo {
  static const _channel = MethodChannel('com.stayledger.app/local_io');

  static Future<String?> getFilesDir() async {
    try {
      return await _channel.invokeMethod<String>('getFilesDir');
    } on MissingPluginException {
      return Directory.systemTemp.path;
    } on PlatformException {
      return null;
    }
  }

  static Future<List<String>> getRequestedPermissions() async {
    try {
      final list = await _channel.invokeMethod<List>('getRequestedPermissions');
      return list?.map((e) => e.toString()).toList() ?? const [];
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  static Future<String?> exportFile({
    required String fileName,
    required String mimeType,
    required String content,
  }) async {
    try {
      return await _channel.invokeMethod<String>('exportFile', {
        'fileName': fileName,
        'mimeType': mimeType,
        'content': content,
      });
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<String?> importFile() async {
    try {
      return await _channel.invokeMethod<String>('importFile');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<PickedAttachment?> pickAttachment(String tag) async {
    try {
      final res =
          await _channel.invokeMethod<Map>('pickAttachment', {'tag': tag});
      if (res == null) return null;
      return PickedAttachment(
        path: (res['path'] ?? '').toString(),
        name: (res['name'] ?? 'attachment').toString(),
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<bool> printDocument({
    required String title,
    required String body,
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('printDocument', {
        'title': title,
        'body': body,
      });
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}

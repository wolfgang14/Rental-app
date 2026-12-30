import 'dart:io';
import 'package:flutter/services.dart';

class PickedContact {
  final String name;
  final String phone;
  const PickedContact({required this.name, required this.phone});
}

class PickedAttachment {
  final String path;
  final String name;
  const PickedAttachment({required this.path, required this.name});
}

/// Local-first IO & Google Drive SAF backup bridge. No tracking or third-party cloud SDKs.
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

  static Future<bool> isOnline() async {
    try {
      final ok = await _channel.invokeMethod<bool>('isOnline');
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> notifyOsBackupDataChanged() async {
    try {
      final ok = await _channel.invokeMethod<bool>('notifyOsBackupDataChanged');
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> hasPersistableUriPermission(String uri) async {
    try {
      final ok = await _channel.invokeMethod<bool>(
        'hasPersistableUriPermission',
        {'uri': uri},
      );
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> releaseCloudBackupUri(String uri) async {
    try {
      final ok = await _channel.invokeMethod<bool>(
        'releaseCloudBackupUri',
        {'uri': uri},
      );
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<Map<String, String>?> pickCloudBackupTarget({
    required String fileName,
    required String mimeType,
  }) async {
    try {
      final res = await _channel.invokeMethod<Map>('pickCloudBackupTarget', {
        'fileName': fileName,
        'mimeType': mimeType,
      });
      if (res == null) return null;
      return {
        'uri': (res['uri'] ?? '').toString(),
        'name': (res['name'] ?? fileName).toString(),
      };
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> pickCloudRestoreSource() async {
    try {
      final res = await _channel.invokeMethod<Map>('pickCloudRestoreSource');
      if (res == null) return null;
      return Map<String, dynamic>.from(res);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      return {'ok': false, 'error': e.message ?? 'Failed to open backup'};
    }
  }

  static Future<Map<String, dynamic>> writeCloudBackup({
    required String uri,
    required String jsonContent,
    required bool includeAttachments,
  }) async {
    try {
      final res = await _channel.invokeMethod<Map>('writeCloudBackup', {
        'uri': uri,
        'jsonContent': jsonContent,
        'includeAttachments': includeAttachments,
      });
      if (res == null) {
        return {'ok': false, 'error': 'Empty response from platform backup'};
      }
      return Map<String, dynamic>.from(res);
    } on MissingPluginException {
      return {'ok': false, 'error': 'Cloud backup is available on Android'};
    } on PlatformException catch (e) {
      return {'ok': false, 'error': e.message ?? 'Cloud backup failed'};
    }
  }

  static Future<Map<String, dynamic>> readCloudBackup(String uri) async {
    try {
      final res = await _channel.invokeMethod<Map>('readCloudBackup', {
        'uri': uri,
      });
      if (res == null) {
        return {'ok': false, 'error': 'Empty response from platform restore'};
      }
      return Map<String, dynamic>.from(res);
    } on MissingPluginException {
      return {'ok': false, 'error': 'Cloud restore is available on Android'};
    } on PlatformException catch (e) {
      return {'ok': false, 'error': e.message ?? 'Cloud restore failed'};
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

  static Future<PickedContact?> pickPhoneContact() async {
    try {
      final res = await _channel.invokeMethod<Map>('pickPhoneContact');
      if (res == null) return null;
      final name = (res['name'] ?? '').toString().trim();
      final phone = (res['phone'] ?? '').toString().trim();
      if (name.isEmpty && phone.isEmpty) return null;
      return PickedContact(name: name, phone: phone);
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

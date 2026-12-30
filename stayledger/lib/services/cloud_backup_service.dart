import 'local_io.dart';

class CloudTarget {
  final String uri;
  final String name;
  const CloudTarget({required this.uri, required this.name});
}

class CloudBackupResult {
  final bool ok;
  final int bytes;
  final int attachmentsCount;
  final String name;
  final bool isZip;
  final String? error;
  final bool cancelled;

  const CloudBackupResult({
    required this.ok,
    this.bytes = 0,
    this.attachmentsCount = 0,
    this.name = '',
    this.isZip = false,
    this.error,
    this.cancelled = false,
  });
}

class CloudRestoreResult {
  final bool ok;
  final String? content;
  final String uri;
  final String name;
  final int restoredAttachments;
  final bool isZip;
  final String? error;
  final bool cancelled;

  const CloudRestoreResult({
    required this.ok,
    this.content,
    this.uri = '',
    this.name = '',
    this.restoredAttachments = 0,
    this.isZip = false,
    this.error,
    this.cancelled = false,
  });
}

abstract class CloudBackupAdapter {
  Future<bool> isOnline();
  Future<bool> notifyOsBackupDataChanged();
  Future<CloudTarget?> pickBackupTarget({
    required String fileName,
    required String mimeType,
  });
  Future<CloudBackupResult> writeBackup({
    required String uri,
    required String jsonContent,
    required bool includeAttachments,
  });
  Future<CloudRestoreResult?> pickAndReadRestoreSource();
  Future<CloudRestoreResult> readBackup(String uri);
  Future<bool> releaseUri(String uri);
  Future<bool> hasPersistedPermission(String uri);
}

class PlatformCloudBackupAdapter implements CloudBackupAdapter {
  const PlatformCloudBackupAdapter();

  @override
  Future<bool> isOnline() => LocalIo.isOnline();

  @override
  Future<bool> notifyOsBackupDataChanged() => LocalIo.notifyOsBackupDataChanged();

  @override
  Future<CloudTarget?> pickBackupTarget({
    required String fileName,
    required String mimeType,
  }) async {
    final res = await LocalIo.pickCloudBackupTarget(
      fileName: fileName,
      mimeType: mimeType,
    );
    if (res == null || (res['uri'] ?? '').isEmpty) return null;
    return CloudTarget(uri: res['uri']!, name: res['name'] ?? fileName);
  }

  @override
  Future<CloudBackupResult> writeBackup({
    required String uri,
    required String jsonContent,
    required bool includeAttachments,
  }) async {
    final res = await LocalIo.writeCloudBackup(
      uri: uri,
      jsonContent: jsonContent,
      includeAttachments: includeAttachments,
    );
    return CloudBackupResult(
      ok: res['ok'] == true,
      bytes: ((res['bytes'] ?? 0) as num).toInt(),
      attachmentsCount: ((res['attachmentsCount'] ?? 0) as num).toInt(),
      name: (res['name'] ?? '').toString(),
      isZip: res['isZip'] == true,
      error: res['error']?.toString(),
    );
  }

  @override
  Future<CloudRestoreResult?> pickAndReadRestoreSource() async {
    final res = await LocalIo.pickCloudRestoreSource();
    if (res == null) return null;
    return CloudRestoreResult(
      ok: res['ok'] == true,
      content: res['content']?.toString(),
      uri: (res['uri'] ?? '').toString(),
      name: (res['name'] ?? '').toString(),
      restoredAttachments: ((res['restoredAttachments'] ?? 0) as num).toInt(),
      isZip: res['isZip'] == true,
      error: res['error']?.toString(),
    );
  }

  @override
  Future<CloudRestoreResult> readBackup(String uri) async {
    final res = await LocalIo.readCloudBackup(uri);
    return CloudRestoreResult(
      ok: res['ok'] == true,
      content: res['content']?.toString(),
      uri: (res['uri'] ?? uri).toString(),
      name: (res['name'] ?? '').toString(),
      restoredAttachments: ((res['restoredAttachments'] ?? 0) as num).toInt(),
      isZip: res['isZip'] == true,
      error: res['error']?.toString(),
    );
  }

  @override
  Future<bool> releaseUri(String uri) => LocalIo.releaseCloudBackupUri(uri);

  @override
  Future<bool> hasPersistedPermission(String uri) =>
      LocalIo.hasPersistableUriPermission(uri);
}

import 'dart:ffi';

import 'package:ffi/ffi.dart';

/// Version resource values of a Windows executable.
final class WindowsVersionInfo {
  const WindowsVersionInfo({required this.version, required this.buildNumber, this.productName, this.internalName});

  final String version;
  final String buildNumber;
  final String? productName;
  final String? internalName;
}

typedef _SizeNative = Uint32 Function(Pointer<Utf16>, Pointer<Uint32>);
typedef _SizeDart = int Function(Pointer<Utf16>, Pointer<Uint32>);
typedef _InfoNative = Int32 Function(Pointer<Utf16>, Uint32, Uint32, Pointer<Void>);
typedef _InfoDart = int Function(Pointer<Utf16>, int, int, Pointer<Void>);
typedef _QueryNative = Int32 Function(Pointer<Void>, Pointer<Utf16>, Pointer<Pointer<Void>>, Pointer<Uint32>);
typedef _QueryDart = int Function(Pointer<Void>, Pointer<Utf16>, Pointer<Pointer<Void>>, Pointer<Uint32>);

/// Reads the VERSIONINFO resource of [exePath]. Flutter's Windows runner writes the
/// pubspec version there (`ProductVersion` = `1.2.3+4`, FILEVERSION = 1,2,3,4).
/// Returns null when the file has no version resource.
WindowsVersionInfo? readWindowsVersionInfo(String exePath) {
  final DynamicLibrary lib;
  try {
    lib = DynamicLibrary.open('version.dll');
  } on Object {
    return null;
  }
  final getSize = lib.lookupFunction<_SizeNative, _SizeDart>('GetFileVersionInfoSizeW');
  final getInfo = lib.lookupFunction<_InfoNative, _InfoDart>('GetFileVersionInfoW');
  final query = lib.lookupFunction<_QueryNative, _QueryDart>('VerQueryValueW');

  return using((arena) {
    final path = exePath.toNativeUtf16(allocator: arena);
    final handle = arena<Uint32>();
    final size = getSize(path, handle);
    if (size == 0) return null;
    final data = arena<Uint8>(size).cast<Void>();
    if (getInfo(path, 0, size, data) == 0) return null;

    String? readString(String name) {
      final valuePtr = arena<Pointer<Void>>();
      final lenPtr = arena<Uint32>();
      for (final block in _translations(data, query, arena)) {
        final sub = '\\StringFileInfo\\$block\\$name'.toNativeUtf16(allocator: arena);
        if (query(data, sub, valuePtr, lenPtr) != 0 && lenPtr.value > 0) {
          final text = valuePtr.value.cast<Utf16>().toDartString().trim();
          if (text.isNotEmpty) return text;
        }
      }
      return null;
    }

    // FILEVERSION from VS_FIXEDFILEINFO: MS = major<<16|minor, LS = patch<<16|build.
    String? fixedVersion;
    String? fixedBuild;
    final fixedPtr = arena<Pointer<Void>>();
    final fixedLen = arena<Uint32>();
    if (query(data, '\\'.toNativeUtf16(allocator: arena), fixedPtr, fixedLen) != 0 && fixedLen.value >= 52) {
      final words = fixedPtr.value.cast<Uint32>();
      final ms = words[2];
      final ls = words[3];
      fixedVersion = '${ms >> 16}.${ms & 0xFFFF}.${ls >> 16}';
      fixedBuild = '${ls & 0xFFFF}';
    }

    final productVersion = readString('ProductVersion');
    var version = fixedVersion ?? '';
    var build = fixedBuild ?? '';
    if (productVersion != null) {
      final plus = productVersion.indexOf('+');
      version = plus < 0 ? productVersion : productVersion.substring(0, plus);
      if (plus >= 0) build = productVersion.substring(plus + 1);
    }
    if (version.isEmpty) return null;
    return WindowsVersionInfo(
      version: version,
      buildNumber: build,
      productName: readString('ProductName'),
      internalName: readString('InternalName'),
    );
  });
}

/// Language/codepage blocks to try, e.g. `040904e4`.
List<String> _translations(Pointer<Void> data, _QueryDart query, Arena arena) {
  final blocks = <String>[];
  final ptr = arena<Pointer<Void>>();
  final len = arena<Uint32>();
  final sub = '\\VarFileInfo\\Translation'.toNativeUtf16(allocator: arena);
  if (query(data, sub, ptr, len) != 0) {
    final words = ptr.value.cast<Uint16>();
    for (var i = 0; i + 1 < len.value ~/ 2; i += 2) {
      blocks.add('${words[i].toRadixString(16).padLeft(4, '0')}${words[i + 1].toRadixString(16).padLeft(4, '0')}');
    }
  }
  return [...blocks, '040904e4', '040904b0'];
}

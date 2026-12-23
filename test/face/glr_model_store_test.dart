import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hux_app/core/face/glr_model_store.dart';

void main() {
  late Directory dir;

  setUp(() async => dir = await Directory.systemTemp.createTemp('glr_test'));
  tearDown(() async => dir.delete(recursive: true));

  GlrModelStore store(http.Client client) =>
      GlrModelStore(dir: dir, client: client, url: Uri.parse('https://example.test/model.tflite'));

  test('a file of the wrong size or content is never kept', () async {
    var calls = 0;
    final s = store(MockClient((_) async {
      calls++;
      return http.Response.bytes(Uint8List(1024), 200);
    }));
    expect(await s.ensure(), isFalse);
    expect(s.state, GlrModelState.failed);
    expect(await s.file.exists(), isFalse);
    expect(await File('${s.file.path}.part').exists(), isFalse);
    expect(calls, 1);
  });

  test('a server error leaves nothing behind', () async {
    final s = store(MockClient((_) async => http.Response('nope', 404)));
    expect(await s.ensure(), isFalse);
    expect(await s.file.exists(), isFalse);
  });

  test('a model already on the phone with the right size is used without downloading', () async {
    await File('${dir.path}/${GlrModelStore.fileName}').writeAsBytes(Uint8List(GlrModelStore.sizeBytes));
    final s = store(MockClient((_) async => fail('should not download')));
    expect(await s.ensure(), isTrue);
    expect(s.state, GlrModelState.ready);
    await s.remove();
    expect(await s.isReady(), isFalse);
  });

  test('two calls at once download only once', () async {
    var calls = 0;
    final s = store(MockClient((_) async {
      calls++;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      return http.Response('x', 500);
    }));
    await Future.wait([s.ensure(), s.ensure()]);
    expect(calls, 1);
  });

  test('a file with the expected hash and size is saved and reported ready', () async {
    final bytes = Uint8List.fromList(List.generate(5000, (i) => i % 251));
    final hex = (await Sha256().hash(bytes)).bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final progress = <double>[];
    final s = GlrModelStore(
      dir: dir,
      client: MockClient((_) async => http.Response.bytes(bytes, 200)),
      url: Uri.parse('https://example.test/model.tflite'),
      expectedSha256: hex,
      expectedSize: bytes.length,
    );
    expect(await s.ensure(onProgress: progress.add), isTrue);
    expect(await s.file.readAsBytes(), bytes);
    expect(progress.last, 1.0);
  });

  test('same size but different content is refused', () async {
    final bytes = Uint8List(5000);
    final s = GlrModelStore(
      dir: dir,
      client: MockClient((_) async => http.Response.bytes(bytes, 200)),
      url: Uri.parse('https://example.test/model.tflite'),
      expectedSha256: '00' * 32,
      expectedSize: bytes.length,
    );
    expect(await s.ensure(), isFalse);
    expect(await s.file.exists(), isFalse);
  });
}

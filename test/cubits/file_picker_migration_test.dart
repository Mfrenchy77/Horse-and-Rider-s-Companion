import 'dart:typed_data';

import 'package:database_repository/database_repository.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/cubit/create_resource_dialog_cubit.dart';
import 'package:mocktail/mocktail.dart';

import '../support/app_test_harness.dart';

class _Picker extends FilePickerPlatform {
  PlatformFile? file;
  Exception? error;
  FileType? requestedType;
  List<String>? extensions;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    void Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    requestedType = type;
    extensions = allowedExtensions;
    if (error != null) throw error!;
    return file;
  }
}

final class _File extends PlatformFile {
  _File(this.name, {this.failReading = false});

  @override
  final String name;
  final bool failReading;
  final bytes = Uint8List.fromList([1, 2, 3]);

  @override
  Uri get uri => Uri.parse('memory:/$name');
  @override
  Never get xFile => throw UnimplementedError();
  @override
  int lengthSync() => bytes.length;
  @override
  Future<int?> length() async => bytes.length;
  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(bytes);
  @override
  Future<Uint8List> readAsBytes() async {
    if (failReading) throw Exception('cannot read file');
    return bytes;
  }
}

class _Storage extends Mock implements FirebaseStorage {}

void main() {
  late FilePickerPlatform originalPicker;
  late _Picker picker;
  late _Storage storage;
  late MockResourcesRepository repository;
  late CreateResourceDialogCubit resource;

  setUpAll(() => registerFallbackValue(SettableMetadata()));
  setUp(() {
    originalPicker = FilePickerPlatform.instance;
    picker = _Picker();
    FilePickerPlatform.instance = picker;
    storage = _Storage();
    repository = MockResourcesRepository();
    when(repository.newId).thenReturn('article-id');
    resource = CreateResourceDialogCubit(
      isEdit: false,
      resource: null,
      skills: const [],
      usersProfile: null,
      resourcesRepository: repository,
      mediaStorage: CloudRepository(storage: storage),
    );
  });
  tearDown(() async {
    FilePickerPlatform.instance = originalPicker;
    await resource.close();
  });

  test('PDF selection reads bytes and preserves the filename', () async {
    final file = _File('guide.pdf');
    picker.file = file;
    await resource.pickPdf();
    expect(picker.requestedType, FileType.custom);
    expect(picker.extensions, ['pdf']);
    expect(resource.state.pdfName, 'guide.pdf');
    expect(resource.state.pdfBytes, file.bytes);
    expect(resource.state.pdfPicking, isFalse);
    expect(resource.state.isError, isFalse);
  });

  test('cancelling replacement keeps the previously selected PDF', () async {
    picker.file = _File('guide.pdf');
    await resource.pickPdf();
    picker.file = null;
    await resource.pickPdf();
    expect(resource.state.pdfName, 'guide.pdf');
    expect(resource.state.pdfPicking, isFalse);
    expect(resource.state.isError, isFalse);
  });

  test('PDF read errors are reported and leave no selected file', () async {
    picker.file = _File('guide.pdf', failReading: true);
    await resource.pickPdf();
    expect(resource.state.isError, isTrue);
    expect(resource.state.error, contains('cannot read file'));
    expect(resource.state.pdfPicking, isFalse);
    expect(resource.state.pdfBytes, isNull);
  });

  test(
    'picker errors are reported without leaving PDF picking active',
    () async {
      picker.error = Exception('picker unavailable');
      await resource.pickPdf();
      expect(resource.state.error, contains('picker unavailable'));
      expect(resource.state.pdfPicking, isFalse);
      expect(resource.state.isError, isTrue);
    },
  );
}

import 'dart:io';

import 'project_ui_workspace.dart';

const evaluationTitle = '創作机 v0.1.3 評価版';
const evaluationAndroidId = 'jp.novelwork.mvp.evaluation';
const evaluationFolder = 'Novelwork-Eval013';

Future<ProjectUiWorkspace> openEvaluationWorkspace({
  required bool android,
  required String? applicationId,
  required Future<Directory> Function() resolveBase,
}) async {
  // Check before path_provider can create anything in the other package.
  if (android && applicationId != evaluationAndroidId) {
    throw StateError('評価版専用のAPKをインストールしてください。');
  }
  final base = await resolveBase();
  if (!base.isAbsolute) throw StateError('評価版の保存先を確認できません。');
  final parent = Directory(await base.resolveSymbolicLinks());
  final root = Directory.fromUri(parent.uri.resolve('$evaluationFolder/'));
  final type = await FileSystemEntity.type(root.path, followLinks: false);
  if (type == FileSystemEntityType.notFound) await root.create();
  if (await FileSystemEntity.type(root.path, followLinks: false) !=
      FileSystemEntityType.directory) {
    throw StateError('評価版の保存先が通常のフォルダーではありません。');
  }
  final resolved = Directory(await root.resolveSymbolicLinks()).uri.toString();
  final expected = root.uri.toString();
  if (Platform.isWindows
      ? resolved.toLowerCase() != expected.toLowerCase()
      : resolved != expected) {
    throw StateError('評価版の保存先に別のフォルダーへの転送設定があります。');
  }
  final marker = File.fromUri(root.uri.resolve('.evaluation-v1'));
  final markerType = await FileSystemEntity.type(
    marker.path,
    followLinks: false,
  );
  if (markerType == FileSystemEntityType.notFound) {
    if (!await root.list(followLinks: false).isEmpty) {
      throw StateError('既存のファイルがあるため評価版の保存先にできません。');
    }
    await marker.create(exclusive: true);
  } else if (markerType != FileSystemEntityType.file ||
      await marker.length() != 0) {
    throw StateError('評価版の保存先の識別情報を確認できません。');
  }
  return ProjectUiWorkspace.open(root);
}

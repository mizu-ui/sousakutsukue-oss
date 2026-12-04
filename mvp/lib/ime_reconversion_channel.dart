import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';

/// Bridges the active editor selection to the Windows runner so native
/// Microsoft IME reconversion (`WM_IME_REQUEST` / `IMR_RECONVERTSTRING` /
/// `IMR_CONFIRMRECONVERTSTRING` and `ImmSetCompositionStringW`) can reconvert
/// the exact selected phrase without mutating surrounding text.
class ImeReconversionChannel {
  ImeReconversionChannel._();

  static const MethodChannel channel = MethodChannel(
    'sousakutsukue/ime_reconversion',
  );

  /// Upper bound on UTF-16 code units offered for single-phrase reconversion.
  static const int maxSelectionCodeUnits = 256;

  /// Extracts the exact single-line selected phrase eligible for native IME
  /// reconversion, or returns `null` when reconversion should not be offered.
  static String? eligibleSelectionText(TextEditingValue value) {
    final selection = value.selection;
    if (!selection.isValid || selection.isCollapsed) return null;
    if (value.isComposingRangeValid && !value.composing.isCollapsed) {
      return null;
    }
    final start = selection.start;
    final end = selection.end;
    if (start < 0 || end > value.text.length || end <= start) return null;
    if (end - start > maxSelectionCodeUnits) return null;
    final selected = value.text.substring(start, end);
    if (selected.isEmpty ||
        selected.contains('\n') ||
        selected.contains('\r')) {
      return null;
    }
    return selected;
  }

  static bool canReconvertValue(TextEditingValue value) =>
      eligibleSelectionText(value) != null;

  static Future<void> setContext(String selectedText) async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    try {
      await channel.invokeMethod<void>('setContext', <String, Object>{
        'text': selectedText,
        'selectionStart': 0,
        'selectionEnd': selectedText.length,
      });
    } on MissingPluginException {
      // Headless / test environments without the Windows runner plugin.
    } on PlatformException {
      // Never disrupt typing if the native channel is temporarily unavailable.
    }
  }

  static Future<void> clearContext() async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    try {
      await channel.invokeMethod<void>('clearContext');
    } on MissingPluginException {
      // Headless / test environments without the Windows runner plugin.
    } on PlatformException {
      // Ignore transient platform channel errors on dispose/blur.
    }
  }

  static Future<bool> triggerReconversion() async {
    if (defaultTargetPlatform != TargetPlatform.windows) return false;
    try {
      final result = await channel.invokeMethod<bool>('triggerReconversion');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}

// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sidebar_width.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(windowChrome)
final windowChromeProvider = WindowChromeProvider._();

final class WindowChromeProvider
    extends $FunctionalProvider<WindowChrome, WindowChrome, WindowChrome>
    with $Provider<WindowChrome> {
  WindowChromeProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'windowChromeProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$windowChromeHash();

  @$internal
  @override
  $ProviderElement<WindowChrome> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  WindowChrome create(Ref ref) {
    return windowChrome(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(WindowChrome value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<WindowChrome>(value),
    );
  }
}

String _$windowChromeHash() => r'716587add9937999d8a412422ba8a66d2764152c';

@ProviderFor(SidebarWidth)
final sidebarWidthProvider = SidebarWidthProvider._();

final class SidebarWidthProvider
    extends $NotifierProvider<SidebarWidth, double> {
  SidebarWidthProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sidebarWidthProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sidebarWidthHash();

  @$internal
  @override
  SidebarWidth create() => SidebarWidth();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(double value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<double>(value),
    );
  }
}

String _$sidebarWidthHash() => r'af3ef4c46df6a2c801af1f0a1981158d42afe51a';

abstract class _$SidebarWidth extends $Notifier<double> {
  double build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<double, double>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<double, double>,
              double,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'router.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The app router. Four top-level branches (Projects, Catalog, Templates,
/// Settings) live inside a stateful shell so each keeps its own navigation
/// stack; the sidebar reaches all four (DESIGN.md §12).

@ProviderFor(router)
final routerProvider = RouterProvider._();

/// The app router. Four top-level branches (Projects, Catalog, Templates,
/// Settings) live inside a stateful shell so each keeps its own navigation
/// stack; the sidebar reaches all four (DESIGN.md §12).

final class RouterProvider
    extends $FunctionalProvider<GoRouter, GoRouter, GoRouter>
    with $Provider<GoRouter> {
  /// The app router. Four top-level branches (Projects, Catalog, Templates,
  /// Settings) live inside a stateful shell so each keeps its own navigation
  /// stack; the sidebar reaches all four (DESIGN.md §12).
  RouterProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'routerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$routerHash();

  @$internal
  @override
  $ProviderElement<GoRouter> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  GoRouter create(Ref ref) {
    return router(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(GoRouter value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<GoRouter>(value),
    );
  }
}

String _$routerHash() => r'0f25f98c53c98d3cb326b1553d575f915efd8b3c';

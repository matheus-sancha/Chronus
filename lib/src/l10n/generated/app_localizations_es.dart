// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appTitle => 'Chronus';

  @override
  String get navProjects => 'Proyectos';

  @override
  String get navSettings => 'Ajustes';

  @override
  String get projectsEmpty => 'Aún no hay proyectos. Crea el primero.';

  @override
  String get projectsNewTitle => 'Nuevo proyecto';

  @override
  String get projectNameLabel => 'Nombre del proyecto';

  @override
  String get actionCancel => 'Cancelar';

  @override
  String get actionCreate => 'Crear';

  @override
  String get settingsLanguage => 'Idioma';

  @override
  String get settingsLanguageSystem => 'Predeterminado del sistema';

  @override
  String get settingsAnalyst => 'Analista predeterminado';

  @override
  String get settingsAnalystEmpty => 'Sin definir';

  @override
  String get settingsUnit => 'Unidad de tiempo';

  @override
  String get settingsUnitSeconds => 'Segundos';

  @override
  String get settingsUnitDecimalMinutes => 'Minutos decimales';

  @override
  String get actionSave => 'Guardar';

  @override
  String get actionEdit => 'Editar';

  @override
  String get actionDelete => 'Eliminar';

  @override
  String get projectEditTitle => 'Editar proyecto';

  @override
  String get projectNotesLabel => 'Notas';

  @override
  String get deleteProjectTitle => 'Eliminar proyecto';

  @override
  String deleteProjectMessage(String name) {
    return '¿Eliminar $name y todos sus estudios? Esto no se puede deshacer.';
  }

  @override
  String get studiesSectionTitle => 'Estudios';

  @override
  String get studiesEmpty => 'Aún no hay estudios. Crea el primero.';

  @override
  String get studyNewTitle => 'Nuevo estudio';

  @override
  String get studyNameLabel => 'Nombre del estudio';

  @override
  String get studyTypeLabel => 'Tipo de estudio';

  @override
  String get studyTypeTime => 'Estudio de Tiempo';

  @override
  String get studyTypeSampling => 'Estudio por Muestreo';

  @override
  String get deleteStudyTitle => 'Eliminar estudio';

  @override
  String deleteStudyMessage(String name) {
    return '¿Eliminar $name? Esto no se puede deshacer.';
  }

  @override
  String get studyFieldType => 'Tipo';

  @override
  String get studyFieldDate => 'Fecha';

  @override
  String get studyFieldAnalyst => 'Analista';

  @override
  String get studyOperationsSection => 'Operaciones';

  @override
  String get studyOperationsPending =>
      'Las operaciones se agregan al construir la secuencia.';

  @override
  String get studyEditTitle => 'Editar estudio';

  @override
  String get studyDetailsSection => 'Detalles';

  @override
  String get studyFieldProcessType => 'Tipo de proceso';

  @override
  String get studyFieldPartProduct => 'Pieza / Producto';

  @override
  String get studyFieldProcessOperation => 'Proceso / Operación';

  @override
  String get studyFieldMachine => 'Máquina / Puesto';

  @override
  String get studyFieldLineCell => 'Línea / Celda';

  @override
  String get studyFieldOperator => 'Operador';

  @override
  String get studyFieldShift => 'Turno';

  @override
  String get studyFieldWorkOrder => 'Orden de trabajo';

  @override
  String get studyFieldNotes => 'Notas';

  @override
  String get processTypeNone => 'Ninguno';

  @override
  String get navCatalog => 'Catálogo';

  @override
  String get catalogEmpty => 'Aún no hay operaciones. Agrega la primera.';

  @override
  String get catalogNewTitle => 'Nueva operación';

  @override
  String get catalogEditTitle => 'Editar operación';

  @override
  String get operationNameLabel => 'Nombre de la operación';

  @override
  String get operationCategoryLabel => 'Tipo';

  @override
  String get operationSubtypeLabel => 'Subtipo';

  @override
  String get operationReferenceStandardLabel => 'Tiempo estándar de referencia';

  @override
  String get subtypeNewTitle => 'Nuevo subtipo';

  @override
  String get subtypeNameLabel => 'Nombre del subtipo';

  @override
  String get deleteOperationTitle => 'Eliminar operación';

  @override
  String deleteOperationMessage(String name) {
    return '¿Eliminar $name? Esto no se puede deshacer.';
  }

  @override
  String get categorySetup => 'Preparación';

  @override
  String get categoryProductive => 'Productivo';

  @override
  String get categoryUnproductive => 'Improductivo';

  @override
  String get wasteWaiting => 'Espera';

  @override
  String get wasteMotion => 'Movimiento';

  @override
  String get wasteTransportation => 'Transporte';

  @override
  String get wasteOverProcessing => 'Sobreprocesamiento';

  @override
  String get wasteOverproduction => 'Sobreproducción';

  @override
  String get wasteInventory => 'Inventario';

  @override
  String get wasteDefects => 'Defectos';

  @override
  String get sequenceEmpty =>
      'Aún no hay operaciones. Agrégalas desde el catálogo.';

  @override
  String get addOperationTitle => 'Agregar operación';

  @override
  String get catalogPickerEmpty =>
      'Tu catálogo está vacío. Agrega operaciones en la pestaña Catálogo primero.';

  @override
  String get customOperationTitle => 'Operación personalizada';

  @override
  String get filterAll => 'Todos';

  @override
  String get navTemplates => 'Plantillas';

  @override
  String get templatesEmpty => 'Aún no hay plantillas. Crea la primera.';

  @override
  String get templateNewTitle => 'Nueva plantilla';

  @override
  String get templateEditTitle => 'Editar plantilla';

  @override
  String get templateNameLabel => 'Nombre de la plantilla';

  @override
  String get templateDefaultType => 'Tipo de estudio predeterminado';

  @override
  String get deleteTemplateTitle => 'Eliminar plantilla';

  @override
  String deleteTemplateMessage(String name) {
    return '¿Eliminar $name? Esto no se puede deshacer.';
  }

  @override
  String get createStudyAction => 'Crear estudio';

  @override
  String get instantiateTitle => 'Crear estudio desde la plantilla';

  @override
  String get fieldProject => 'Proyecto';

  @override
  String get instantiateNoProjects => 'Crea un proyecto primero.';

  @override
  String get templateStudyCreated => 'Estudio creado.';

  @override
  String get saveAsTemplateAction => 'Guardar como plantilla';

  @override
  String get searchHint => 'Buscar operaciones';

  @override
  String get timingTitle => 'Cronometraje';

  @override
  String get timingStart => 'Iniciar cronometraje';

  @override
  String get timingContinue => 'Continuar cronometraje';

  @override
  String get timingView => 'Ver cronometraje';

  @override
  String timingLapNext(String name) {
    return 'Terminar e iniciar:\n$name';
  }

  @override
  String get timingLapFinal => 'Terminar operación final';

  @override
  String get timingUnplanned => 'No planificada';

  @override
  String get timingUnplannedTag => 'no planificada';

  @override
  String get timingFinish => 'Finalizar';

  @override
  String get timingInsertUnplannedTitle => 'Insertar operación no planificada';

  @override
  String get timingComplete => 'Estudio completado';

  @override
  String get timingTotalTime => 'Tiempo total';

  @override
  String get timingValueAddedRatio => 'Índice de valor añadido';

  @override
  String get timingDiscard => 'Descartar cronometraje';

  @override
  String get timingDiscardTitle => 'Descartar cronometraje';

  @override
  String get timingDiscardMessage =>
      '¿Eliminar todos los tiempos registrados de este estudio? Esto no se puede deshacer.';

  @override
  String get timingNoOperations => 'Añade operaciones antes de cronometrar.';

  @override
  String get timingNoSegments => 'Aún no hay operaciones registradas.';

  @override
  String get workspaceTotalLabel => 'Total';

  @override
  String workspaceExpectedCoverage(int withReference, int total) {
    return '$withReference de $total operaciones';
  }

  @override
  String get settingsAlertSounds => 'Alertas sonoras';

  @override
  String get settingsAlertSoundsSubtitle =>
      'Reproducir un sonido cuando una operación se acerca o supera el tiempo previsto';

  @override
  String get settingsManual => 'Manual';

  @override
  String get settingsManualSubtitle =>
      'Abre el manual de usuario en el navegador';

  @override
  String manualNotFound(String path) {
    return 'No se encontró el manual: $path';
  }

  @override
  String manualOpenFailed(String error) {
    return 'No se pudo abrir el manual: $error';
  }

  @override
  String timedProgress(int done, int total) {
    return '$done / $total cronometradas';
  }

  @override
  String get colOperation => 'Nombre de la operación';

  @override
  String get colExpected => 'Previsto';

  @override
  String get colActual => 'Real';

  @override
  String get tooltipStart => 'Iniciar';

  @override
  String get tooltipResume => 'Reanudar';

  @override
  String get tooltipPause => 'Pausar';

  @override
  String get tooltipStop => 'Detener';

  @override
  String get tooltipStopNext => 'Detener e iniciar siguiente';

  @override
  String get tooltipReset => 'Reiniciar';

  @override
  String get resetConfirmTitle => 'Reiniciar operación';

  @override
  String resetConfirmMessage(String name) {
    return '¿Descartar el tiempo medido de $name?';
  }

  @override
  String get interruptionTitle => 'Operación pausada';

  @override
  String get interruptionMessage =>
      '¿Registrar esta interrupción como una operación no productiva?';

  @override
  String get interruptionLog => 'Registrar interrupción';

  @override
  String get interruptionSkip => 'Ahora no';

  @override
  String get manualTimeTitle => 'Introducir tiempo real';

  @override
  String get manualClear => 'Quitar ajuste manual';

  @override
  String get manualBadge => 'manual';

  @override
  String get actionDuplicate => 'Duplicar';

  @override
  String get noteAction => 'Nota';

  @override
  String get noteDialogTitle => 'Nota de la operación';

  @override
  String get noteHint => 'Comentarios sobre esta operación';

  @override
  String get photosAction => 'Fotos';

  @override
  String get photosEmpty => 'Aún no hay fotos.';

  @override
  String get addPhoto => 'Añadir foto';

  @override
  String get addPhotoCamera => 'Tomar foto';

  @override
  String get addPhotoLibrary => 'Elegir de la galería';

  @override
  String get captionLabel => 'Leyenda';

  @override
  String get deletePhotoTitle => 'Eliminar foto';

  @override
  String get deletePhotoMessage =>
      '¿Eliminar esta foto? Esto no se puede deshacer.';

  @override
  String get reportTitle => 'Informe';

  @override
  String get reportTotalElapsed => 'Tiempo transcurrido';

  @override
  String get reportWorkContent => 'Contenido de trabajo';

  @override
  String get reportSimultaneous => 'Simultáneo';

  @override
  String get reportUnattributed => 'No atribuido';

  @override
  String get timelineNotMeasured => 'no medido';

  @override
  String get timelineRelativeAxis =>
      'Secuencia — sin cronometraje en vivo, tiempos relativos';

  @override
  String get reportEfficiency => 'Eficiencia (%)';

  @override
  String get reportRollupTitle => 'Distribución por categoría';

  @override
  String get reportTimelineTitle => 'Línea de tiempo';

  @override
  String get reportParetoTitle => 'Pareto de desperdicios';

  @override
  String get colStart => 'Inicio';

  @override
  String get colEnd => 'Fin';

  @override
  String get colObserved => 'Tiempo observado';

  @override
  String get colReference => 'Tiempo de referencia';

  @override
  String get colNotes => 'Notas';

  @override
  String get colImages => 'Imágenes';

  @override
  String get reportEmpty => 'Cronometra operaciones para ver el informe.';

  @override
  String get wasteUnlabeled => 'Sin subtipo';

  @override
  String get reportHeadlineCaption => 'del ciclo agrega valor';

  @override
  String reportTopWaste(String subtype, String time) {
    return 'Mayor desperdicio: $subtype · $time';
  }

  @override
  String reportCategoryLegend(String category, String time, String percent) {
    return '$category $time · $percent';
  }

  @override
  String get settingsDataSection => 'Datos';

  @override
  String get backupAction => 'Crear copia de seguridad';

  @override
  String get backupSubtitle => 'Guardar todo en un archivo .chronus';

  @override
  String get backupDone => 'Copia de seguridad guardada.';

  @override
  String get restoreAction => 'Restaurar';

  @override
  String get restoreSubtitle =>
      'Reemplazar todos los datos desde un archivo .chronus';

  @override
  String get restoreConfirmTitle => '¿Restaurar desde la copia de seguridad?';

  @override
  String get restoreConfirmMessage =>
      'Esto reemplaza todos los proyectos, estudios y fotos que hay en Chronus. No se puede deshacer: crea una copia antes si tienes dudas.';

  @override
  String restoreDone(String date) {
    return 'Copia de seguridad del $date restaurada.';
  }

  @override
  String get restoreErrorNotBundle =>
      'Ese archivo no es una copia de seguridad de Chronus.';

  @override
  String get restoreErrorDamaged =>
      'Esa copia de seguridad está incompleta o dañada; no se cambió nada.';

  @override
  String get restoreErrorTooNew =>
      'Esa copia de seguridad se creó con una versión más reciente de Chronus. Actualiza la app e inténtalo de nuevo.';

  @override
  String get exportAction => 'Exportar';

  @override
  String get exportPdf => 'PDF — informe';

  @override
  String get exportXlsx => 'Excel — datos';

  @override
  String get exportInProgress => 'Preparando la exportación…';

  @override
  String get exportDone => 'Exportación lista.';

  @override
  String exportFailed(String error) {
    return 'Error al exportar: $error';
  }

  @override
  String get actionClose => 'Cerrar';

  @override
  String get shortcutsTitle => 'Atajos de teclado';

  @override
  String get shortcutsTooltip => 'Atajos de teclado (F1)';

  @override
  String get shortcutsKeySpace => 'Espacio';

  @override
  String get shortcutsKeyArrows => '↑ ↓';

  @override
  String get shortcutsKeyEnter => 'Enter';

  @override
  String get shortcutsKeyS => 'S';

  @override
  String get shortcutsKeyEsc => 'Esc';

  @override
  String get shortcutsLap =>
      'Detiene la operación en curso e inicia la siguiente, sin intervalo entre ambas. Si nada está corriendo, inicia la primera operación aún sin cronometrar.';

  @override
  String get shortcutsMove => 'Elegir la fila.';

  @override
  String get shortcutsToggle =>
      'Iniciar o pausar la fila elegida. Sin ninguna elegida, la operación de Cronometrando ahora.';

  @override
  String get shortcutsStop =>
      'Detener la fila elegida. Sin ninguna elegida, la operación de Cronometrando ahora.';

  @override
  String get shortcutsClear => 'Quitar la selección.';

  @override
  String get shortcutsConcurrencyNote =>
      'Con dos o más operaciones corriendo a la vez, Espacio no hace nada: cuál es la “actual” es realmente ambiguo, y detener el cronómetro del operador equivocado arruinaría la medición. Elige la fila y pulsa Enter.';

  @override
  String get lapAmbiguous =>
      'Varias operaciones corriendo — elige la fila y pulsa Enter.';

  @override
  String get lapNothingToStart => 'No queda nada por iniciar.';

  @override
  String get workspaceNowTiming => 'Cronometrando ahora';

  @override
  String get workspaceNextUp => 'A continuación';

  @override
  String get workspacePausedLabel => 'En pausa';

  @override
  String workspaceSeveralRunning(int count) {
    return '$count operaciones en curso';
  }

  @override
  String get workspaceSeveralRunningHint =>
      'Elija la fila de una de ellas para controlarla aquí.';

  @override
  String get workspaceAllTimed => 'Todas las operaciones tienen tiempo';

  @override
  String workspaceExpectedPace(String time, String pace) {
    return 'Previsto $time · $pace';
  }

  @override
  String get workspaceNoExpected => 'Sin tiempo previsto';

  @override
  String get paceOnTrack => 'a buen ritmo';

  @override
  String get paceApproaching => 'cerca de lo previsto';

  @override
  String get paceOver => 'por encima de lo previsto';

  @override
  String get actionNextOperation => 'Siguiente operación';

  @override
  String get actionTimeIt => 'Cronometrar';

  @override
  String get actionRetime => 'Volver a cronometrar';

  @override
  String get actionContinueTiming => 'Seguir cronometrando';

  @override
  String get retimeConfirmTitle => 'Volver a cronometrar la operación';

  @override
  String retimeConfirmMessage(String name) {
    return '¿Descartar el tiempo de $name, escrito o medido, y volver a cronometrarla desde cero?';
  }

  @override
  String get retimeConfirmAction => 'Volver a cronometrar';

  @override
  String get workspaceColOperation => 'Operación';

  @override
  String get workspaceColMeasured => 'Medido';

  @override
  String get workspaceShortcutsHint =>
      'Atajos: Espacio siguiente · Enter iniciar/pausar · S detener · A agregar · F1 todos';

  @override
  String get shortcutsKeyA => 'A';

  @override
  String get shortcutsAdd => 'Agregar una operación.';

  @override
  String get snapshotsTitle => 'Copias automáticas';

  @override
  String get snapshotsSubtitle =>
      'Se hacen solas, una por día. Solo estudios y proyectos — las fotos no se incluyen, y una restauración no las modifica.';

  @override
  String get snapshotRestoreConfirmTitle => '¿Restaurar esta copia?';

  @override
  String snapshotRestoreConfirmMessage(String date) {
    return 'Esto reemplaza todos los proyectos y estudios por los del $date. Las fotos quedan como están. No se puede deshacer.';
  }

  @override
  String snapshotRestoreDone(String date) {
    return 'Copia del $date restaurada.';
  }

  @override
  String get orphanedTimingTitle => 'Cronómetros que quedaron activos';

  @override
  String orphanedTimingMessage(int count, String since) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count operaciones llevan contando',
      one: '1 operación lleva contando',
    );
    return '$_temp0 desde $since, porque Chronus se cerró sin detener el cronómetro. Ese tiempo nunca se cerró, así que no puede medirse.';
  }

  @override
  String get orphanedTimingKeep => 'Seguir contando';

  @override
  String get orphanedTimingDiscard => 'Descartar ese tiempo';

  @override
  String get settingsDiagnosticsSection => 'Diagnóstico';

  @override
  String get diagnosticsBuild => 'Versión';

  @override
  String get diagnosticsSave => 'Guardar diagnóstico';

  @override
  String get diagnosticsSaveSubtitle =>
      'Un archivo de texto con el historial de la app, para enviar';

  @override
  String get diagnosticsSaved => 'Diagnóstico guardado.';

  @override
  String get diagnosticsOpenFolder => 'Abrir carpeta de datos';

  @override
  String get diagnosticsOpenFolderSubtitle =>
      'Donde están la base de datos, las fotos y las copias';

  @override
  String diagnosticsFolderFailed(String error) {
    return 'No se pudo abrir la carpeta: $error';
  }

  @override
  String get feedbackAction => 'Enviar comentarios';

  @override
  String get feedbackSubtitle =>
      'Anota qué te estorbó; va junto con el diagnóstico';

  @override
  String get feedbackHint => '¿Qué pasó?';

  @override
  String get feedbackSaved =>
      'Anotado. Se envía junto al guardar el diagnóstico.';

  @override
  String get testsTitle => 'Pruebas';

  @override
  String testLabel(int number) {
    return 'Prueba $number';
  }

  @override
  String get testAdd => 'Nueva prueba';

  @override
  String testTimedCount(int timed, int total) {
    return '$timed de $total cronometradas';
  }

  @override
  String get testNothingTimed => 'Nada cronometrado aún';

  @override
  String get testExcludedBadge => 'Excluida';

  @override
  String get testExclude => 'Excluir de las estadísticas';

  @override
  String get testInclude => 'Devolver a las estadísticas';

  @override
  String testExcludeTitle(String test) {
    return '¿Excluir la $test?';
  }

  @override
  String get testExcludeMessage =>
      'Conserva sus mediciones y su propio informe — solo queda fuera de los promedios. Puedes revertirlo cuando quieras.';

  @override
  String get testExcludeReasonHint => '¿Por qué? (p. ej., línea sin material)';

  @override
  String get testDelete => 'Eliminar prueba';

  @override
  String get testDeleteBlocked =>
      'Esta prueba tiene mediciones. Mejor exclúyela — así la evidencia se conserva.';

  @override
  String get testDeleteLastBlocked =>
      'Un estudio conserva al menos una prueba.';

  @override
  String testDeleteConfirmTitle(String test) {
    return '¿Eliminar la $test?';
  }

  @override
  String get testDeleteConfirmMessage =>
      'No se cronometró nada en ella. El número no se reutiliza.';

  @override
  String get testReport => 'Informe de esta prueba';

  @override
  String get samplingReportTitle => 'Informe de muestreo';

  @override
  String get samplingReportEmpty =>
      'Cronometra una operación en al menos una prueba para ver el informe.';

  @override
  String samplingCriteria(String confidence, String precision) {
    return '$confidence% de confianza · ±$precision%';
  }

  @override
  String samplingTestsTaken(int taken) {
    return '$taken pruebas realizadas';
  }

  @override
  String samplingAdequate(int required) {
    return 'Adecuado — $required necesarias';
  }

  @override
  String samplingNotAdequate(int shortfall) {
    return 'No adecuado — faltan $shortfall pruebas';
  }

  @override
  String get samplingVerdict => 'Veredicto';

  @override
  String get samplingNotDeterminable =>
      'Aún no hay pruebas suficientes para juzgar';

  @override
  String get samplingNothingTimed => 'Nada cronometrado aún';

  @override
  String samplingGovernedBy(String operation) {
    return 'Determinado por: $operation';
  }

  @override
  String samplingNeverTimed(String operations) {
    return 'Nunca cronometradas: $operations';
  }

  @override
  String samplingTarget(int taken, int target) {
    return 'Meta: $taken de $target pruebas';
  }

  @override
  String get samplingTargetReached => 'Meta alcanzada';

  @override
  String samplingTargetBelowNeed(int target, int required, String operation) {
    return 'La meta de $target está por debajo de las $required pruebas que $operation requiere';
  }

  @override
  String get studyTargetTests => 'Meta de pruebas';

  @override
  String get studyTargetTestsHelper =>
      'Opcional; déjelo vacío para no tener meta. El veredicto sigue indicando si esa cantidad basta.';

  @override
  String get studyTargetTestsInvalid =>
      'Introduzca un número entero de 1 o más';

  @override
  String get samplingStatisticsTitle => 'Estadísticas por operación';

  @override
  String get samplingReadingsTitle => 'Lecturas';

  @override
  String get samplingMean => 'Media';

  @override
  String get samplingRange => 'Rango';

  @override
  String get samplingStdDev => 'Desv. típica';

  @override
  String get samplingCv => 'CV';

  @override
  String get samplingRequired => 'Necesarias';

  @override
  String get samplingCount => 'n';

  @override
  String get samplingUnplannedNote =>
      'No planificada — se muestra, pero no entra en el veredicto';

  @override
  String samplingExcludedNote(int count) {
    return '$count lecturas excluidas';
  }

  @override
  String samplingManualNote(int count) {
    return '$count introducidas a mano';
  }

  @override
  String get samplingMeanWorkContent => 'Contenido de trabajo (prueba media)';

  @override
  String get readingExclude => 'Excluir esta lectura';

  @override
  String get readingInclude => 'Devolver esta lectura';

  @override
  String readingExcludeTitle(String operation, int test) {
    return '¿Excluir $operation, prueba $test?';
  }

  @override
  String get readingExcludeMessage =>
      'La medición se conserva y sigue apareciendo en el informe de esa prueba. Solo queda fuera de los promedios.';

  @override
  String get readingExcludedByTest => 'Excluida junto con toda la prueba.';

  @override
  String get studyCriteriaSection => 'Tamaño de la muestra';

  @override
  String get studyConfidenceLevel => 'Nivel de confianza';

  @override
  String get studyRelativePrecision => 'Precisión (± % de la media)';

  @override
  String get colMin => 'Mín';

  @override
  String get colMax => 'Máx';

  @override
  String get samplingAppendixTitle => 'Pruebas en detalle';

  @override
  String get compareAction => 'Comparar estudios';

  @override
  String get compareTitle => 'Comparación';

  @override
  String get compareEmpty => 'Elige dos o más estudios para comparar.';

  @override
  String get compareNoStudies =>
      'Este proyecto aún no tiene estudios que comparar.';

  @override
  String get compareNothingMatched =>
      'No se pudo relacionar ninguna operación. Los estudios se comparan por las operaciones de catálogo que comparten, y estos no tienen ninguna en común.';

  @override
  String get comparePickStudies => 'Estudios';

  @override
  String compareSelected(int count) {
    return '$count seleccionados';
  }

  @override
  String compareReadings(int count) {
    return 'n = $count';
  }

  @override
  String get compareSingleReadingNote =>
      '○ = una sola lectura, no es una media';

  @override
  String compareUnmatchedNote(int count, String names) {
    return '$count operaciones fuera de la comparación — sin vínculo al catálogo: $names';
  }

  @override
  String get compareTrendTitle => 'A lo largo del tiempo';

  @override
  String get compareChange => 'Variación';

  @override
  String get compareRowSingleStudy =>
      'Solo un estudio cronometró esta operación';

  @override
  String compareOccurrences(int count) {
    return 'x$count en la secuencia';
  }

  @override
  String get compareOccurrencesHeader => 'Ocurrencias';

  @override
  String get navAllProjects => 'Todos los proyectos';

  @override
  String get navOperationCatalog => 'Catálogo de operaciones';

  @override
  String get navStudyTemplates => 'Plantillas de estudio';

  @override
  String get sidebarStudies => 'Estudios';

  @override
  String get sidebarChooseProject => 'Elige un proyecto';

  @override
  String get sidebarStudyTypeTime => 'Tiempo';

  @override
  String get sidebarStudyTypeSampling => 'Muestreo';

  @override
  String get sidebarResize =>
      'Arrastra para cambiar el ancho de la barra lateral. Haz doble clic para restablecerlo.';

  @override
  String sidebarBackedUp(String when) {
    return 'Copia de seguridad $when';
  }

  @override
  String get sidebarBackedUpTooltip =>
      'La copia automática más reciente de la base de datos. Restáurala en Ajustes → Datos.';

  @override
  String get studyTabTiming => 'Cronometraje';

  @override
  String get studyTabReport => 'Informe';

  @override
  String get studyTabSampling => 'Muestreo';

  @override
  String get studyTabReportNeedsTest =>
      'Cada prueba tiene su propio informe: abre una prueba primero.';
}

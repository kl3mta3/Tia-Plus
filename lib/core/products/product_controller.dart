import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'certification_product.dart';
import 'content_pack_installer.dart';
import 'content_pack_locator.dart';
import '../questions/question_repository.dart';

class ProductController extends ChangeNotifier {
  ProductController._(this._selected, this._preferences);

  static const _productKey = 'selected_certification_product';
  static const _examKey = 'selected_certification_exam';
  CertificationProduct? _selected;
  ExamDefinition? _selectedExam;
  final SharedPreferences _preferences;
  final Map<String, String> _paths = {};
  final ContentPackInstaller _installer = ContentPackInstaller();
  final Map<CertificationProduct, ContentPackRelease> _releases = {};
  bool _checkingReleases = false;
  bool _releaseCheckCompleted = false;
  CertificationProduct? _installingProduct;
  double _installProgress = 0;
  String? _contentError;

  CertificationProduct? get selected => _selected;
  ExamDefinition? get selectedExam => _selectedExam;
  String? get selectedDatabasePath =>
      _selectedExam == null ? null : _paths[_selectedExam!.code];
  bool get hasAvailableContent =>
      _selected != null &&
      isAvailable(_selected!) &&
      selectedDatabasePath != null;
  bool get checkingReleases => _checkingReleases;
  bool get releaseCheckCompleted => _releaseCheckCompleted;
  CertificationProduct? get installingProduct => _installingProduct;
  double get installProgress => _installProgress;
  String? get contentError => _contentError;

  static Future<ProductController> load() async {
    final preferences = await SharedPreferences.getInstance();
    final controller = ProductController._(
      CertificationProduct.fromId(preferences.getString(_productKey)),
      preferences,
    );
    await controller.refresh();
    return controller;
  }

  bool isAvailable(CertificationProduct product) =>
      product.exams.every((exam) => _paths.containsKey(exam.code));

  bool releaseAvailable(CertificationProduct product) =>
      _releases[product]?.hasContentAsset == true;
  String? pathFor(ExamDefinition exam) => _paths[exam.code];

  Future<void> refresh() async {
    _paths.clear();
    for (final product in CertificationProduct.values) {
      for (final exam in product.exams) {
        final path = await ContentPackLocator.resolve(exam);
        if (path != null) _paths[exam.code] = path;
      }
    }
    _selectRememberedExam();
    _configureRepository();
    notifyListeners();
  }

  Future<void> checkForReleases() async {
    if (_checkingReleases) return;
    _checkingReleases = true;
    _releaseCheckCompleted = false;
    _contentError = null;
    notifyListeners();
    try {
      final releases = await _installer.findReleases(
        CertificationProduct.values,
      );
      _releases
        ..clear()
        ..addAll(releases);
      _releaseCheckCompleted = true;
    } on ContentPackInstallException catch (error) {
      _contentError = error.message;
    } catch (_) {
      _contentError = 'Content package information could not be read.';
    } finally {
      _checkingReleases = false;
      notifyListeners();
    }
  }

  Future<void> install(
    CertificationProduct product, {
    bool reinstall = false,
  }) async {
    if (_installingProduct != null || isAvailable(product) && !reinstall) {
      return;
    }
    final release = _releases[product];
    if (release == null) return;
    _installingProduct = product;
    _installProgress = 0;
    _contentError = null;
    _selected = product;
    _selectRememberedExam();
    notifyListeners();
    await _preferences.setString(_productKey, product.id);
    try {
      await _installer.install(
        product,
        release,
        replaceExisting: reinstall,
        onProgress: (progress) {
          _installProgress = progress;
          notifyListeners();
        },
      );
      QuestionRepository.clearCaches();
      await refresh();
      if (!isAvailable(product)) {
        throw const ContentPackInstallException(
          'The downloaded content pack could not be activated.',
        );
      }
    } on ContentPackInstallException catch (error) {
      _contentError = error.message;
    } catch (_) {
      _contentError = 'The content pack could not be installed. The existing databases were not changed.';
    } finally {
      _installingProduct = null;
      _installProgress = 0;
      notifyListeners();
    }
  }

  Future<void> select(CertificationProduct? product) async {
    _selected = product;
    _selectRememberedExam();
    _configureRepository();
    notifyListeners();
    if (product == null) {
      await _preferences.remove(_productKey);
    } else {
      await _preferences.setString(_productKey, product.id);
    }
  }

  Future<void> selectExam(ExamDefinition exam) async {
    if (_selected?.exams.contains(exam) != true ||
        !_paths.containsKey(exam.code)) {
      return;
    }
    _selectedExam = exam;
    _configureRepository();
    notifyListeners();
    await _preferences.setString(_examKey, exam.code);
  }

  void _selectRememberedExam() {
    final available =
        _selected?.exams
            .where((exam) => _paths.containsKey(exam.code))
            .toList() ??
        [];
    if (available.isEmpty) {
      _selectedExam = null;
      return;
    }
    final remembered = _preferences.getString(_examKey);
    _selectedExam =
        available.where((exam) => exam.code == remembered).firstOrNull ??
        available.first;
  }

  void _configureRepository() {
    QuestionRepository.configure(
      databasePath: selectedDatabasePath,
      exam: _selectedExam,
    );
  }
}

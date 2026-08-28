class ExamDefinition {
  const ExamDefinition({
    required this.code,
    required this.contentRelativePath,
    required this.durationMinutes,
    this.maxQuestions = 90,
  });

  final String code;
  final String contentRelativePath;
  final int durationMinutes;
  final int maxQuestions;

  String get assetPath => 'data/content/$contentRelativePath/questions.sqlite';
}

enum CertificationProduct {
  aPlus('a-plus', 'A+', [
    ExamDefinition(
      code: '220-1201',
      contentRelativePath: 'a-plus/220-1201',
      durationMinutes: 90,
    ),
    ExamDefinition(
      code: '220-1202',
      contentRelativePath: 'a-plus/220-1202',
      durationMinutes: 90,
    ),
  ]),
  projectPlus('project-plus', 'Project+', [
    ExamDefinition(
      code: 'PK0-005',
      contentRelativePath: 'project-plus/PK0-005',
      durationMinutes: 90,
    ),
  ]),
  networkPlus('network-plus', 'Network+', [
    ExamDefinition(
      code: 'N10-009',
      contentRelativePath: 'network-plus/N10-009',
      durationMinutes: 90,
    ),
  ]),
  securityPlus('security-plus', 'Security+', [
    ExamDefinition(
      code: 'SY0-701',
      contentRelativePath: 'security-plus/SY0-701',
      durationMinutes: 90,
    ),
  ]),
  cloudPlus('cloud-plus', 'Cloud+', [
    ExamDefinition(
      code: 'CV0-004',
      contentRelativePath: 'cloud-plus/CV0-004',
      durationMinutes: 90,
    ),
  ]),
  linuxPlus('linux-plus', 'Linux+', [
    ExamDefinition(
      code: 'XK0-006',
      contentRelativePath: 'linux-plus/XK0-006',
      durationMinutes: 90,
    ),
  ]),
  serverPlus('server-plus', 'Server+', [
    ExamDefinition(
      code: 'SK0-005',
      contentRelativePath: 'server-plus/SK0-005',
      durationMinutes: 90,
    ),
  ]),
  penTestPlus('pentest-plus', 'PenTest+', [
    ExamDefinition(
      code: 'PT0-003',
      contentRelativePath: 'pentest-plus/PT0-003',
      durationMinutes: 165,
    ),
  ]),
  cysaPlus('cysa-plus', 'CySA+', [
    ExamDefinition(
      code: 'CS0-004',
      contentRelativePath: 'cysa-plus/CS0-004',
      durationMinutes: 165,
      maxQuestions: 85,
    ),
  ]);

  const CertificationProduct(this.id, this.displayName, this.exams);

  final String id;
  final String displayName;
  final List<ExamDefinition> exams;

  static CertificationProduct? fromId(String? id) {
    if (id == null) return null;
    for (final product in values) {
      if (product.id == id) return product;
    }
    return null;
  }
}

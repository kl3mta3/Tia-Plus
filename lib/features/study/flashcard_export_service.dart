import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:archive/archive_io.dart';
import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/questions/study_question.dart';
import '../../core/questions/question_repository.dart';

enum FlashcardExportFormat { html, pdf, powerPoint }

/// Matches [getSaveLocation]'s signature — the seam [FlashcardExportService
/// .saveWithDialog] uses to ask where to save. Production code never passes
/// one (the default calls the real dialog); tests substitute a fake so the
/// save-dialog interaction is a plain, directly-callable function rather
/// than something that has to be driven through a widget tree, a
/// `PopupMenuButton`, and a fake OS dialog to exercise at all.
typedef SaveLocationChooser =
    Future<FileSaveLocation?> Function({
      required String suggestedName,
      required List<XTypeGroup> acceptedTypeGroups,
    });

class FlashcardExportService {
  static String get _examCode => QuestionRepository.activeExam?.code ?? 'Study';
  static String get _title => 'Tia+ $_examCode Flashcards';
  static String get _fileCode =>
      _examCode.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');

  /// Writes the export to a directory the caller picks (or, absent one, the
  /// OS documents folder under a fixed `Tia+ Exports` subfolder). Kept for
  /// callers — tests, or any future non-interactive export — that genuinely
  /// want a fixed destination; the interactive "Download flashcards" button
  /// uses [buildBytes] plus a native save dialog instead, so the person
  /// exporting chooses where the file goes rather than it landing
  /// unannounced in their Documents folder.
  static Future<String> export(
    List<StudyQuestion> cards,
    FlashcardExportFormat format, {
    Directory? outputDirectory,
  }) async {
    final documents = outputDirectory == null
        ? await getApplicationDocumentsDirectory()
        : null;
    final directory =
        outputDirectory ??
        Directory('${documents!.path}${Platform.pathSeparator}Tia+ Exports');
    await directory.create(recursive: true);
    final (fileName, bytes) = await buildBytes(cards, format);
    final file = File('${directory.path}${Platform.pathSeparator}$fileName');
    await file.writeAsBytes(bytes);
    return file.path;
  }

  /// The interactive path: builds the export, asks where to save it via a
  /// native save dialog, and writes it there. Returns the final saved path,
  /// or null if the dialog was cancelled — cancelling is not a failure.
  ///
  /// [chooseLocation] defaults to the real dialog ([getSaveLocation]); pass
  /// a fake in tests to control the result without a real OS window.
  static Future<String?> saveWithDialog(
    List<StudyQuestion> cards,
    FlashcardExportFormat format, {
    SaveLocationChooser chooseLocation = _defaultChooseLocation,
  }) async {
    final (fileName, bytes) = await buildBytes(cards, format);
    final location = await chooseLocation(
      suggestedName: fileName,
      acceptedTypeGroups: [typeGroupFor(format)],
    );
    if (location == null) return null;
    var path = location.path;
    // Some platforms (notably Windows) hand back a bare path with no
    // extension when the user typed a name without one; add it back so the
    // file actually opens in the app that made it.
    final extension = fileName.split('.').last;
    if (!path.toLowerCase().endsWith('.$extension')) {
      path = '$path.$extension';
    }
    await File(path).writeAsBytes(bytes);
    return path;
  }

  static Future<FileSaveLocation?> _defaultChooseLocation({
    required String suggestedName,
    required List<XTypeGroup> acceptedTypeGroups,
  }) => getSaveLocation(
    suggestedName: suggestedName,
    acceptedTypeGroups: acceptedTypeGroups,
  );

  static XTypeGroup typeGroupFor(FlashcardExportFormat format) =>
      switch (format) {
        FlashcardExportFormat.html => const XTypeGroup(
          label: 'HTML',
          extensions: ['html'],
        ),
        FlashcardExportFormat.pdf => const XTypeGroup(
          label: 'PDF',
          extensions: ['pdf'],
        ),
        FlashcardExportFormat.powerPoint => const XTypeGroup(
          label: 'PowerPoint',
          extensions: ['pptx'],
        ),
      };

  /// Generates the export's content in memory: a suggested file name and its
  /// bytes, without deciding — or writing to — any location. What both
  /// [export] and [saveWithDialog] are built on.
  static Future<(String, List<int>)> buildBytes(
    List<StudyQuestion> cards,
    FlashcardExportFormat format,
  ) async {
    return switch (format) {
      FlashcardExportFormat.html => (
        'tia-plus-$_fileCode-flashcards.html',
        utf8.encode(_htmlContent(cards)),
      ),
      FlashcardExportFormat.pdf => (
        'tia-plus-$_fileCode-flashcards.pdf',
        await _pdfBytes(cards),
      ),
      FlashcardExportFormat.powerPoint => (
        'tia-plus-$_fileCode-flashcards.pptx',
        _powerPointBytes(cards),
      ),
    };
  }

  /// One card on screen at a time, with Back / Flip / Next controls and
  /// arrow-key navigation — matching how the in-app flashcard view actually
  /// works. The previous version laid every card out at once in a fixed-
  /// height grid, which cut text off inside tiny scrollable boxes the
  /// moment a card's content ran long; opening it looked nothing like
  /// studying in the app.
  static String _htmlContent(List<StudyQuestion> cards) {
    final data = cards
        .map(
          (card) => {
            'objective': card.objective,
            'stem': const HtmlEscape().convert(card.stem),
            'options': card.options
                .map(
                  (option) => {
                    'key': const HtmlEscape().convert(option.key),
                    'text': const HtmlEscape().convert(option.text),
                  },
                )
                .toList(),
            'answer': const HtmlEscape().convert(card.correctAnswerText),
            'explanation': const HtmlEscape().convert(card.explanation),
          },
        )
        .toList();
    // Safe embedding of JSON inside a <script> block: without this, a
    // question or explanation containing the literal text "</script>"
    // would terminate the script early and corrupt the page.
    final cardsJson = jsonEncode(data)
        .replaceAll('<', '\\u003C')
        .replaceAll('>', '\\u003E')
        .replaceAll('&', '\\u0026');
    return '''<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>$_title</title><style>
:root{color-scheme:dark}
*{box-sizing:border-box}
body{margin:0;min-height:100vh;display:flex;flex-direction:column;align-items:center;padding:32px 20px;font:16px/1.55 system-ui,sans-serif;background:#10131c;color:#f5f6ff}
h1{margin:0 0 6px;font-size:1.4rem;text-align:center}
.progress{color:#b9c3ff;margin-bottom:22px}
.stage{width:100%;max-width:720px;perspective:1600px}
.card{position:relative;width:100%;min-height:420px;cursor:pointer}
.inner{position:relative;width:100%;height:100%;min-height:420px;transition:transform .5s;transform-style:preserve-3d}
.card.flipped .inner{transform:rotateY(180deg)}
.face{position:absolute;inset:0;box-sizing:border-box;padding:30px;border:1px solid #6573b8;border-radius:22px;background:#20263a;backface-visibility:hidden;overflow:auto;display:flex;flex-direction:column;justify-content:center}
.face.back{transform:rotateY(180deg);background:#263c35}
.face small{color:#b9c3ff;display:block;margin-bottom:8px}
.choices{list-style:none;padding:0;margin:16px 0 0;text-align:left}
.choices li{margin:8px 0}
.hint{margin-top:18px;text-align:center;color:#9aa3c9;font-size:.9rem}
.controls{display:flex;align-items:center;gap:16px;margin-top:26px}
button{font:inherit;cursor:pointer;border:none;border-radius:999px;color:#f5f6ff}
.nav{width:44px;height:44px;background:#20263a;border:1px solid #3a4266;font-size:1.1rem}
.nav:disabled{opacity:.35;cursor:default}
.flip-btn{padding:10px 22px;background:#4867d6;font-weight:600}
</style></head>
<body>
<h1>$_title</h1>
<div class="progress" id="progress"></div>
<div class="stage">
  <div class="card" id="card" tabindex="0">
    <div class="inner">
      <section class="face front" id="front"></section>
      <section class="face back" id="back"></section>
    </div>
  </div>
</div>
<div class="controls">
  <button class="nav" id="prev" aria-label="Previous card">&larr;</button>
  <button class="flip-btn" id="flip">Flip card</button>
  <button class="nav" id="next" aria-label="Next card">&rarr;</button>
</div>
<script>
var CARDS = $cardsJson;
var index = 0;
var flipped = false;
var cardEl = document.getElementById('card');
var frontEl = document.getElementById('front');
var backEl = document.getElementById('back');
var progressEl = document.getElementById('progress');
var prevBtn = document.getElementById('prev');
var nextBtn = document.getElementById('next');
var flipBtn = document.getElementById('flip');

function render() {
  var card = CARDS[index];
  progressEl.textContent = 'Card ' + (index + 1) + ' of ' + CARDS.length + ', Objective ' + card.objective;
  var choices = card.options.map(function (o) {
    return '<li><strong>' + o.key + '.</strong> ' + o.text + '</li>';
  }).join('');
  frontEl.innerHTML = '<small>Objective ' + card.objective + '</small><h2>' + card.stem + '</h2>'
    + '<ul class="choices">' + choices + '</ul><p class="hint">Click the card or press Enter to flip</p>';
  backEl.innerHTML = '<small>Answer</small><h2>' + card.answer + '</h2><p>' + card.explanation + '</p>';
  cardEl.classList.toggle('flipped', flipped);
  prevBtn.disabled = index === 0;
  nextBtn.disabled = index === CARDS.length - 1;
}

function goTo(newIndex) {
  if (newIndex < 0 || newIndex >= CARDS.length) return;
  index = newIndex;
  flipped = false;
  render();
}

function toggleFlip() {
  flipped = !flipped;
  render();
}

cardEl.addEventListener('click', toggleFlip);
cardEl.addEventListener('keydown', function (e) {
  if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); toggleFlip(); }
});
flipBtn.addEventListener('click', function (e) { e.stopPropagation(); toggleFlip(); });
prevBtn.addEventListener('click', function (e) { e.stopPropagation(); goTo(index - 1); });
nextBtn.addEventListener('click', function (e) { e.stopPropagation(); goTo(index + 1); });
document.addEventListener('keydown', function (e) {
  if (e.key === 'ArrowLeft') goTo(index - 1);
  if (e.key === 'ArrowRight') goTo(index + 1);
});

render();
</script>
</body></html>''';
  }

  static Future<List<int>> _pdfBytes(List<StudyQuestion> cards) async {
    final document = pw.Document();
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(42),
        build: (context) => [
          pw.Header(level: 0, child: pw.Text(_title)),
          for (var index = 0; index < cards.length; index++) ...[
            pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 18),
              padding: const pw.EdgeInsets.all(18),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'Card ${index + 1}, Objective ${cards[index].objective}',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                  ),
                  pw.SizedBox(height: 10),
                  pw.Text(
                    cards[index].stem,
                    style: const pw.TextStyle(fontSize: 14),
                  ),
                  pw.SizedBox(height: 8),
                  for (final option in cards[index].options)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(bottom: 4),
                      child: pw.Text('${option.key}. ${option.text}'),
                    ),
                  pw.Divider(),
                  pw.Text(
                    'Answer: ${cards[index].correctAnswerText}',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                  ),
                  pw.SizedBox(height: 6),
                  pw.Text(cards[index].explanation),
                ],
              ),
            ),
          ],
        ],
      ),
    );
    return document.save();
  }

  static List<int> _powerPointBytes(List<StudyQuestion> cards) {
    final archive = Archive();
    final slideCount = cards.length * 2;
    void add(String name, String value) =>
        archive.addFile(ArchiveFile.string(name, value));
    add('[Content_Types].xml', _contentTypes(slideCount));
    add('_rels/.rels', _packageRelationships);
    add('ppt/presentation.xml', _presentation(slideCount));
    add(
      'ppt/_rels/presentation.xml.rels',
      _presentationRelationships(slideCount),
    );
    add('ppt/slideMasters/slideMaster1.xml', _slideMaster);
    add(
      'ppt/slideMasters/_rels/slideMaster1.xml.rels',
      _slideMasterRelationships,
    );
    add('ppt/slideLayouts/slideLayout1.xml', _slideLayout);
    add(
      'ppt/slideLayouts/_rels/slideLayout1.xml.rels',
      _slideLayoutRelationships,
    );
    add('ppt/theme/theme1.xml', _theme.replaceAll('Project++', 'Tia+'));
    for (var index = 0; index < cards.length; index++) {
      final questionSlide = index * 2 + 1;
      final answerSlide = questionSlide + 1;
      add(
        'ppt/slides/slide$questionSlide.xml',
        _slide(
          'Question ${index + 1}',
          '${cards[index].stem}\n\n${_choicesText(cards[index])}',
          false,
        ),
      );
      add(
        'ppt/slides/slide$answerSlide.xml',
        _slide(
          'Answer ${index + 1}',
          '${cards[index].correctAnswerText}\n\n${cards[index].explanation}',
          true,
        ),
      );
      add('ppt/slides/_rels/slide$questionSlide.xml.rels', _slideRelationships);
      add('ppt/slides/_rels/slide$answerSlide.xml.rels', _slideRelationships);
    }
    return ZipEncoder().encodeBytes(archive);
  }

  static String _xml(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  static String _choicesText(StudyQuestion card) =>
      card.options.map((option) => '${option.key}. ${option.text}').join('\n');

  static String _contentTypes(int count) =>
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/><Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/><Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/><Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>${List.generate(count, (i) => '<Override PartName="/ppt/slides/slide${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>').join()}</Types>''';

  static const _packageRelationships =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/></Relationships>''';

  static String _presentation(int count) =>
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"><p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst><p:sldIdLst>${List.generate(count, (i) => '<p:sldId id="${256 + i}" r:id="rId${i + 2}"/>').join()}</p:sldIdLst><p:sldSz cx="12192000" cy="6858000"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>''';

  static String _presentationRelationships(int count) =>
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="slideMasters/slideMaster1.xml"/>${List.generate(count, (i) => '<Relationship Id="rId${i + 2}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide${i + 1}.xml"/>').join()}</Relationships>''';

  static String _slide(String title, String body, bool flip) =>
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"><p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/><p:sp><p:nvSpPr><p:cNvPr id="2" name="Card text"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x="700000" y="600000"/><a:ext cx="10800000" cy="5600000"/></a:xfrm><a:prstGeom prst="roundRect"><a:avLst/></a:prstGeom><a:solidFill><a:srgbClr val="E9ECFA"/></a:solidFill></p:spPr><p:txBody><a:bodyPr anchor="ctr"/><a:lstStyle/><a:p><a:r><a:rPr lang="en-US" sz="2800" b="1"/><a:t>${_xml(title)}</a:t></a:r></a:p><a:p><a:r><a:rPr lang="en-US" sz="1800"/><a:t>${_xml(body)}</a:t></a:r></a:p></p:txBody></p:sp></p:spTree></p:cSld>${flip ? '<p:transition spd="med"><p:flip dir="l"/></p:transition>' : ''}</p:sld>''';

  static const _slideRelationships =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/></Relationships>''';

  static const _slideMaster =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sldMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"><p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/></p:spTree></p:cSld><p:clrMap accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" bg1="lt1" bg2="lt2" folHlink="folHlink" hlink="hlink" tx1="dk1" tx2="dk2"/><p:sldLayoutIdLst><p:sldLayoutId id="1" r:id="rId1"/></p:sldLayoutIdLst><p:txStyles><p:titleStyle/><p:bodyStyle/><p:otherStyle/></p:txStyles></p:sldMaster>''';

  static const _slideMasterRelationships =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="../theme/theme1.xml"/></Relationships>''';

  static const _slideLayout =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sldLayout xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" type="blank"><p:cSld name="Blank"><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/></p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>''';

  static const _slideLayoutRelationships =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="../slideMasters/slideMaster1.xml"/></Relationships>''';

  static const _theme =
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="Project++"><a:themeElements><a:clrScheme name="Project++"><a:dk1><a:srgbClr val="171A24"/></a:dk1><a:lt1><a:srgbClr val="FFFFFF"/></a:lt1><a:dk2><a:srgbClr val="26304A"/></a:dk2><a:lt2><a:srgbClr val="E9ECFA"/></a:lt2><a:accent1><a:srgbClr val="4867D6"/></a:accent1><a:accent2><a:srgbClr val="2D8068"/></a:accent2><a:accent3><a:srgbClr val="8055B8"/></a:accent3><a:accent4><a:srgbClr val="B87333"/></a:accent4><a:accent5><a:srgbClr val="377C9D"/></a:accent5><a:accent6><a:srgbClr val="9B4D68"/></a:accent6><a:hlink><a:srgbClr val="0000FF"/></a:hlink><a:folHlink><a:srgbClr val="800080"/></a:folHlink></a:clrScheme><a:fontScheme name="Project++"><a:majorFont><a:latin typeface="Aptos Display"/></a:majorFont><a:minorFont><a:latin typeface="Aptos"/></a:minorFont></a:fontScheme><a:fmtScheme name="Project++"><a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:fillStyleLst><a:lnStyleLst><a:ln w="6350"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst><a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst><a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:bgFillStyleLst></a:fmtScheme></a:themeElements></a:theme>''';
}

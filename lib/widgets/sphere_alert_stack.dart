import 'dart:async';

import 'package:flutter/material.dart';

import '../core/alerts/sphere_alert_service.dart';

class SphereAlertLayout extends StatefulWidget {
  const SphereAlertLayout({super.key, required this.child});

  final Widget child;

  @override
  State<SphereAlertLayout> createState() => _SphereAlertLayoutState();
}

class _SphereAlertLayoutState extends State<SphereAlertLayout> {
  final _service = SphereAlertService();
  final _dismissed = <String>{};
  List<SphereAlert> _alerts = const [];
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    _timer = Timer.periodic(const Duration(minutes: 5), (_) {
      unawaited(_refresh());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final alerts = await _service.fetchAll();
    if (!mounted) return;
    setState(() => _alerts = alerts);
  }

  SphereAlert? _alertForSlot(int slot) {
    for (final alert in _alerts) {
      if (alert.slot == slot && !_dismissed.contains(alert.identity)) {
        return alert;
      }
    }
    return null;
  }

  void _dismiss(SphereAlert alert) {
    setState(() => _dismissed.add(alert.identity));
  }

  @override
  Widget build(BuildContext context) {
    final top = _alertForSlot(1);
    final modal = _alertForSlot(2);
    final bottom = _alertForSlot(3);

    return Column(
      children: [
        if (top != null)
          _SphereAlertBanner(
            alert: top,
            onDismiss: top.dismissible ? () => _dismiss(top) : null,
          ),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(child: widget.child),
              if (modal != null) ...[
                const Positioned.fill(child: _ModalScrim()),
                Positioned.fill(
                  child: Center(
                    child: _SphereAlertModal(
                      alert: modal,
                      onDismiss: modal.dismissible
                          ? () => _dismiss(modal)
                          : null,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (bottom != null)
          _SphereAlertBanner(
            alert: bottom,
            onDismiss: bottom.dismissible ? () => _dismiss(bottom) : null,
          ),
      ],
    );
  }
}

class _AlertStyle {
  const _AlertStyle({
    required this.background,
    required this.border,
    required this.text,
    required this.label,
  });

  final Color background;
  final Color border;
  final Color text;
  final String label;
}

const _styles = [
  _AlertStyle(
    background: Color(0xffe6f1fb),
    border: Color(0xff185fa5),
    text: Color(0xff042c53),
    label: 'Info',
  ),
  _AlertStyle(
    background: Color(0xffeaf3de),
    border: Color(0xff3b6d11),
    text: Color(0xff173404),
    label: 'Notice',
  ),
  _AlertStyle(
    background: Color(0xfffaeeda),
    border: Color(0xff854f0b),
    text: Color(0xff412402),
    label: 'Warning',
  ),
  _AlertStyle(
    background: Color(0xfffaece7),
    border: Color(0xff993c1d),
    text: Color(0xff4a1b0c),
    label: 'Alert',
  ),
  _AlertStyle(
    background: Color(0xfffcebeb),
    border: Color(0xffa32d2d),
    text: Color(0xff501313),
    label: 'Critical',
  ),
];

class _SphereAlertBanner extends StatelessWidget {
  const _SphereAlertBanner({required this.alert, required this.onDismiss});

  final SphereAlert alert;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final style = _styles[alert.level];
    final accent = Theme.of(context).colorScheme.primary;
    return Semantics(
      liveRegion: true,
      label: '${style.label}: ${alert.message}',
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 62),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              Color.lerp(style.background, accent, 0.14)!,
              style.background,
              Color.lerp(style.background, const Color(0xff00b8f0), 0.12)!,
            ],
          ),
          border: Border.symmetric(
            horizontal: BorderSide(color: style.border, width: 1.2),
          ),
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: 0.18),
              blurRadius: 18,
              spreadRadius: 1,
            ),
          ],
        ),
        child: Row(
          children: [
            SizedBox(
              width: 104,
              child: Align(
                alignment: Alignment.centerLeft,
                child: _SeverityPill(style: style),
              ),
            ),
            Expanded(
              child: Center(
                child: _ScrollingMessage(alert: alert, color: style.text),
              ),
            ),
            SizedBox(
              width: 104,
              child: Align(
                alignment: Alignment.centerRight,
                child: onDismiss == null
                    ? const SizedBox.shrink()
                    : IconButton(
                        tooltip: 'Dismiss alert',
                        onPressed: onDismiss,
                        visualDensity: VisualDensity.compact,
                        icon: Icon(Icons.close, color: style.text, size: 21),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModalScrim extends StatelessWidget {
  const _ModalScrim();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).brightness == Brightness.dark
          ? Colors.black.withValues(alpha: 0.58)
          : const Color(0xff171124).withValues(alpha: 0.28),
    );
  }
}

class _SphereAlertModal extends StatelessWidget {
  const _SphereAlertModal({required this.alert, required this.onDismiss});

  final SphereAlert alert;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final style = _styles[alert.level];
    final primary = Theme.of(context).colorScheme.primary;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      scopesRoute: true,
      liveRegion: true,
      label: '${style.label}: ${alert.message}',
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Container(
          width: double.infinity,
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 26),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: dark
                  ? [
                      const Color(0xff12131b),
                      Color.lerp(const Color(0xff181824), primary, 0.22)!,
                      Color.lerp(const Color(0xff30134f), primary, 0.3)!,
                    ]
                  : [
                      Color.lerp(Colors.white, style.background, 0.3)!,
                      Color.lerp(style.background, primary, 0.12)!,
                      Color.lerp(const Color(0xfff4edff), primary, 0.18)!,
                    ],
              stops: const [0, 0.56, 1],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: Color.lerp(style.border, primary, 0.3)!,
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: primary.withValues(alpha: 0.34),
                blurRadius: 42,
                spreadRadius: 5,
              ),
              const BoxShadow(
                color: Colors.black38,
                blurRadius: 28,
                offset: Offset(0, 14),
              ),
            ],
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: Center(
                    child: Opacity(
                      opacity: dark ? 0.07 : 0.055,
                      child: Image.asset(
                        'assets/tia_logo.png',
                        width: 210,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(38, 58, 38, 28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 116),
                  child: Center(
                    child: SelectableText(
                      alert.message,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: dark ? Colors.white : style.text,
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(left: 0, top: 0, child: _SeverityPill(style: style)),
              if (onDismiss != null)
                Positioned(
                  right: 0,
                  top: 0,
                  child: IconButton.filledTonal(
                    tooltip: 'Dismiss alert',
                    onPressed: onDismiss,
                    icon: const Icon(Icons.close),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SeverityPill extends StatelessWidget {
  const _SeverityPill({required this.style});

  final _AlertStyle style;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            style.background,
            Color.lerp(style.background, style.border, 0.16)!,
          ],
        ),
        border: Border.all(color: style.border),
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(color: style.border.withValues(alpha: 0.16), blurRadius: 8),
        ],
      ),
      child: Text(
        style.label.toUpperCase(),
        style: TextStyle(
          color: style.text,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.7,
        ),
      ),
    );
  }
}

class _ScrollingMessage extends StatefulWidget {
  const _ScrollingMessage({required this.alert, required this.color});

  final SphereAlert alert;
  final Color color;

  @override
  State<_ScrollingMessage> createState() => _ScrollingMessageState();
}

class _ScrollingMessageState extends State<_ScrollingMessage> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (!_scrollController.hasClients) return;
    final extent = _scrollController.position.maxScrollExtent;
    if (extent <= 0 && !widget.alert.forceScroll) return;
    await _scrollController.animateTo(
      extent,
      duration: Duration(
        milliseconds: (widget.alert.message.length * 50).clamp(2000, 12000),
      ),
      curve: Curves.linear,
    );
  }

  void _reset() {
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => unawaited(_start()),
      onExit: (_) => _reset(),
      child: GestureDetector(
        onTap: () {
          _reset();
          unawaited(_start());
        },
        child: SingleChildScrollView(
          controller: _scrollController,
          scrollDirection: Axis.horizontal,
          child: Text(
            widget.alert.message,
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: widget.color,
              fontSize: 15,
              fontWeight: FontWeight.w500,
              height: 1.4,
            ),
          ),
        ),
      ),
    );
  }
}

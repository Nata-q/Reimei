import 'package:material_ui/material_ui.dart';

import '../../core/models/ticker_message.dart';

/// Bandeau d'information défilant, en boucle horizontale.
///
/// Les [messages] viennent du provider : défauts locaux aujourd'hui,
/// mesh ou saisie manuelle plus tard.
class InfoTicker extends StatefulWidget {
  const InfoTicker({required this.messages, super.key});

  final List<TickerMessage> messages;

  @override
  State<InfoTicker> createState() => _InfoTickerState();
}

class _InfoTickerState extends State<InfoTicker>
    with SingleTickerProviderStateMixin {
  static const _pixelsPerSecond = 42.0;
  static const _gap = '     •     ';

  late final AnimationController _controller;
  final _segmentKey = GlobalKey();
  var _segmentWidth = 0.0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  void didUpdateWidget(covariant InfoTicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameTexts(oldWidget.messages, widget.messages)) {
      _segmentWidth = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _sameTexts(List<TickerMessage> a, List<TickerMessage> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].text != b[i].text) return false;
    }
    return true;
  }

  void _measure() {
    if (!mounted) return;
    final box = _segmentKey.currentContext?.findRenderObject() as RenderBox?;
    final width = box?.size.width ?? 0;
    if (width <= 0) return;

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    setState(() => _segmentWidth = width);

    if (reduceMotion) {
      _controller.stop();
      _controller.value = 0;
      return;
    }

    final seconds = width / _pixelsPerSecond;
    _controller
      ..duration = Duration(
        milliseconds: (seconds * 1000).round().clamp(4000, 60000),
      )
      ..repeat();
  }

  String get _line {
    final texts = widget.messages
        .map((message) => message.text.trim())
        .where((text) => text.isNotEmpty)
        .toList();
    if (texts.isEmpty) return 'Restez informés – Mode hors réseau actif';
    return '${texts.join(_gap)}$_gap';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(
      color: const Color(0xFFE6E8EC),
      fontWeight: FontWeight.w500,
      height: 1.2,
    );

    return Semantics(
      label: 'Informations : ${widget.messages.map((m) => m.text).join('. ')}',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFF1C2430),
          border: Border.symmetric(
            horizontal: BorderSide(
              color: theme.colorScheme.outline.withValues(alpha: 0.55),
            ),
          ),
        ),
        child: SizedBox(
          height: 40,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 12, right: 10),
                child: Text(
                  'INFO',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              Expanded(
                child: ClipRect(
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, child) {
                      final dx = _segmentWidth == 0
                          ? 0.0
                          : -_controller.value * _segmentWidth;
                      return Transform.translate(
                        offset: Offset(dx, 0),
                        child: child,
                      );
                    },
                    child: OverflowBox(
                      alignment: Alignment.centerLeft,
                      minWidth: 0,
                      maxWidth: double.infinity,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _TickerSegment(
                            key: _segmentKey,
                            text: _line,
                            style: style,
                          ),
                          ExcludeSemantics(
                            child: _TickerSegment(text: _line, style: style),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TickerSegment extends StatelessWidget {
  const _TickerSegment({required this.text, required this.style, super.key});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text(
        text,
        maxLines: 1,
        softWrap: false,
        style: style,
      ),
    );
  }
}

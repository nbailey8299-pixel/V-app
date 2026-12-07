import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const kTeal = Color(0xFF14E8C0);
const kMuted = Color(0xFF9A9A9A);
const kFieldFill = Color(0xFF0B0B0B);
const kFieldBorder = Color(0xFF2E2E2E);

// ---------------------------------------------------------------------------
// Page frame: pure black + glowing streaks, logo, back button
// ---------------------------------------------------------------------------
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.children, this.showBack = true});
  final List<Widget> children;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height;
    return Scaffold(
      backgroundColor: Colors.black,
      body: CustomPaint(
        painter: _StreakPainter(),
        child: SafeArea(
          child: Stack(children: [
            SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(height: h * 0.13),
                  const Center(child: VMark()),
                  SizedBox(height: h * 0.09),
                  ...children,
                  const SizedBox(height: 40),
                ],
              ),
            ),
            if (showBack)
              Positioned(left: 16, top: 12, child: const _BackBtn()),
          ]),
        ),
      ),
    );
  }
}

class _BackBtn extends StatelessWidget {
  const _BackBtn();
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).maybePop(),
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: kFieldFill,
          border: Border.all(color: kFieldBorder),
        ),
        child: const Icon(Icons.chevron_left, color: Colors.white, size: 28),
      ),
    );
  }
}

// Streaks: bright glowing line + dim inner line in top-left and bottom-right,
// faint band + soft glow on the right side. Everything else stays black.
class _StreakPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;

    void fill(Path p, Rect r, Alignment a, Alignment b, double alpha) {
      c.drawPath(
        p,
        Paint()
          ..shader = LinearGradient(
            begin: a,
            end: b,
            colors: [kTeal.withOpacity(alpha), kTeal.withOpacity(0)],
          ).createShader(r),
      );
    }

    void glowLine(Offset a, Offset b, double glow) {
      if (glow > 0) {
        c.drawLine(
          a,
          b,
          Paint()
            ..color = kTeal.withOpacity(glow)
            ..strokeWidth = 7
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
        );
      }
      c.drawLine(
        a,
        b,
        Paint()
          ..color = kTeal
          ..strokeWidth = glow > 0 ? 2.2 : 1.2,
      );
    }

    // ---- top-left
    final tlWide = Path()
      ..moveTo(0, 0)
      ..lineTo(w * 0.47, 0)
      ..lineTo(w * 0.27, h * 0.095)
      ..lineTo(0, h * 0.17)
      ..close();
    fill(tlWide, Rect.fromLTWH(0, 0, w * 0.47, h * 0.17), Alignment.topLeft,
        Alignment.bottomRight, 0.10);
    final tl = Path()
      ..moveTo(0, 0)
      ..lineTo(w * 0.29, 0)
      ..lineTo(0, h * 0.19)
      ..close();
    fill(tl, Rect.fromLTWH(0, 0, w * 0.29, h * 0.19), Alignment.topLeft,
        Alignment.bottomRight, 0.30);
    glowLine(Offset(0, h * 0.19), Offset(w * 0.29, 0), 0.55);
    glowLine(Offset(0, h * 0.165), Offset(w * 0.17, h * 0.095), 0);

    // ---- right side band + soft glow (very faint)
    final mid = Path()
      ..moveTo(w, h * 0.21)
      ..lineTo(w, h * 0.52)
      ..lineTo(w * 0.66, h * 0.44)
      ..close();
    fill(mid, Rect.fromLTWH(w * 0.66, h * 0.21, w * 0.34, h * 0.31),
        Alignment.centerRight, Alignment.centerLeft, 0.07);
    c.drawCircle(
      Offset(w, h * 0.48),
      w * 0.28,
      Paint()
        ..shader = RadialGradient(colors: [
          kTeal.withOpacity(0.12),
          kTeal.withOpacity(0),
        ]).createShader(
            Rect.fromCircle(center: Offset(w, h * 0.48), radius: w * 0.28)),
    );

    // ---- bottom-right
    final brWide = Path()
      ..moveTo(w * 0.45, h)
      ..lineTo(w, h * 0.74)
      ..lineTo(w, h * 0.81)
      ..lineTo(w * 0.68, h)
      ..close();
    fill(brWide, Rect.fromLTWH(w * 0.45, h * 0.74, w * 0.55, h * 0.26),
        Alignment.bottomRight, Alignment.topLeft, 0.07);
    final br = Path()
      ..moveTo(w * 0.68, h)
      ..lineTo(w, h)
      ..lineTo(w, h * 0.807)
      ..close();
    fill(br, Rect.fromLTWH(w * 0.68, h * 0.807, w * 0.32, h * 0.193),
        Alignment.bottomRight, Alignment.topLeft, 0.30);
    glowLine(Offset(w * 0.68, h), Offset(w, h * 0.807), 0.55);
    glowLine(Offset(w * 0.75, h), Offset(w, h * 0.845), 0);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// ---------------------------------------------------------------------------
// Simple V mark. Swap for your own VLogo widget later if you prefer.
// ---------------------------------------------------------------------------
class VMark extends StatelessWidget {
  const VMark({super.key});
  @override
  Widget build(BuildContext context) =>
      const SizedBox(width: 68, height: 50, child: CustomPaint(painter: _VPainter()));
}

class _VPainter extends CustomPainter {
  const _VPainter();
  @override
  void paint(Canvas c, Size s) {
    final sx = s.width / 110, sy = s.height / 80;
    Offset p(double x, double y) => Offset(x * sx, y * sy);
    final left = Path()
      ..moveTo(p(0, 0).dx, p(0, 0).dy)
      ..lineTo(p(28, 0).dx, p(28, 0).dy)
      ..lineTo(p(60, 62).dx, p(60, 62).dy)
      ..lineTo(p(55, 80).dx, p(55, 80).dy)
      ..close();
    final right = Path()
      ..moveTo(p(110, 0).dx, p(110, 0).dy)
      ..lineTo(p(86, 0).dx, p(86, 0).dy)
      ..lineTo(p(58, 58).dx, p(58, 58).dy)
      ..lineTo(p(55, 80).dx, p(55, 80).dy)
      ..close();
    c.drawPath(right, Paint()..color = const Color(0xFF9E9E9E));
    c.drawPath(left, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// ---------------------------------------------------------------------------
// Title: white text + teal highlighted word, then subtitle
// ---------------------------------------------------------------------------
class AuthTitle extends StatelessWidget {
  const AuthTitle({
    super.key,
    required this.white,
    required this.teal,
    required this.sub,
    this.highlight,
  });
  final String white, teal, sub;
  final String? highlight;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text.rich(TextSpan(children: [
        TextSpan(text: '$white ', style: const TextStyle(color: Colors.white)),
        TextSpan(text: teal, style: const TextStyle(color: kTeal)),
      ]), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w500)),
      const SizedBox(height: 10),
      Text(sub, style: const TextStyle(color: kMuted, fontSize: 15, height: 1.35)),
      if (highlight != null) ...[
        const SizedBox(height: 4),
        Text(highlight!,
            style: const TextStyle(
                color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
      ],
    ]);
  }
}

// ---------------------------------------------------------------------------
// Pill text field: grey outline normally, teal outline + glow when focused
// ---------------------------------------------------------------------------
class AuthField extends StatefulWidget {
  const AuthField({
    super.key,
    required this.hint,
    required this.icon,
    required this.controller,
    this.obscure = false,
    this.keyboardType,
    this.onChanged,
  });
  final String hint;
  final IconData icon;
  final TextEditingController controller;
  final bool obscure;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;

  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  final _focus = FocusNode();
  late bool _hidden = widget.obscure;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = _focus.hasFocus;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: kFieldFill,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: f ? kTeal : kFieldBorder, width: f ? 1.4 : 1),
        boxShadow: f
            ? [BoxShadow(color: kTeal.withOpacity(0.25), blurRadius: 16)]
            : const [],
      ),
      child: Row(children: [
        Icon(widget.icon, color: kMuted, size: 24),
        const SizedBox(width: 16),
        Expanded(
          child: TextField(
            controller: widget.controller,
            focusNode: _focus,
            obscureText: _hidden,
            keyboardType: widget.keyboardType,
            onChanged: widget.onChanged,
            cursorColor: kTeal,
            style: const TextStyle(color: Colors.white, fontSize: 17),
            decoration: InputDecoration(
              border: InputBorder.none,
              hintText: widget.hint,
              hintStyle: const TextStyle(color: kMuted, fontSize: 17),
            ),
          ),
        ),
        if (widget.obscure)
          GestureDetector(
            onTap: () => setState(() => _hidden = !_hidden),
            child: Icon(
              _hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
              color: kMuted,
              size: 24,
            ),
          ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// 6 code boxes: only the box being typed in glows teal
// ---------------------------------------------------------------------------
class CodeBoxes extends StatefulWidget {
  const CodeBoxes({super.key, required this.onChanged});
  final ValueChanged<String> onChanged;

  @override
  State<CodeBoxes> createState() => _CodeBoxesState();
}

class _CodeBoxesState extends State<CodeBoxes> {
  final _c = TextEditingController();
  final _f = FocusNode();

  @override
  void initState() {
    super.initState();
    _f.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) => _f.requestFocus());
  }

  @override
  void dispose() {
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = _c.text;
    return Stack(children: [
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _f.requestFocus(),
        child: Row(
          children: List.generate(11, (k) {
            if (k.isOdd) return const SizedBox(width: 10);
            final i = k ~/ 2;
            final active = _f.hasFocus && i == text.length;
            final filled = i < text.length;
            return Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                height: 58,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: kFieldFill,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: active
                        ? kTeal
                        : (filled ? const Color(0xFF5A5A5A) : kFieldBorder),
                    width: active ? 1.6 : 1,
                  ),
                  boxShadow: active
                      ? [BoxShadow(color: kTeal.withOpacity(0.35), blurRadius: 14)]
                      : const [],
                ),
                child: filled
                    ? Text(text[i],
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w500))
                    : (active
                        ? Container(width: 2, height: 26, color: Colors.white)
                        : null),
              ),
            );
          }),
        ),
      ),
      // hidden field that actually receives the typing
      Opacity(
        opacity: 0,
        child: SizedBox(
          width: 1,
          height: 1,
          child: TextField(
            controller: _c,
            focusNode: _f,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            decoration: const InputDecoration(counterText: ''),
            onChanged: (v) {
              setState(() {});
              widget.onChanged(v);
            },
          ),
        ),
      ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Pill button: grey and flat when disabled, teal outline + glow when enabled
// ---------------------------------------------------------------------------
class GlowButton extends StatelessWidget {
  const GlowButton({
    super.key,
    required this.label,
    required this.enabled,
    required this.onTap,
    this.loading = false,
  });
  final String label;
  final bool enabled, loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled && !loading ? onTap : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 58,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          gradient: LinearGradient(colors: [
            const Color(0xFF0D0D0D),
            enabled ? kTeal.withOpacity(0.16) : const Color(0xFF0D0D0D),
          ]),
          border: Border.all(
            color: enabled ? kTeal : kFieldBorder,
            width: enabled ? 1.5 : 1,
          ),
          boxShadow: enabled
              ? [BoxShadow(color: kTeal.withOpacity(0.35), blurRadius: 18)]
              : const [],
        ),
        child: loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2, color: kTeal))
            : Text(label,
                style: TextStyle(
                  color: enabled ? Colors.white : kMuted,
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                )),
      ),
    );
  }
}

void showAuthError(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: const Color(0xFF1A1A1A),
    ));
}

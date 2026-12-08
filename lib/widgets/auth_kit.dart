import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'v_mark_image.dart';

// Pure black / white / grey look.
// (kTeal keeps its old name so older files still compile, but it is white now.)
const kTeal = Colors.white;
const kMuted = Color(0xFF9A9A9A);
const kFieldFill = Color(0xFF111111);
const kFieldBorder = Color(0xFF2A2A2A);

final Uint8List _logoBytes = base64Decode(kVLogoBase64);

// ---------------------------------------------------------------------------
// The V logo
// ---------------------------------------------------------------------------
class VMark extends StatelessWidget {
  const VMark({super.key, this.width = 74});
  final double width;

  @override
  Widget build(BuildContext context) => Image.memory(
        _logoBytes,
        width: width,
        fit: BoxFit.contain,
        gaplessPlayback: true,
      );
}

// ---------------------------------------------------------------------------
// Page frame: pure black, logo, plain back arrow
// ---------------------------------------------------------------------------
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.children, this.showBack = true});
  final List<Widget> children;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(children: [
          SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 26),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: size.height * 0.22),
                Center(child: VMark(width: size.width * 0.15)),
                SizedBox(height: size.height * 0.045),
                ...children,
                const SizedBox(height: 40),
              ],
            ),
          ),
          if (showBack)
            Positioned(
              left: 10,
              top: 8,
              child: GestureDetector(
                onTap: () => Navigator.of(context).maybePop(),
                behavior: HitTestBehavior.opaque,
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(Icons.chevron_left, color: Colors.white, size: 34),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Centered title + subtitle (+ optional highlighted line)
// ---------------------------------------------------------------------------
class AuthTitle extends StatelessWidget {
  const AuthTitle({
    super.key,
    required this.white,
    this.teal = '',
    required this.sub,
    this.highlight,
  });
  final String white, teal, sub;
  final String? highlight;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Text(
        teal.isEmpty ? white : '$white $teal',
        textAlign: TextAlign.center,
        style: const TextStyle(
            color: Colors.white, fontSize: 26, fontWeight: FontWeight.w500),
      ),
      const SizedBox(height: 10),
      Text(
        sub,
        textAlign: TextAlign.center,
        style: const TextStyle(color: kMuted, fontSize: 15, height: 1.35),
      ),
      if (highlight != null) ...[
        const SizedBox(height: 4),
        Text(highlight!,
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
      ],
    ]);
  }
}

// ---------------------------------------------------------------------------
// Pill text field: dark fill, no border until focused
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
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: kFieldFill,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
            color: f ? const Color(0xFF4A4A4A) : Colors.transparent, width: 1),
      ),
      child: Row(children: [
        Icon(widget.icon, color: Colors.white, size: 24),
        const SizedBox(width: 16),
        Expanded(
          child: TextField(
            controller: widget.controller,
            focusNode: _focus,
            obscureText: _hidden,
            keyboardType: widget.keyboardType,
            onChanged: widget.onChanged,
            cursorColor: Colors.white,
            style: const TextStyle(color: Colors.white, fontSize: 16),
            decoration: InputDecoration(
              border: InputBorder.none,
              hintText: widget.hint,
              hintStyle: const TextStyle(color: kMuted, fontSize: 16),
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
// 6 code boxes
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
              child: Container(
                height: 58,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: kFieldFill,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: active
                        ? const Color(0xFF777777)
                        : (filled ? const Color(0xFF555555) : kFieldBorder),
                  ),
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
// Main button: dark when off, white when ready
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
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: enabled ? Colors.white : kFieldFill,
          borderRadius: BorderRadius.circular(30),
        ),
        child: loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.black))
            : Text(label,
                style: TextStyle(
                  color: enabled ? Colors.black : const Color(0xFFCFCFCF),
                  fontSize: 17,
                  fontWeight: FontWeight.w500,
                )),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Dark pill with an icon (Google, Email...) that is always "on"
// ---------------------------------------------------------------------------
class DarkButton extends StatelessWidget {
  const DarkButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final Widget icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          color: kFieldFill,
          borderRadius: BorderRadius.circular(30),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            icon,
            const SizedBox(width: 14),
            Text(label,
                style: const TextStyle(color: Colors.white, fontSize: 16)),
          ],
        ),
      ),
    );
  }
}

class OrDivider extends StatelessWidget {
  const OrDivider({super.key});
  @override
  Widget build(BuildContext context) {
    const line = Expanded(child: Divider(height: 1, color: kFieldBorder));
    return const Row(children: [
      line,
      Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: Text('or', style: TextStyle(color: kMuted, fontSize: 15)),
      ),
      line,
    ]);
  }
}

class SwitchLink extends StatelessWidget {
  const SwitchLink({
    super.key,
    required this.prompt,
    required this.action,
    required this.onTap,
  });
  final String prompt, action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      Text('$prompt ', style: const TextStyle(color: kMuted, fontSize: 15)),
      GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Text(action,
            style: const TextStyle(
                color: Colors.white, fontSize: 15, fontWeight: FontWeight.w500)),
      ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Google "G"
// ---------------------------------------------------------------------------
class GoogleG extends StatelessWidget {
  const GoogleG({super.key, this.size = 22});
  final double size;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(size, size), painter: _GPainter());
}

class _GPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final r = s.width / 2;
    final stroke = s.width * 0.22;
    final rect = Rect.fromCircle(center: Offset(r, r), radius: r - stroke / 2);
    double d(double deg) => deg * math.pi / 180;
    Paint p(Color col) => Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    c.drawArc(rect, d(-140), d(95), false, p(const Color(0xFFEA4335)));
    c.drawArc(rect, d(140), d(80), false, p(const Color(0xFFFBBC05)));
    c.drawArc(rect, d(45), d(95), false, p(const Color(0xFF34A853)));
    c.drawArc(rect, d(-5), d(50), false, p(const Color(0xFF4285F4)));
    c.drawRect(
      Rect.fromLTWH(r, r - stroke / 2, r, stroke),
      Paint()..color = const Color(0xFF4285F4),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

void showAuthError(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: const Color(0xFF1A1A1A),
    ));
}

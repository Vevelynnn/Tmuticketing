import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'sign_in_tmu_head.dart';
import 'sign_in_tf.dart';
import 'sign_in_encoder.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});
  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen>
    with TickerProviderStateMixin {
  late final AnimationController _fadeCtrl;
  late final AnimationController _slideCtrl;
  late final Animation<double> _fadeAnim;
  late final Animation<Offset> _slideAnim;

  int? _hoveredIndex;

  // ── Light palette ────────────────────────────────────────
  static const _bg = Color(0xFFF4F6FB);
  static const _bgCard = Color(0xFFFFFFFF);
  static const _navy = Color(0xFF0F1E3C);
  static const _navyMid = Color(0xFF1A2F5A);
  static const _gold = Color(0xFFD4A843);
  static const _goldDeep = Color(0xFFB8892E);
  static const _border = Color(0xFFDDE3EF);
  static const _textPri = Color(0xFF0F1E3C);
  static const _textSec = Color(0xFF6B7A99);

  static const _roles = [
    _RoleData(
      label: 'TMU Head',
      subtitle: 'Administrator access',
      icon: Icons.shield_outlined,
      accentColor: Color(0xFFD4A843),
    ),
    _RoleData(
      label: 'Traffic Enforcer',
      subtitle: 'Field officer access',
      icon: Icons.local_police_outlined,
      accentColor: Color(0xFF2E7D6B),
    ),
    _RoleData(
      label: 'Encoder',
      subtitle: 'Data entry access',
      icon: Icons.edit_document,
      accentColor: Color(0xFFD4652A),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _slideCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.14),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _slideCtrl, curve: Curves.easeOutCubic));
    _fadeCtrl.forward();
    Future.delayed(
      const Duration(milliseconds: 100),
      () => _slideCtrl.forward(),
    );
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _slideCtrl.dispose();
    super.dispose();
  }

  void _go(Widget dest) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => dest));

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    final isWide = w > 700;

    return Scaffold(
      backgroundColor: _bg,
      body: Stack(
        children: [
          // ── Light background painter ──────────────────────────
          Positioned.fill(child: CustomPaint(painter: _LightBgPainter())),

          SafeArea(
            child: FadeTransition(
              opacity: _fadeAnim,
              child: SlideTransition(
                position: _slideAnim,
                child: Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: isWide ? 0 : 24,
                      vertical: 36,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // ── Logo ─────────────────────────────
                          _LogoBadge(),
                          const SizedBox(height: 24),

                          // ── Title ────────────────────────────
                          const Text(
                            'Traffic Management Unit',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              color: _textPri,
                              letterSpacing: 0.3,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'MUNICIPALITY OF HINIGARAN',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _textSec.withOpacity(0.7),
                              letterSpacing: 3.5,
                            ),
                          ),
                          const SizedBox(height: 32),

                          // ── Gold divider ─────────────────────
                          Row(
                            children: [
                              Expanded(
                                child: Divider(color: _border, thickness: 1),
                              ),
                              Container(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: _navy.withOpacity(0.06),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: _border),
                                ),
                                child: Text(
                                  'SIGN IN AS',
                                  style: TextStyle(
                                    fontSize: 10,
                                    letterSpacing: 3,
                                    fontWeight: FontWeight.w700,
                                    color: _textSec,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Divider(color: _border, thickness: 1),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),

                          // ── Role cards ───────────────────────
                          _roleCard(0, const SignInTMUHeadScreen()),
                          const SizedBox(height: 12),
                          _roleCard(1, const SignInTFScreen()),
                          const SizedBox(height: 12),
                          _roleCard(2, const SignInEncoderScreen()),

                          const SizedBox(height: 32),

                          // ── Footer ───────────────────────────
                          Text(
                            'TMU Record Management Application of Hinigaran',
                            style: TextStyle(
                              fontSize: 11,
                              color: _textSec.withOpacity(0.5),
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _roleCard(int index, Widget destination) {
    final role = _roles[index];
    final accent = role.accentColor;
    final hovered = _hoveredIndex == index;

    Widget card = GestureDetector(
      onTap: () => _go(destination),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        decoration: BoxDecoration(
          color: hovered ? accent.withOpacity(0.04) : _bgCard,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: hovered ? accent.withOpacity(0.5) : _border,
            width: hovered ? 1.5 : 1,
          ),
          boxShadow:
              hovered
                  ? [
                    BoxShadow(
                      color: accent.withOpacity(0.12),
                      blurRadius: 20,
                      offset: const Offset(0, 6),
                    ),
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                  : [
                    BoxShadow(
                      color: _navy.withOpacity(0.06),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
        ),
        child: Row(
          children: [
            // Icon badge
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color:
                    hovered
                        ? accent.withOpacity(0.15)
                        : accent.withOpacity(0.08),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: accent.withOpacity(hovered ? 0.35 : 0.15),
                ),
              ),
              child: Icon(role.icon, color: accent, size: hovered ? 26 : 24),
            ),
            const SizedBox(width: 16),

            // Labels
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    role.label,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: hovered ? accent : _textPri,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    role.subtitle,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: _textSec,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),

            // Arrow
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: hovered ? accent.withOpacity(0.10) : _bg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.arrow_forward_ios_rounded,
                size: 14,
                color: hovered ? accent : _textSec.withOpacity(0.5),
              ),
            ),
          ],
        ),
      ),
    );

    // Hover on web/desktop
    if (kIsWeb) {
      return MouseRegion(
        onEnter: (_) => setState(() => _hoveredIndex = index),
        onExit: (_) => setState(() => _hoveredIndex = null),
        cursor: SystemMouseCursors.click,
        child: card,
      );
    }
    // Hover on Windows/desktop non-web
    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredIndex = index),
      onExit: (_) => setState(() => _hoveredIndex = null),
      cursor: SystemMouseCursors.click,
      child: card,
    );
  }
}

// ── Logo badge ────────────────────────────────────────────────────────────
class _LogoBadge extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 106,
      height: 106,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(
          color: const Color(0xFFD4A843).withOpacity(0.4),
          width: 2.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFD4A843).withOpacity(0.15),
            blurRadius: 28,
            spreadRadius: 2,
          ),
          BoxShadow(
            color: Colors.black.withOpacity(0.07),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipOval(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Image.asset(
            'assets/image/tmu_logo.png',
            fit: BoxFit.contain,
            errorBuilder:
                (_, __, ___) => const Icon(
                  Icons.account_balance_rounded,
                  size: 46,
                  color: Color(0xFFD4A843),
                ),
          ),
        ),
      ),
    );
  }
}

// ── Light background painter ────────────────────────────────────────────────
class _LightBgPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // Soft top-left gold wash
    final p1 =
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFD4A843).withOpacity(0.06),
              Colors.transparent,
            ],
            radius: 0.8,
          ).createShader(
            Rect.fromLTWH(0, 0, size.width * 0.9, size.height * 0.6),
          );
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), p1);

    // Soft bottom-right navy wash
    final p2 =
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFF0F1E3C).withOpacity(0.05),
              Colors.transparent,
            ],
            radius: 0.7,
          ).createShader(
            Rect.fromLTWH(
              size.width * 0.4,
              size.height * 0.5,
              size.width,
              size.height,
            ),
          );
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), p2);

    // Faint decorative circles
    final ring =
        Paint()
          ..color = const Color(0xFF0F1E3C).withOpacity(0.04)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1;

    canvas.drawCircle(
      Offset(size.width * 0.9, size.height * 0.08),
      size.width * 0.32,
      ring,
    );
    canvas.drawCircle(
      Offset(size.width * 0.9, size.height * 0.08),
      size.width * 0.52,
      ring,
    );
    canvas.drawCircle(
      Offset(size.width * 0.05, size.height * 0.95),
      size.width * 0.28,
      ring,
    );

    // Gold accent line
    final accent =
        Paint()
          ..color = const Color(0xFFD4A843).withOpacity(0.10)
          ..strokeWidth = 1.5;
    canvas.drawLine(
      Offset(size.width * 0.55, 0),
      Offset(size.width, size.height * 0.38),
      accent,
    );
    canvas.drawLine(
      Offset(size.width * 0.60, 0),
      Offset(size.width, size.height * 0.43),
      accent,
    );
  }

  @override
  bool shouldRepaint(_) => false;
}

// ── Data class ───────────────────────────────────────────────────────────────
class _RoleData {
  final String label;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  const _RoleData({
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
  });
}

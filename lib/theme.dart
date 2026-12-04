import 'package:flutter/material.dart';

const kGoldDark = Color(0xFF8A6212);
const kGold = Color(0xFFC9972B);
const kGoldLight = Color(0xFFE6BE55);
const kBg = Color(0xFFFFFDF8);
const kInk = Color(0xFF3B2A08);
const kSoft = Color(0xFFFBF3DE);

const kGoldGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [kGoldDark, kGold, kGoldLight, kGold],
  stops: [0, 0.4, 0.7, 1],
);

List<BoxShadow> kShadow = [
  BoxShadow(color: kGoldDark.withOpacity(0.25), blurRadius: 14, offset: const Offset(0, 6)),
];

ThemeData buildTheme() {
  return ThemeData(
    useMaterial3: true,
    fontFamily: null,
    scaffoldBackgroundColor: kBg,
    colorScheme: ColorScheme.fromSeed(seedColor: kGold, primary: kGoldDark, surface: kBg),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.all(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? kGold : Colors.grey.shade400),
    ),
  );
}

class GoldHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? top;
  const GoldHeader({super.key, required this.title, this.subtitle, this.top});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 16, 20, 22),
      decoration: BoxDecoration(
        gradient: kGoldGradient,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
        boxShadow: kShadow,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (top != null) top!,
        Text(title,
            style: const TextStyle(
                color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800,
                shadows: [Shadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2))])),
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(subtitle!, style: const TextStyle(color: Color(0xFFFFF4D6), fontSize: 14)),
          ),
      ]),
    );
  }
}

class GoldButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  const GoldButton({super.key, required this.label, this.onTap});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
        alignment: Alignment.center,
        decoration: BoxDecoration(
            gradient: kGoldGradient, borderRadius: BorderRadius.circular(16), boxShadow: kShadow),
        child: Text(label,
            style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class GoldCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  const GoldCard({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(16)});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: double.infinity,
          padding: padding,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: kGold.withOpacity(0.55), width: 1.4),
            boxShadow: kShadow,
          ),
          child: child,
        ),
      ),
    );
  }
}

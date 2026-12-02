import 'package:flutter/material.dart';

import 'theme.dart';

enum Importance {
  veryHigh('매우 높음', T.bad),
  high('높음', T.warn),
  normal('보통', T.dim);

  const Importance(this.label, this.color);
  final String label;
  final Color color;
}

class MetricCard extends StatelessWidget {
  const MetricCard({
    super.key,
    required this.title,
    required this.value,
    required this.unit,
    required this.purpose,
    required this.importance,
    this.sub,
    this.valueColor,
  });

  final String title;
  final String value;
  final String unit;
  final String purpose;
  final Importance importance;
  final String? sub;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
      decoration: BoxDecoration(
        color: T.panel,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: T.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title,
                    style: const TextStyle(
                        color: T.text,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: importance.color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(importance.label,
                    style: TextStyle(
                        color: importance.color,
                        fontSize: 10,
                        fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(value,
                  style: TextStyle(
                      color: valueColor ?? T.text,
                      fontSize: 25,
                      height: 1.05,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()])),
              const SizedBox(width: 3),
              Text(unit, style: const TextStyle(color: T.dim, fontSize: 12)),
            ],
          ),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(sub!, style: const TextStyle(color: T.dim, fontSize: 11)),
          ],
          const SizedBox(height: 5),
          Text(purpose,
              style: const TextStyle(color: T.dim, fontSize: 10.5, height: 1.3)),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../theme/clubbar_colors.dart';

class ClubbarPageHeader extends StatelessWidget {
  final String titulo;
  final String subtitulo;
  final Widget? tituloWidget;
  final Widget? subtituloWidget;
  final Widget? trailing;
  final TextStyle? tituloStyle;
  final EdgeInsetsGeometry padding;

  const ClubbarPageHeader({
    super.key,
    required this.titulo,
    this.subtitulo = '',
    this.tituloWidget,
    this.subtituloWidget,
    this.trailing,
    this.tituloStyle,
    this.padding = const EdgeInsets.fromLTRB(18, 14, 16, 16),
  });

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            cores.primaryFixedDim,
            cores.primaryContainer,
            ClubbarColors.fundo,
          ],
        ),
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(22),
          bottomRight: Radius.circular(22),
        ),
        boxShadow: const [
          BoxShadow(
            color: ClubbarColors.sombra,
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final textos = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              tituloWidget ??
                  Text(
                    titulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        tituloStyle ??
                        TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: cores.onPrimaryContainer,
                        ),
                  ),
              if (subtituloWidget != null || subtitulo.isNotEmpty) ...[
                const SizedBox(height: 4),
                subtituloWidget ??
                    Text(
                      subtitulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        height: 1.3,
                        color: ClubbarColors.textoSecundario,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
              ],
            ],
          );

          if (trailing != null && constraints.maxWidth < 340) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                textos,
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerRight, child: trailing),
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: textos),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            ],
          );
        },
      ),
    );
  }
}

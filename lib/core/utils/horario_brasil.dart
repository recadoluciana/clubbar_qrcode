/// Horário de referência do Clubbar: São Paulo (UTC-03:00).
///
/// Evita que a leitura de ingressos e a operação de bar acompanhem o fuso do
/// navegador/aparelho quando ele não estiver configurado para o Brasil.
class HorarioBrasil {
  static const _deslocamentoUtc = Duration(hours: -3);

  static DateTime agora() => _comoDataCivil(DateTime.now().toUtc());

  static DateTime deUtc(DateTime valor) => _comoDataCivil(valor.toUtc());

  /// Valores sem fuso já são datas civis brasileiras; os que têm offset ou Z
  /// são convertidos para Brasília.
  static DateTime? deTextoBrasil(Object? valor) {
    final texto = valor?.toString().trim() ?? '';
    if (texto.isEmpty) return null;
    final possuiFuso = RegExp(
      r'(Z|[+-]\d{2}:?\d{2})$',
      caseSensitive: false,
    ).hasMatch(texto);
    final data = DateTime.tryParse(texto);
    if (data == null) return null;
    return possuiFuso ? deUtc(data) : data;
  }

  static DateTime _comoDataCivil(DateTime utc) {
    final brasil = utc.add(_deslocamentoUtc);
    return DateTime(
      brasil.year,
      brasil.month,
      brasil.day,
      brasil.hour,
      brasil.minute,
      brasil.second,
      brasil.millisecond,
      brasil.microsecond,
    );
  }
}

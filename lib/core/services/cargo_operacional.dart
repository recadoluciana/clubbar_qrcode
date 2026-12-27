enum CargoOperacional {
  barman('Bartender', nomesAnteriores: ['barman', 'bargirl']),
  waiter('Server', nomesAnteriores: ['waiter', 'waitress']),
  motoboy('Courier', nomesAnteriores: ['motoboy', 'motogirl']),
  ticketman('Ticket Checker', nomesAnteriores: ['ticketman', 'ticketgirl']),
  cashier('Cashier');

  const CargoOperacional(this.nome, {List<String> nomesAnteriores = const []})
    : _nomesAnteriores = nomesAnteriores;

  final String nome;
  final List<String> _nomesAnteriores;

  static final _nomePadrao = RegExp(
    r'^[a-z]+(?=$|\s+\d+(?:\s+[-–—]\s+.+)?$)',
    caseSensitive: false,
  );

  String nomeParaSaudacao(String? nomeCadastrado) {
    final texto = nomeCadastrado?.trim() ?? '';
    if (texto.isEmpty) return nome;

    final padrao = _nomePadrao.firstMatch(texto);
    if (padrao != null &&
        _nomesAnteriores.contains(
          texto.substring(0, padrao.end).toLowerCase(),
        )) {
      return texto.replaceRange(0, padrao.end, nome);
    }
    return texto;
  }

  static CargoOperacional? deTexto(String? valor) =>
      switch (valor?.trim().toUpperCase()) {
        'BARMAN' => barman,
        'WAITER' => waiter,
        'TICKETMAN' => ticketman,
        'CASHIER' => cashier,
        'MOTOBOY' => motoboy,
        _ => null,
      };
}

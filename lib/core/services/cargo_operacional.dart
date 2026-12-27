enum CargoOperacional {
  barman('Barman'),
  waiter('Waiter'),
  motoboy('Motoboy'),
  ticketman('Ticketman'),
  cashier('Cashier');

  const CargoOperacional(this.nome);

  final String nome;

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

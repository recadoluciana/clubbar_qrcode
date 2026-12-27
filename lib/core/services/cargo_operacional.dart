enum CargoOperacional {
  barman,
  waiter,
  ticketman,
  cashier,
  motoboy;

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

/// Normaliza apenas o texto comparado pela busca, incluindo acentos combinados.
String normalizarTextoBusca(String texto) {
  return texto
      .trim()
      .toLowerCase()
      .replaceAll(_acentos, '')
      .replaceAll(_variantesA, 'a')
      .replaceAll(_variantesE, 'e')
      .replaceAll(_variantesI, 'i')
      .replaceAll(_variantesO, 'o')
      .replaceAll(_variantesU, 'u')
      .replaceAll(_variantesY, 'y')
      .replaceAll('ç', 'c')
      .replaceAll('ñ', 'n');
}

final _acentos = RegExp(r'[\u0300-\u036f]');
final _variantesA = RegExp('[áàâãäå]');
final _variantesE = RegExp('[éèêë]');
final _variantesI = RegExp('[íìîï]');
final _variantesO = RegExp('[óòôõö]');
final _variantesU = RegExp('[úùûü]');
final _variantesY = RegExp('[ýÿ]');

// SPDX-License-Identifier: GPL-3.0-only

class MealFood {
  const MealFood(this.name, this.carbsPer100g, this.code, this.aliases);

  final String name;
  final double carbsPer100g;
  final String code;
  final List<String> aliases;

  String get source => 'CREA · $code';
  Uri get sourceUrl =>
      Uri.parse('https://www.alimentinutrizione.it/tabelle-nutrizionali/$code');
}

// Carboidrati disponibili per 100 g di parte edibile.
// Fonte: CREA – Centro di ricerca Alimenti e Nutrizione,
// Tabelle di Composizione degli Alimenti (2019), schede indicate dai codici.
const mealFoods = [
  MealFood('Pasta di semola secca', 72.7, '000800', [
    'pasta cruda',
    'pasta secca',
    'pasta di semola cruda',
  ]),
  MealFood('Pasta di semola bollita', 37.3, '000805', [
    'pasta cotta',
    'pasta bollita',
    'pasta di semola cotta',
  ]),
  MealFood('Pasta integrale bollita', 36, '000855', ['pasta integrale cotta']),
  MealFood('Riso bianco crudo', 80.4, '000100', ['riso brillato crudo']),
  MealFood('Riso bianco bollito', 24.2, '000105', [
    'riso bianco cotto',
    'riso bollito',
    'riso brillato cotto',
  ]),
  MealFood('Pane bianco', 59.5, '000530', ['pane di farina tipo 0']),
  MealFood('Pane integrale', 44.1, '000550', ['pane di tipo integrale']),
  MealFood('Pizza bianca', 57.9, '000700', []),
  MealFood('Margherita napoletana STG', 27.4, 'PC0001', [
    'pizza margherita',
    'pizza napoletana margherita',
  ]),
  MealFood('Patate novelle bollite', 14.9, '006585', ['patate novelle cotte']),
  MealFood('Ceci in scatola scolati', 13.9, '004010', ['ceci in scatola']),
  MealFood('Ceci secchi', 46.9, '004000', []),
  MealFood('Fagioli bolliti', 17, '004105', ['fagioli cotti']),
  MealFood('Banana fresca', 17.4, '007510', ['banana', 'banane']),
  MealFood('Arancia fresca', 7.8, '008000', [
    'arancia',
    'arance',
    'arance fresche',
  ]),
  MealFood('Mela fresca con buccia', 10, '007120', [
    'mela',
    'mele',
    'mela con buccia',
  ]),
  MealFood('Mela fresca senza buccia', 13.7, '007110', [
    'mela sbucciata',
    'mela senza buccia',
  ]),
  MealFood('Yogurt da latte intero', 4.3, '150010', [
    'yogurt intero',
    'yogurt bianco intero',
  ]),
  MealFood('Yogurt greco da latte intero', 2, '150020', [
    'yogurt greco intero',
  ]),
];

String _normalized(String input) =>
    input.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

MealFood? findMealFood(String phrase) {
  final query = _normalized(phrase);
  for (final food in mealFoods) {
    if (_normalized(food.name) == query ||
        food.aliases.any((name) => _normalized(name) == query)) {
      return food;
    }
  }
  return null;
}

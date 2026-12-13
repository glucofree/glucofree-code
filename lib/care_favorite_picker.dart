// SPDX-License-Identifier: GPL-3.0-only

part of 'care_page.dart';

class _FavoriteName extends StatefulWidget {
  const _FavoriteName({required this.initialName});
  final String initialName;

  @override
  State<_FavoriteName> createState() => _FavoriteNameState();
}

class _FavoriteNameState extends State<_FavoriteName> {
  late final _name = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Salva nei preferiti'),
    content: TextField(
      controller: _name,
      maxLength: 80,
      onChanged: (_) => setState(() {}),
      decoration: const InputDecoration(labelText: 'Nome della porzione'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annulla'),
      ),
      FilledButton(
        onPressed: _name.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, _name.text.trim()),
        child: const Text('Salva preferito'),
      ),
    ],
  );
}

class _FavoritePicker extends StatelessWidget {
  const _FavoritePicker({required this.store, required this.replaceDraft});
  final CareStore store;
  final bool replaceDraft;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Pasti preferiti',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton(
              tooltip: 'Chiudi preferiti',
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (store.favorites.isEmpty)
          const Text(
            'Dopo un calcolo, tocca Aggiungi ai preferiti per ritrovare qui la tua porzione.',
          )
        else ...[
          if (replaceDraft)
            const Text('Scegli una porzione per sostituire la stima aperta.'),
          for (final meal in store.favorites)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(meal.name),
              subtitle: Text(
                '${_quantity(meal.items.fold<double>(0, (total, item) => total + (item.grams ?? 0) * (item.carbsPer100g ?? 0) / 100))} g di carboidrati',
              ),
              onTap: () => Navigator.pop(context, meal),
              trailing: IconButton(
                tooltip: 'Rimuovi ${meal.name} dai preferiti',
                icon: const Icon(Icons.star),
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    await store.removeFavorite(meal.id);
                    if (messenger.mounted) {
                      messenger.showSnackBar(
                        SnackBar(
                          content: const Text('Preferito rimosso.'),
                          action: SnackBarAction(
                            label: 'Annulla',
                            onPressed: () async {
                              try {
                                await store.putFavorite(meal);
                              } catch (_) {
                                if (messenger.mounted) {
                                  messenger.showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Impossibile ripristinare il preferito.',
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                          ),
                        ),
                      );
                    }
                  } catch (_) {
                    if (messenger.mounted) {
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text('Impossibile rimuovere il preferito.'),
                        ),
                      );
                    }
                  }
                },
              ),
            ),
        ],
      ],
    ),
  );
}

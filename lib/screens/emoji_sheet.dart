import 'package:flutter/material.dart';

import '../services/i18n.dart';

/// Smiley-Auswahl für den Chat: die üblichen, nach Gruppen. Tippen fügt ein, das Blatt bleibt offen.
const emojiGroups = <(String, String, List<String>)>[
  ('😊', 'Gesichter', [
    '😀', '😃', '😄', '😁', '😆', '😅', '😂', '🤣', '🙂', '😉', '😊', '😇', '🥰', '😍', '😘', '😋', '😜', '🤪', '😎', '🤩',
    '🥳', '😏', '😌', '😴', '🤔', '🤗', '🤭', '😬', '🙄', '😮', '😯', '😲', '😳', '🥺', '😢', '😭', '😤', '😡', '🤯', '😱',
    '🥵', '🥶', '🤒', '🤕', '🤧', '😷', '🫠', '🫡', '😶', '😐',
  ]),
  ('👍', 'Gesten', [
    '👍', '👎', '👌', '✌️', '🤞', '🤙', '👋', '👏', '🙌', '🙏', '💪', '🤝', '✋', '👊', '🫶', '❤️', '🧡', '💛', '💚', '💙',
    '💜', '🤍', '💕', '💯', '✅', '❌', '❗', '❓', '⭐', '✨',
  ]),
  ('🥾', 'Unterwegs', [
    '🥾', '🏔️', '⛰️', '🌲', '🏞️', '🚶', '🚶‍♀️', '🏃', '🚴', '🚵', '🧗', '⛷️', '🏊', '🧘', '🚗', '🚆', '🚌', '✈️', '🧳', '🏠',
    '🏡', '🏥', '🛒', '☕', '🍰', '🍺', '🍷', '🍝', '🍕', '🥨',
  ]),
  ('☀️', 'Wetter', [
    '☀️', '🌤️', '⛅', '🌥️', '☁️', '🌦️', '🌧️', '⛈️', '🌩️', '❄️', '🌨️', '🌬️', '🌈', '🌙', '⭐', '🔥', '💧', '🌷', '🌻', '🍀',
    '🐶', '🐱', '🐦', '🦋', '🐄', '🐑',
  ]),
];

Future<void> showEmojiSheet(BuildContext context, void Function(String) onPick) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => DefaultTabController(
        length: emojiGroups.length,
        child: SizedBox(
          height: 330,
          child: Column(children: [
            TabBar(tabs: [
              for (final g in emojiGroups) Tab(child: Text(g.$1, style: const TextStyle(fontSize: 22), semanticsLabel: tr(g.$2))),
            ]),
            Expanded(
              child: TabBarView(children: [
                for (final g in emojiGroups)
                  GridView.extent(
                    maxCrossAxisExtent: 50,
                    padding: const EdgeInsets.all(8),
                    children: [
                      for (final e in g.$3)
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => onPick(e),
                          child: Center(child: Text(e, style: const TextStyle(fontSize: 28))),
                        ),
                    ],
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
